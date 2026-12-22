package main

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

// Attachments (voice notes, photos, status images) are encrypted on the
// phone with a fresh random key before upload. The key travels inside the
// end-to-end encrypted message, so storage only ever holds random-looking
// bytes it cannot open. Blobs expire after blobTTL, like WhatsApp media;
// profile photos (public by design) are kept.
//
// Bytes live on disk (development) or in a private Supabase Storage bucket
// (production). The database records who uploaded what and when it expires.

const (
	maxBlobBytes   = 48 << 20 // Supabase's free plan stores files up to 50 MB
	maxBackupBytes = 16 << 20
	blobTTL        = 30 * 24 * time.Hour
)

var blobIDRe = regexp.MustCompile(`^[0-9a-f]{32}$`)

var errBlobNotFound = errors.New("blob not found")

// BlobBackend stores the bytes.
type BlobBackend interface {
	Put(id string, data []byte) error
	Get(id string) (io.ReadCloser, error) // errBlobNotFound if missing
	Delete(ids []string) error
}

type BlobStore struct {
	backend BlobBackend
}

func newBlobID() string {
	raw := make([]byte, 16)
	if _, err := rand.Read(raw); err != nil {
		panic(err)
	}
	return hex.EncodeToString(raw)
}

// Put reads the upload (at most maxBlobBytes) and stores it under a new id.
func (b *BlobStore) Put(r io.Reader) (string, int64, error) {
	data, err := io.ReadAll(io.LimitReader(r, maxBlobBytes+1))
	switch {
	case err != nil:
		return "", 0, err
	case len(data) > maxBlobBytes:
		return "", 0, errors.New("too large")
	case len(data) == 0:
		return "", 0, errors.New("empty")
	}
	id := newBlobID()
	return id, int64(len(data)), b.backend.Put(id, data)
}

// ---- disk ----

type diskBlobs struct{ dir string }

// NewBlobStore keeps blobs in a folder. keep(id) reports blobs that must
// survive the 30-day sweep (profile photos); it may be nil.
func NewBlobStore(dir string, keep func(id string) bool) (*BlobStore, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, err
	}
	d := &diskBlobs{dir: dir}
	go func() {
		for {
			d.sweep(time.Now().Add(-blobTTL), keep)
			time.Sleep(time.Hour)
		}
	}()
	return &BlobStore{backend: d}, nil
}

func (d *diskBlobs) path(id string) string { return filepath.Join(d.dir, id) }

func (d *diskBlobs) Put(id string, data []byte) error {
	tmp, err := os.CreateTemp(d.dir, "up-*")
	if err != nil {
		return err
	}
	_, err = tmp.Write(data)
	if cerr := tmp.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		os.Remove(tmp.Name())
		return err
	}
	return os.Rename(tmp.Name(), d.path(id))
}

func (d *diskBlobs) Get(id string) (io.ReadCloser, error) {
	f, err := os.Open(d.path(id))
	if errors.Is(err, os.ErrNotExist) {
		return nil, errBlobNotFound
	}
	return f, err
}

func (d *diskBlobs) Delete(ids []string) error {
	for _, id := range ids {
		if err := os.Remove(d.path(id)); err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
	}
	return nil
}

func (d *diskBlobs) sweep(before time.Time, keep func(string) bool) {
	entries, err := os.ReadDir(d.dir)
	if err != nil {
		return
	}
	for _, e := range entries {
		info, err := e.Info()
		if err != nil || !info.ModTime().Before(before) {
			continue
		}
		if blobIDRe.MatchString(e.Name()) && keep != nil && keep(e.Name()) {
			continue
		}
		if err := os.Remove(filepath.Join(d.dir, e.Name())); err == nil {
			log.Printf("blob %s expired", e.Name())
		}
	}
}

// ---- Supabase Storage ----
//
// A PRIVATE bucket, reached with the project's service_role key, which only
// this server holds. Phones never talk to Storage directly.

type supabaseBlobs struct {
	url, key, bucket string
	http             *http.Client
}

