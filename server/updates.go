package main

import (
	"bytes"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"time"
)

// App updates. The operator copies the new installers and latest.json (made
// by app/tool/build_installers.ps1) into the updates directory:
//
//	updates/latest.json
//	updates/Naaksu-1.0.1.apk
//	updates/Naaksu-Setup-1.0.1.exe
//
// The app asks GET /v1/app/version, shows what is new, downloads the file
// for its platform from /downloads/<name>, checks its SHA-256 and installs it.
type updateInfo struct {
	Version string            `json:"version"` // "1.0.1"
	Build   int               `json:"build"`   // 2: compared with the app's build number
	Min     int               `json:"min"`     // builds below this must update first
	Notes   map[string]string `json:"notes"`   // "ur" (Roman Urdu) and "en"
	Files   map[string]string `json:"files"`   // platform ("android", "windows") -> file name
	SHA256  map[string]string `json:"sha256"`  // platform -> hex SHA-256 of that file
}

var updateFileRe = regexp.MustCompile(`^[A-Za-z0-9._-]{1,100}\.(apk|exe)$`)

type updates struct{ dir string }

// routesForUpdates is the update part of the API alone (tests).
func (s *Server) routesForUpdates() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /v1/app/version", s.updates.version)
	mux.HandleFunc("GET /downloads/{name}", s.updates.download)
	return mux
}

func (u updates) read() (*updateInfo, error) {
	raw, err := os.ReadFile(filepath.Join(u.dir, "latest.json"))
	if err != nil {
		return nil, err
	}
	raw = bytes.TrimPrefix(raw, []byte("\xef\xbb\xbf")) // Windows PowerShell writes a BOM
	var info updateInfo
	if err := json.Unmarshal(raw, &info); err != nil {
		return nil, err
	}
	for p, f := range info.Files {
		if !updateFileRe.MatchString(f) {
			delete(info.Files, p) // never point outside the directory
		}
	}
	return &info, nil
}

// version needs no sign-in: the welcome screen may also offer the update.
func (u updates) version(w http.ResponseWriter, r *http.Request) {
	info, err := u.read()
	if err != nil {
		writeJSON(w, http.StatusOK, map[string]any{"build": 0}) // nothing published
		return
	}
	w.Header().Set("Cache-Control", "no-cache")
	writeJSON(w, http.StatusOK, info)
}

func (u updates) download(w http.ResponseWriter, r *http.Request) {
	name := r.PathValue("name")
	if !updateFileRe.MatchString(name) {
		http.NotFound(w, r)
		return
	}
	f, err := os.Open(filepath.Join(u.dir, name))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || st.IsDir() {
		http.NotFound(w, r)
		return
	}
	if filepath.Ext(name) == ".apk" {
		w.Header().Set("Content-Type", "application/vnd.android.package-archive")
	} else {
		w.Header().Set("Content-Type", "application/octet-stream")
	}
	w.Header().Set("Content-Disposition", `attachment; filename="`+name+`"`)
	http.ServeContent(w, r, name, st.ModTime().Truncate(time.Second), f) // supports resuming
}
