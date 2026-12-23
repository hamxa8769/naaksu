package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/oauth2"
)

type fakePusher struct {
	mu    sync.Mutex
	sent  []string
	kinds []pushKind
	gone  map[string]bool
}

func (f *fakePusher) Push(ctx context.Context, token string, kind pushKind) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.kinds = append(f.kinds, kind)
	f.sent = append(f.sent, token)
	if f.gone[token] {
		return errTokenGone
	}
	return nil
}

func (f *fakePusher) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.sent)
}

func TestPushWakesOfflineRecipient(t *testing.T) {
	store := testDB(t)
	fp := &fakePusher{gone: map[string]bool{"old-token-xxxxxxxxxxxxxxxx": true}}
	hub := NewHub(store)
	hub.notify = newNotifier(store, fp)
	blobs, _ := NewBlobStore(t.TempDir(), nil)
	ts := httptest.NewServer((&Server{store: store, hub: hub, blobs: blobs, dev: true}).routes())
	defer ts.Close()

	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	if code := doJSON(t, "PUT", ts.URL+"/v1/push", bob.Token, map[string]string{"token": "short"}, nil); code != 400 {
		t.Fatalf("short token accepted: %d", code)
	}
	for _, tok := range []string{"bob-phone-token-xxxxxxxxxxxx", "old-token-xxxxxxxxxxxxxxxx"} {
		if code := doJSON(t, "PUT", ts.URL+"/v1/push", bob.Token, map[string]string{"token": tok, "platform": "android"}, nil); code != 200 {
			t.Fatalf("save token: %d", code)
		}
	}

	a := dial(t, ts.URL, alice.Token)
	// Bob offline: a burst of three messages gives one wake-up per device.
	for _, id := range []string{"p1", "p2", "p3"} {
		a.send(Frame{Type: "send", ID: id, To: bob.User.ID, Body: "x", Kind: "whisper", Ts: 1})
		a.until("ack")
	}
	waitFor(t, func() bool { return fp.count() == 2 })
	time.Sleep(100 * time.Millisecond)
	if fp.count() != 2 {
		t.Fatalf("burst not collapsed: %v", fp.sent)
	}
	// The dead token was removed.
	if toks, _ := store.PushTokens(bob.User.ID); len(toks) != 1 || toks[0] != "bob-phone-token-xxxxxxxxxxxx" {
		t.Fatalf("tokens: %v", toks)
	}

	// Carol is online: no push for her.
	carol := login(t, ts.URL, "+923003333333", "Carol")
	doJSON(t, "PUT", ts.URL+"/v1/push", carol.Token, map[string]string{"token": "carol-token-xxxxxxxxxxxxxx"}, nil)
	dial(t, ts.URL, carol.Token)
	before := fp.count()
	a.send(Frame{Type: "send", ID: "p5", To: carol.User.ID, Body: "x", Kind: "whisper", Ts: 1})
	a.until("ack")
	time.Sleep(150 * time.Millisecond)
	if fp.count() != before {
		t.Fatal("pushed to an online user")
	}

	// Logout-style removal.
	if code := doJSON(t, "DELETE", ts.URL+"/v1/push", bob.Token, map[string]string{"token": "bob-phone-token-xxxxxxxxxxxx"}, nil); code != 200 {
		t.Fatalf("delete token: %d", code)
	}
	if toks, _ := store.PushTokens(bob.User.ID); len(toks) != 0 {
		t.Fatalf("token left: %v", toks)
	}
}

func waitFor(t *testing.T, ok func() bool) {
	t.Helper()
	for i := 0; i < 100; i++ {
		if ok() {
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatal("timed out")
}

func TestFCMRequestShape(t *testing.T) {
	var got map[string]any
	var auth, path string
	status := 200
	reply := `{"name":"projects/p/messages/1"}`
	up := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		auth, path = r.Header.Get("Authorization"), r.URL.Path
		b, _ := io.ReadAll(r.Body)
		json.Unmarshal(b, &got)
		w.WriteHeader(status)
		w.Write([]byte(reply))
	}))
	defer up.Close()
	p := &fcmPusher{project: "naaksu-test", baseURL: up.URL, http: up.Client(),
		tokens: oauth2.StaticTokenSource(&oauth2.Token{AccessToken: "at-1"})}

	if err := p.Push(context.Background(), "device-1", pushMessage); err != nil {
		t.Fatal(err)
	}
	if auth != "Bearer at-1" || path != "/v1/projects/naaksu-test/messages:send" {
		t.Fatalf("auth/path: %q %q", auth, path)
	}
	msg := got["message"].(map[string]any)
	raw, _ := json.Marshal(msg)
	if msg["token"] != "device-1" || !strings.Contains(string(raw), `Naya message"`) || !strings.Contains(string(raw), `"priority":"high"`) {
		t.Fatalf("message: %s", raw)
	}
	if _, shown := msg["notification"]; shown {
		t.Fatal("Android must get data only: the phone writes the notification itself")
	}

	status, reply = 404, `{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}`
	if err := p.Push(context.Background(), "device-1", pushMessage); err != errTokenGone {
		t.Fatalf("want errTokenGone, got %v", err)
	}
}
