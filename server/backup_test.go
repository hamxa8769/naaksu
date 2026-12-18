package main

import (
	"bytes"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestBackup(t *testing.T) {
	store := testDB(t)
	dir := t.TempDir()
	disk := &diskBlobs{dir: dir}
	ts := httptest.NewServer((&Server{store: store, hub: NewHub(store), blobs: &BlobStore{backend: disk}, dev: true}).routes())
	defer ts.Close()
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	raw := func(method, path, token string, body []byte) (int, []byte) {
		req, _ := http.NewRequest(method, ts.URL+path, bytes.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+token)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		b, _ := io.ReadAll(resp.Body)
		return resp.StatusCode, b
	}

	if code, _ := raw("GET", "/v1/backup/info", alice.Token, nil); code != 404 {
		t.Fatalf("info without backup: %d", code)
	}
	if code, _ := raw("PUT", "/v1/backup", alice.Token, []byte("first")); code != 200 {
		t.Fatalf("put: %d", code)
	}
	first, err := store.Backup(alice.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	if code, _ := raw("PUT", "/v1/backup", alice.Token, []byte("second backup")); code != 200 {
		t.Fatalf("replace: %d", code)
	}
	if code, b := raw("GET", "/v1/backup", alice.Token, nil); code != 200 || string(b) != "second backup" {
		t.Fatalf("get: %d %q", code, b)
	}
	if _, err := disk.Get(first.BlobID); err != errBlobNotFound {
		t.Fatalf("old backup file still there: %v", err)
	}
	// Private: nobody else gets it, not even by blob id.
	cur, _ := store.Backup(alice.User.ID)
	if code, _ := raw("GET", "/v1/backup", bob.Token, nil); code != 404 {
		t.Fatalf("bob sees a backup: %d", code)
	}
	if code, _ := raw("GET", "/v1/blobs/"+cur.BlobID, bob.Token, nil); code != 404 {
		t.Fatalf("backup served as attachment: %d", code)
	}
	// Survives the 30-day sweep.
	disk.sweep(time.Now().Add(time.Hour), store.BlobInUse)
	if code, _ := raw("GET", "/v1/backup", alice.Token, nil); code != 200 {
		t.Fatalf("swept away: %d", code)
	}
	// Deleting the account deletes the file.
	if code := doJSON(t, "DELETE", ts.URL+"/v1/me", alice.Token, map[string]string{"confirm": "DELETE"}, nil); code != 200 {
		t.Fatalf("delete account: %d", code)
	}
	if _, err := disk.Get(cur.BlobID); err != errBlobNotFound {
		t.Fatalf("backup outlived the account: %v", err)
	}
}
