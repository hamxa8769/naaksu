package main

import (
	"errors"
	"io"
	"log"
	"net/http"
	"strconv"
)

// Encrypted chat backup. The phone encrypts the backup with a key derived
// from a password that never leaves it, so this is one opaque file per
// account: the server can store, replace, return and delete it, nothing else.
// A forgotten password cannot be recovered.

type BackupInfo struct {
	BlobID    string `json:"-"`
	Size      int64  `json:"size"`
	UpdatedAt int64  `json:"updatedAt"` // ms
}

func (s *Server) putBackup(w http.ResponseWriter, r *http.Request, u *User) {
	if r.ContentLength > maxBackupBytes {
		writeErr(w, http.StatusRequestEntityTooLarge, "backup bohat bara hai (max 16 MB)")
		return
	}
	if !s.limits.backupsPerUsr.allow(u.ID) {
		tooMany(w)
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, maxBackupBytes)
	id, size, err := s.blobs.Put(r.Body)
	if err != nil {
		log.Printf("backup upload: %v", err)
		writeErr(w, http.StatusBadRequest, "backup upload nahi ho saka")
		return
	}
	// The new file is safely stored before the old one is forgotten.
	old, err := s.store.SetBackup(u.ID, id, size)
	if err != nil {
		log.Printf("backup record: %v", err)
		s.blobs.backend.Delete([]string{id})
		writeErr(w, http.StatusInternalServerError, "backup save nahi ho saka")
		return
	}
	s.dropBlob(old)
	writeJSON(w, http.StatusOK, BackupInfo{Size: size, UpdatedAt: nowMs()})
}

// backupInfo answers 404 when the account has no backup.
func (s *Server) backupInfo(w http.ResponseWriter, r *http.Request, u *User) {
	b, err := s.store.Backup(u.ID)
	if err != nil {
		backupErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, b)
}

func (s *Server) getBackup(w http.ResponseWriter, r *http.Request, u *User) {
	b, err := s.store.Backup(u.ID)
	if err != nil {
		backupErr(w, err)
		return
	}
	f, err := s.blobs.backend.Get(b.BlobID)
	if err != nil {
		if errors.Is(err, errBlobNotFound) {
			err = ErrNotFound
		}
		backupErr(w, err)
		return
	}
	defer f.Close()
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Content-Length", strconv.FormatInt(b.Size, 10))
	w.Header().Set("Cache-Control", "no-store")
	io.Copy(w, f)
}

func (s *Server) deleteBackup(w http.ResponseWriter, r *http.Request, u *User) {
	old, err := s.store.DeleteBackup(u.ID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	s.dropBlob(old)
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func backupErr(w http.ResponseWriter, err error) {
	if errors.Is(err, ErrNotFound) {
		writeErr(w, http.StatusNotFound, "koi backup nahi mila")
		return
	}
	log.Printf("backup: %v", err)
	writeErr(w, http.StatusInternalServerError, "error")
}

func (s *Server) dropBlob(id string) {
	if id == "" {
		return
	}
	if err := s.blobs.backend.Delete([]string{id}); err != nil {
		log.Printf("delete blob %s: %v", id, err)
	}
}