func NewSupabaseBlobStore(projectURL, serviceKey, bucket string) *BlobStore {
	return &BlobStore{backend: &supabaseBlobs{
		url: strings.TrimRight(projectURL, "/"), key: serviceKey, bucket: bucket,
		http: &http.Client{Timeout: 2 * time.Minute},
	}}
}

func (s *supabaseBlobs) req(method, path string, body io.Reader) (*http.Response, error) {
	r, err := http.NewRequest(method, s.url+"/storage/v1/object/"+path, body)
	if err != nil {
		return nil, err
	}
	r.Header.Set("Authorization", "Bearer "+s.key)
	r.Header.Set("apikey", s.key)
	return s.http.Do(r)
}

func storageErr(resp *http.Response) error {
	msg, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
	return fmt.Errorf("storage: %d %s", resp.StatusCode, strings.TrimSpace(string(msg)))
}

func (s *supabaseBlobs) Put(id string, data []byte) error {
	r, err := http.NewRequest(http.MethodPost, s.url+"/storage/v1/object/"+s.bucket+"/"+id, bytes.NewReader(data))
	if err != nil {
		return err
	}
	r.Header.Set("Authorization", "Bearer "+s.key)
	r.Header.Set("apikey", s.key)
	r.Header.Set("Content-Type", "application/octet-stream")
	r.Header.Set("x-upsert", "false")
	resp, err := s.http.Do(r)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode/100 != 2 {
		return storageErr(resp)
	}
	return nil
}

func (s *supabaseBlobs) Get(id string) (io.ReadCloser, error) {
	resp, err := s.req(http.MethodGet, s.bucket+"/"+id, nil)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode == http.StatusOK {
		return resp.Body, nil
	}
	defer resp.Body.Close()
	// Storage answers 400 or 404 for a missing object.
	if resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusBadRequest {
		return nil, errBlobNotFound
	}
	return nil, storageErr(resp)
}

func (s *supabaseBlobs) Delete(ids []string) error {
	for len(ids) > 0 {
		n := min(len(ids), 1000)
		body, _ := json.Marshal(map[string][]string{"prefixes": ids[:n]})
		r, err := http.NewRequest(http.MethodDelete, s.url+"/storage/v1/object/"+s.bucket, bytes.NewReader(body))
		if err != nil {
			return err
		}
		r.Header.Set("Authorization", "Bearer "+s.key)
		r.Header.Set("apikey", s.key)
		r.Header.Set("Content-Type", "application/json")
		resp, err := s.http.Do(r)
		if err != nil {
			return err
		}
		resp.Body.Close()
		if resp.StatusCode/100 != 2 {
			return fmt.Errorf("storage delete: %d", resp.StatusCode)
		}
		ids = ids[n:]
	}
	return nil
}

// ---- HTTP ----

func (s *Server) putBlob(w http.ResponseWriter, r *http.Request, u *User) {
	if r.ContentLength > maxBlobBytes {
		writeErr(w, http.StatusRequestEntityTooLarge, "file too large (max 48 MB)")
		return
	}
	id, size, err := s.blobs.Put(r.Body)
	if err != nil {
		log.Printf("blob upload: %v", err)
		writeErr(w, http.StatusBadRequest, "upload failed")
		return
	}
	if err := s.store.RecordBlob(id, u.ID, size); err != nil {
		log.Printf("blob record: %v", err)
		s.blobs.backend.Delete([]string{id})
		writeErr(w, http.StatusInternalServerError, "upload failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"id": id})
}

func (s *Server) getBlob(w http.ResponseWriter, r *http.Request, _ *User) {
	id := r.PathValue("id")
	if !blobIDRe.MatchString(id) {
		writeErr(w, http.StatusBadRequest, "bad id")
		return
	}
	if live, err := s.store.BlobLive(id); err != nil || !live {
		writeErr(w, http.StatusNotFound, "expired or not found")
		return
	}
	f, err := s.blobs.backend.Get(id)
	if err != nil {
		if !errors.Is(err, errBlobNotFound) {
			log.Printf("blob get: %v", err)
		}
		writeErr(w, http.StatusNotFound, "expired or not found")
		return
	}
	defer f.Close()
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Cache-Control", "private, max-age=31536000, immutable")
	io.Copy(w, f)
}
