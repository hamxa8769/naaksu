package main

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeStorage mimics the parts of the Supabase Storage API the server uses.
func fakeStorage(t *testing.T, key string) (*httptest.Server, map[string][]byte) {
	var mu sync.Mutex
	objs := map[string][]byte{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer "+key || r.Header.Get("apikey") != key {
			w.WriteHeader(403)
			return
		}
		path := strings.TrimPrefix(r.URL.Path, "/storage/v1/object/")
		mu.Lock()
		defer mu.Unlock()
		switch r.Method {
		case http.MethodPost:
			if _, ok := objs[path]; ok {
				w.WriteHeader(409)
				return
			}
			objs[path], _ = io.ReadAll(r.Body)
			w.Write([]byte(`{"Key":"` + path + `"}`))
		case http.MethodGet:
			b, ok := objs[path]
			if !ok {
				w.WriteHeader(400)
				w.Write([]byte(`{"statusCode":"404","error":"not_found"}`))
				return
			}
			w.Write(b)
		case http.MethodDelete:
			var req struct{ Prefixes []string }
			json.NewDecoder(r.Body).Decode(&req)
			for _, p := range req.Prefixes {
				delete(objs, path+"/"+p)
			}
			w.Write([]byte(`[]`))
		}
	}))
	t.Cleanup(srv.Close)
	return srv, objs
}

func TestSupabaseBlobs(t *testing.T) {
	srv, objs := fakeStorage(t, "svc-key")
	bs := NewSupabaseBlobStore(srv.URL+"/", "svc-key", "naaksu-blobs")

	id, size, err := bs.Put(strings.NewReader("encrypted-bytes"))
	if err != nil || size != 15 || !blobIDRe.MatchString(id) {
		t.Fatalf("put: %q %d %v", id, size, err)
	}
	if string(objs["naaksu-blobs/"+id]) != "encrypted-bytes" {
		t.Fatalf("stored: %v", objs)
	}
	rc, err := bs.backend.Get(id)
	if err != nil {
		t.Fatal(err)
	}
	b, _ := io.ReadAll(rc)
	rc.Close()
	if string(b) != "encrypted-bytes" {
		t.Fatalf("get: %q", b)
	}
	if err := bs.backend.Delete([]string{id}); err != nil {
		t.Fatal(err)
	}
	if _, err := bs.backend.Get(id); !errors.Is(err, errBlobNotFound) {
		t.Fatalf("after delete: %v", err)
	}
	if _, _, err := bs.Put(strings.NewReader("")); err == nil {
		t.Fatal("empty upload accepted")
	}

	bad := NewSupabaseBlobStore(srv.URL, "wrong", "naaksu-blobs")
	if _, _, err := bad.Put(strings.NewReader("x")); err == nil {
		t.Fatal("wrong key accepted")
	}
}

// Profile photos survive the 30-day disk sweep; other old files go.
func TestDiskSweepKeepsPhotos(t *testing.T) {
	dir := t.TempDir()
	d := &diskBlobs{dir: dir}
	photo, old := newBlobID(), newBlobID()
	d.Put(photo, []byte("p"))
	d.Put(old, []byte("o"))
	d.sweep(farFuture, func(id string) bool { return id == photo })
	f, err := d.Get(photo)
	if err != nil {
		t.Fatal("photo removed")
	}
	f.Close()
	if _, err := d.Get(old); !errors.Is(err, errBlobNotFound) {
		t.Fatal("old blob kept")
	}
}

var farFuture = mustTime("2100-01-01T00:00:00Z")

func mustTime(s string) time.Time {
	tm, err := time.Parse(time.RFC3339, s)
	if err != nil {
		panic(err)
	}
	return tm
}
