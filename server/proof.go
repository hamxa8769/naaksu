package main

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"regexp"
)

// A test server at home changes its address with the WiFi. The app then looks
// for it on the network, and before sending its login there it makes the
// server prove that it is the same one: only the server that gave out a
// session can answer for it. The session itself is never sent for this.
//
//	key   = sha256(token)          both sides can work it out
//	id    = sha256(key)            sent, to say which session
//	proof = HMAC(key, nonce)       the answer
//
// Dev mode only: a real server has a fixed, encrypted address.

var hex64 = regexp.MustCompile(`^[0-9a-f]{64}$`)

func sessionKey(token string) (key, id string) {
	k := sha256.Sum256([]byte(token))
	key = hex.EncodeToString(k[:])
	i := sha256.Sum256([]byte(key))
	return key, hex.EncodeToString(i[:])
}

func (s *Server) proveServer(w http.ResponseWriter, r *http.Request) {
	st, local := s.store.(*Store)
	if !s.dev || !local {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	var req struct {
		ID    string `json:"id"`
		Nonce string `json:"nonce"`
	}
	if decode(r, &req) != nil || !hex64.MatchString(req.ID) || !hex64.MatchString(req.Nonce) {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	rows, err := st.db.Query(`SELECT token FROM sessions`)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	defer rows.Close()
	for rows.Next() {
		var tok string
		if rows.Scan(&tok) != nil {
			break
		}
		if key, id := sessionKey(tok); id == req.ID {
			m := hmac.New(sha256.New, []byte(key))
			m.Write([]byte(req.Nonce))
			writeJSON(w, http.StatusOK, map[string]string{"proof": hex.EncodeToString(m.Sum(nil))})
			return
		}
	}
	writeErr(w, http.StatusNotFound, "not found")
}
