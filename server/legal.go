package main

import (
	"embed"
	"net/http"
)

// Public pages the app stores link to (Play Store and App Store require a
// privacy policy URL). Built into the binary, so they ship with the server.

//go:embed legal/*.html
var legalPages embed.FS

func servePage(name string) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		b, err := legalPages.ReadFile("legal/" + name)
		if err != nil {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		w.Write(b)
	}
}
