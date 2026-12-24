package main

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"strings"
	"testing"
)

func TestServerProvesItself(t *testing.T) {
	ts, srv := newTestServerFull(t)
	if _, local := srv.store.(*Store); !local {
		if code := postJSON(t, ts.URL+"/v1/server/proof", map[string]string{"id": strings.Repeat("0", 64), "nonce": strings.Repeat("0", 64)}, nil); code != 404 {
			t.Fatalf("must be off on the real database: %d", code)
		}
		return
	}
	alice := login(t, ts.URL, "+923005550061", "Alice")
	key, id := sessionKey(alice.Token)
	nonce := strings.Repeat("ab", 32)
	var out struct{ Proof string }
	if code := postJSON(t, ts.URL+"/v1/server/proof", map[string]string{"id": id, "nonce": nonce}, &out); code != 200 {
		t.Fatalf("proof: %d", code)
	}
	m := hmac.New(sha256.New, []byte(key))
	m.Write([]byte(nonce))
	if out.Proof != hex.EncodeToString(m.Sum(nil)) || strings.Contains(out.Proof, alice.Token) {
		t.Fatal("wrong proof")
	}
	_, other := sessionKey("somebody else's")
	if code := postJSON(t, ts.URL+"/v1/server/proof", map[string]string{"id": other, "nonce": nonce}, nil); code != 404 {
		t.Fatalf("unknown session: %d", code)
	}
	srv.dev = false
	if code := postJSON(t, ts.URL+"/v1/server/proof", map[string]string{"id": id, "nonce": nonce}, nil); code != 404 {
		t.Fatalf("must be off on a real server: %d", code)
	}
}
