package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
)

func TestAppUpdates(t *testing.T) {
	dir := t.TempDir()
	srv := httptest.NewServer((&Server{updates: updates{dir: dir}}).routesForUpdates())
	defer srv.Close()

	// Nothing published yet.
	var none struct{ Build int }
	if code := doJSON(t, "GET", srv.URL+"/v1/app/version", "", nil, &none); code != 200 || none.Build != 0 {
		t.Fatalf("empty: %d %+v", code, none)
	}
	os.WriteFile(filepath.Join(dir, "Naaksu-1.0.1.apk"), []byte("apk-bytes"), 0o644)
	os.WriteFile(filepath.Join(dir, "latest.json"), []byte("\xef\xbb\xbf"+`{"version":"1.0.1","build":2,"min":1,
		"notes":{"en":"Fixes"},"files":{"android":"Naaksu-1.0.1.apk","windows":"../../etc/passwd"},"sha256":{"android":"ab"}}`), 0o644)
	var info updateInfo
	doJSON(t, "GET", srv.URL+"/v1/app/version", "", nil, &info)
	if info.Build != 2 || info.Files["android"] != "Naaksu-1.0.1.apk" {
		t.Fatalf("info: %+v", info)
	}
	if _, ok := info.Files["windows"]; ok {
		t.Fatal("a path outside the directory was offered")
	}
	r, err := http.Get(srv.URL + "/downloads/Naaksu-1.0.1.apk")
	if err != nil {
		t.Fatal(err)
	}
	body, _ := io.ReadAll(r.Body)
	r.Body.Close()
	if string(body) != "apk-bytes" || r.Header.Get("Content-Type") != "application/vnd.android.package-archive" {
		t.Fatalf("download: %q %s", body, r.Header.Get("Content-Type"))
	}
	if r, _ := http.Get(srv.URL + "/downloads/latest.json"); r.StatusCode != 404 {
		t.Fatalf("only installers are served, got %d", r.StatusCode)
	}
}
