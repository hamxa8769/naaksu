package main

import (
	"bytes"
	"context"
	"crypto/mlkem"
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

// testDB is SQLite, or Postgres when TEST_DATABASE_URL is set (a throwaway
// database with the Supabase migration applied; its naaksu tables are emptied).
func testDB(t *testing.T) DB {
	t.Helper()
	if dsn := os.Getenv("TEST_DATABASE_URL"); dsn != "" {
		pg, err := OpenPGStore(dsn)
		if err != nil {
			t.Fatal(err)
		}
		for _, tbl := range []string{"backups", "reports", "push_tokens", "blocks", "agent_calls", "blobs", "pending_receipts", "pending_messages",
			"one_time_prekeys", "identity_keys", "sessions", "otp_codes", "users"} {
			if _, err := pg.db.Exec(`DELETE FROM naaksu.` + tbl); err != nil {
				t.Fatal(err)
			}
		}
		t.Cleanup(func() { pg.Close() })
		return pg
	}
	store, err := OpenStore(filepath.Join(t.TempDir(), "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { store.Close() })
	return store
}

func newTestServer(t *testing.T) *httptest.Server {
	t.Helper()
	ts, _ := newTestServerStore(t)
	return ts
}

func newTestServerStore(t *testing.T) (*httptest.Server, DB) {
	t.Helper()
	ts, s := newTestServerFull(t)
	return ts, s.store
}

func newTestServerFull(t *testing.T) (*httptest.Server, *Server) {
	t.Helper()
	store := testDB(t)
	blobs, err := NewBlobStore(t.TempDir(), nil)
	if err != nil {
		t.Fatal(err)
	}
	s := &Server{store: store, hub: NewHub(store), blobs: blobs, dev: true}
	ts := httptest.NewServer(s.routes())
	t.Cleanup(ts.Close)
	return ts, s
}

func postJSON(t *testing.T, url string, body any, out any) int {
	t.Helper()
	b, _ := json.Marshal(body)
	resp, err := http.Post(url, "application/json", bytes.NewReader(b))
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	if out != nil {
		json.NewDecoder(resp.Body).Decode(out)
	}
	return resp.StatusCode
}

type session struct {
	Token string `json:"token"`
	User  User   `json:"user"`
}

func login(t *testing.T, base, phone, name string) session {
	t.Helper()
	var otp struct {
		DevCode string `json:"devCode"`
	}
	if code := postJSON(t, base+"/v1/auth/request-otp", map[string]string{"phone": phone}, &otp); code != 200 {
		t.Fatalf("request-otp: %d", code)
	}
	var wrong map[string]any
	if code := postJSON(t, base+"/v1/auth/verify", map[string]string{"phone": phone, "code": "000000x"}, &wrong); code != 401 {
		t.Fatalf("wrong code accepted: %d", code)
	}
	var s session
	if code := postJSON(t, base+"/v1/auth/verify", map[string]string{"phone": phone, "code": otp.DevCode, "name": name}, &s); code != 200 {
		t.Fatalf("verify: %d", code)
	}
	if s.Token == "" || s.User.ID == "" {
		t.Fatal("empty session")
	}
	return s
}

type wsClient struct {
	t       *testing.T
	conn    *websocket.Conn
	pending []Frame // read while waiting for "synced"
}

func dial(t *testing.T, base, token string) *wsClient {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	url := "ws" + strings.TrimPrefix(base, "http") + "/v1/ws?token=" + token
	conn, _, err := websocket.Dial(ctx, url, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.CloseNow() })
	c := &wsClient{t: t, conn: conn}
	if f := c.next(); f.Type != "hello" {
		t.Fatalf("want hello, got %+v", f)
	}
	// Queued messages come before "synced"; keep them for the test to read.
	var early []Frame
	for f := c.next(); f.Type != "synced"; f = c.next() {
		early = append(early, f)
	}
	c.pending = early
	return c
}

func (c *wsClient) send(f Frame) {
	b, _ := json.Marshal(f)
	if err := c.conn.Write(context.Background(), websocket.MessageText, b); err != nil {
		c.t.Fatal(err)
	}
}

func (c *wsClient) next() Frame {
	c.t.Helper()
	if len(c.pending) > 0 {
		f := c.pending[0]
		c.pending = c.pending[1:]
		return f
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_, data, err := c.conn.Read(ctx)
	if err != nil {
		c.t.Fatalf("read: %v", err)
	}
	var f Frame
	json.Unmarshal(data, &f)
	return f
}

// until skips frames (e.g. presence) until one of the wanted type arrives.
func (c *wsClient) until(typ string) Frame {
	c.t.Helper()
	for i := 0; i < 20; i++ {
		if f := c.next(); f.Type == typ {
			return f
		}
	}
	c.t.Fatalf("no %s frame", typ)
	return Frame{}
}

func TestOfflineDeliveryAndTicks(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+92 300 1111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	// Lookup by phone works with formatting.
	req, _ := http.NewRequest("GET", ts.URL+"/v1/users/lookup?phone=%2B92-300-2222222", nil)
	req.Header.Set("Authorization", "Bearer "+alice.Token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("lookup: %v %v", err, resp.StatusCode)
	}
	resp.Body.Close()

	a := dial(t, ts.URL, alice.Token)

	// Bob is offline: message is queued, Alice still gets the server ack.
	a.send(Frame{Type: "send", ID: "m1", To: bob.User.ID, Body: "salam", Kind: "whisper", Ts: 1})
	ack := a.until("ack")
	if ack.ID != "m1" || ack.ServerTs == 0 {
		t.Fatalf("bad ack %+v", ack)
	}
	// Resending the same id (lost ack) is idempotent.
	a.send(Frame{Type: "send", ID: "m1", To: bob.User.ID, Body: "salam", Kind: "whisper", Ts: 1})
	if again := a.until("ack"); again.ServerTs != ack.ServerTs {
		t.Fatalf("resend changed serverTs: %d vs %d", again.ServerTs, ack.ServerTs)
	}

	// Alice watches Bob's presence.
	a.send(Frame{Type: "presence_sub", Users: []string{bob.User.ID}})
	if p := a.until("presence"); p.Online == nil || *p.Online {
		t.Fatalf("bob should be offline: %+v", p)
	}

	// Bob connects and receives the queued message exactly once.
	b := dial(t, ts.URL, bob.Token)
	batch := b.until("messages")
	if len(batch.Messages) != 1 || batch.Messages[0].Body != "salam" || batch.Messages[0].From != alice.User.ID {
		t.Fatalf("bad batch %+v", batch)
	}
	if p := a.until("presence"); !*p.Online {
		t.Fatal("bob should be online")
	}

	// Delivered receipt -> Alice gets double tick, server drops the message.
	b.send(Frame{Type: "receipt", Status: "delivered", IDs: []string{"m1"}})
	r := a.until("receipts")
	if len(r.Receipts) != 1 || r.Receipts[0].Status != "delivered" || r.Receipts[0].ID != "m1" {
		t.Fatalf("bad receipt %+v", r)
	}

	// Read receipt -> blue tick.
	b.send(Frame{Type: "receipt", Status: "read", IDs: []string{"m1"}, To: alice.User.ID})
	if r := a.until("receipts"); r.Receipts[0].Status != "read" {
		t.Fatalf("bad read receipt %+v", r)
	}

	// Live message while both online.
	b.send(Frame{Type: "typing", To: alice.User.ID})
	if f := a.until("typing"); f.From != bob.User.ID {
		t.Fatalf("bad typing %+v", f)
	}
	b.send(Frame{Type: "send", ID: "m2", To: alice.User.ID, Body: "walaikum salam", Kind: "whisper", Ts: 2})
	if m := a.until("message"); m.Messages[0].Body != "walaikum salam" {
		t.Fatalf("bad live message %+v", m)
	}

	// Bob reconnects: m1 must not be redelivered.
	b.conn.Close(websocket.StatusNormalClosure, "")
	if p := a.until("presence"); *p.Online || p.LastSeen == 0 {
		t.Fatalf("bob should be offline with last seen: %+v", p)
	}
	b2 := dial(t, ts.URL, bob.Token)
	b2.send(Frame{Type: "ping"})
	if f := b2.next(); f.Type != "pong" {
		t.Fatalf("expected no queued messages, got %+v", f)
	}
}

func TestReceiptQueuedWhileSenderOffline(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	a := dial(t, ts.URL, alice.Token)
	a.send(Frame{Type: "send", ID: "x1", To: bob.User.ID, Body: "hi", Kind: "prekey", Ts: 1})
	a.until("ack")
	a.conn.Close(websocket.StatusNormalClosure, "")

	b := dial(t, ts.URL, bob.Token)
	b.until("messages")
	b.send(Frame{Type: "receipt", Status: "delivered", IDs: []string{"x1"}})
	b.send(Frame{Type: "ping"})
	b.until("pong")

	a2 := dial(t, ts.URL, alice.Token)
	r := a2.until("receipts")
	if len(r.Receipts) != 1 || r.Receipts[0].ID != "x1" || r.Receipts[0].Status != "delivered" {
		t.Fatalf("bad queued receipt %+v", r)
	}
}

func TestValidation(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	a := dial(t, ts.URL, alice.Token)

	a.send(Frame{Type: "send", ID: "s", To: alice.User.ID, Body: "self", Kind: "whisper"})
	if f := a.until("error"); f.Error == "" {
		t.Fatal("self send should fail")
	}
	a.send(Frame{Type: "send", ID: "u", To: "nobody", Body: "x", Kind: "whisper"})
	if f := a.until("error"); f.Error != "unknown recipient" {
		t.Fatalf("got %+v", f)
	}
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "03001234567"}, nil); code != 400 {
		t.Fatalf("local-format phone should be rejected, got %d", code)
	}
	resp, _ := http.Get(ts.URL + "/v1/me")
	if resp.StatusCode != 401 {
		t.Fatalf("me without token: %d", resp.StatusCode)
	}
}

func TestPlaintextRejected(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	a := dial(t, ts.URL, alice.Token)
	for _, kind := range []string{"", "text"} {
		a.send(Frame{Type: "send", ID: "p" + kind, To: bob.User.ID, Body: "plain", Kind: kind})
		if f := a.until("error"); f.Error != "messages must be end-to-end encrypted" {
			t.Fatalf("kind %q: got %+v", kind, f)
		}
	}
}

func doJSON(t *testing.T, method, url, token string, body any, out any) int {
	t.Helper()
	var rd *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rd = bytes.NewReader(b)
	} else {
		rd = bytes.NewReader(nil)
	}
	req, _ := http.NewRequest(method, url, rd)
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	if out != nil {
		json.NewDecoder(resp.Body).Decode(out)
	}
	return resp.StatusCode
}

func b64(n int, fill byte) string {
	b := bytes.Repeat([]byte{fill}, n)
	b[0] = 5
	return base64.StdEncoding.EncodeToString(b)
}

func upload(identity byte, preKeyIDs ...int) KeyUpload {
	k := KeyUpload{
		RegistrationID: 1234,
		IdentityKey:    b64(33, identity),
		SignedPreKey:   SignedPreKey{ID: 1, PublicKey: b64(33, 9), Signature: b64(64, 8)},
	}
	for _, id := range preKeyIDs {
		k.PreKeys = append(k.PreKeys, OneTimePreKey{ID: id, PublicKey: b64(33, byte(id))})
	}
	return k
}

func TestKeyDirectory(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	// No keys yet.
	if code := doJSON(t, "GET", ts.URL+"/v1/keys/"+bob.User.ID, alice.Token, nil, nil); code != 404 {
		t.Fatalf("bundle before upload: %d", code)
	}
	// Bad keys are refused.
	bad := upload(1, 1)
	bad.SignedPreKey.Signature = b64(10, 8)
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, bad, nil); code != 400 {
		t.Fatalf("bad upload: %d", code)
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, upload(1, 1, 2), nil); code != 200 {
		t.Fatalf("upload: %d", code)
	}
	var st struct {
		IdentityKey string `json:"identityKey"`
		PreKeys     int    `json:"preKeys"`
	}
	doJSON(t, "GET", ts.URL+"/v1/keys", bob.Token, nil, &st)
	if st.PreKeys != 2 || st.IdentityKey != b64(33, 1) {
		t.Fatalf("status %+v", st)
	}

	// Each fetch consumes one one-time prekey; then only the signed prekey remains.
	seen := map[int]bool{}
	for i := 0; i < 3; i++ {
		var b KeyBundle
		if code := doJSON(t, "GET", ts.URL+"/v1/keys/"+bob.User.ID, alice.Token, nil, &b); code != 200 {
			t.Fatalf("bundle: %d", code)
		}
		if b.IdentityKey != b64(33, 1) || b.SignedPreKey.Signature != b64(64, 8) || b.RegistrationID != 1234 {
			t.Fatalf("bundle %+v", b)
		}
		if i < 2 {
			if b.PreKey == nil || seen[b.PreKey.ID] {
				t.Fatalf("fetch %d: prekey %+v", i, b.PreKey)
			}
			seen[b.PreKey.ID] = true
		} else if b.PreKey != nil {
			t.Fatalf("prekeys should be used up, got %+v", b.PreKey)
		}
	}

	// The quantum-safe key: checked, handed out, and gone when an older app
	// uploads without one.
	dk, err := mlkem.GenerateKey768()
	if err != nil {
		t.Fatal(err)
	}
	q := upload(1, 3)
	q.SignedPreKey.KemKey = base64.StdEncoding.EncodeToString(dk.EncapsulationKey().Bytes())
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, q, nil); code != 400 {
		t.Fatalf("unsigned kem key: %d", code)
	}
	q.SignedPreKey.KemSig = b64(64, 7)
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, q, nil); code != 200 {
		t.Fatalf("kem upload: %d", code)
	}
	var kst struct {
		Kem bool `json:"kem"`
	}
	var kb KeyBundle
	doJSON(t, "GET", ts.URL+"/v1/keys", bob.Token, nil, &kst)
	doJSON(t, "GET", ts.URL+"/v1/keys/"+bob.User.ID, alice.Token, nil, &kb)
	if !kst.Kem || kb.SignedPreKey.KemKey != q.SignedPreKey.KemKey || kb.SignedPreKey.KemSig != b64(64, 7) {
		t.Fatalf("kem status %+v bundle %+v", kst, kb.SignedPreKey)
	}
	q.SignedPreKey.KemKey = b64(1184, 0xff) // right length, not a key
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, q, nil); code != 400 {
		t.Fatalf("broken kem key: %d", code)
	}
	doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, upload(1), nil)
	doJSON(t, "GET", ts.URL+"/v1/keys", bob.Token, nil, &kst)
	if kst.Kem {
		t.Fatal("kem key should be gone")
	}

	// A new identity (reinstall) drops prekeys of the old one.
	doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, upload(1, 5, 6), nil)
	doJSON(t, "PUT", ts.URL+"/v1/keys", bob.Token, upload(2, 7), nil)
	doJSON(t, "GET", ts.URL+"/v1/keys", bob.Token, nil, &st)
	if st.PreKeys != 1 || st.IdentityKey != b64(33, 2) {
		t.Fatalf("after new identity %+v", st)
	}
}

func TestBlobs(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	req, _ := http.NewRequest("POST", ts.URL+"/v1/blobs", bytes.NewReader([]byte("ciphertext-bytes")))
	if resp, _ := http.DefaultClient.Do(req); resp.StatusCode != 401 {
		t.Fatalf("upload without token: %d", resp.StatusCode)
	}
	req, _ = http.NewRequest("POST", ts.URL+"/v1/blobs", bytes.NewReader([]byte("ciphertext-bytes")))
	req.Header.Set("Authorization", "Bearer "+alice.Token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("upload: %v %v", err, resp.StatusCode)
	}
	var up struct{ ID string }
	json.NewDecoder(resp.Body).Decode(&up)
	resp.Body.Close()

	req, _ = http.NewRequest("GET", ts.URL+"/v1/blobs/"+up.ID, nil)
	req.Header.Set("Authorization", "Bearer "+bob.Token)
	resp, _ = http.DefaultClient.Do(req)
	got := new(bytes.Buffer)
	got.ReadFrom(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 || got.String() != "ciphertext-bytes" {
		t.Fatalf("download: %d %q", resp.StatusCode, got.String())
	}
	for _, bad := range []string{"../server.go", "nothex"} {
		req, _ = http.NewRequest("GET", ts.URL+"/v1/blobs/"+bad, nil)
		req.Header.Set("Authorization", "Bearer "+bob.Token)
		if resp, _ := http.DefaultClient.Do(req); resp.StatusCode == 200 {
			t.Fatalf("bad id %q served", bad)
		}
	}
}

func TestEmailSignupAndProfile(t *testing.T) {
	ts := newTestServer(t)
	var otp struct {
		Email   string `json:"email"`
		DevCode string `json:"devCode"`
	}
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"email": "  Ali@Example.COM "}, &otp); code != 200 {
		t.Fatalf("request: %d", code)
	}
	if otp.Email != "ali@example.com" || len(otp.DevCode) != 6 {
		t.Fatalf("otp %+v", otp)
	}
	// Asking again at once is refused (resend timer).
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"email": "ali@example.com"}, nil); code != 429 {
		t.Fatalf("resend too soon: %d", code)
	}
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"email": "not-an-email"}, nil); code != 400 {
		t.Fatalf("bad email: %d", code)
	}
	var v struct {
		Token string `json:"token"`
		User  User   `json:"user"`
		IsNew bool   `json:"isNew"`
	}
	if code := postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"email": "ali@example.com", "code": otp.DevCode}, &v); code != 200 {
		t.Fatalf("verify: %d", code)
	}
	if !v.IsNew || v.User.Email != "ali@example.com" || v.User.Phone != "" {
		t.Fatalf("verify %+v", v)
	}

	// Profile set-up: name is required.
	if code := doJSON(t, "PUT", ts.URL+"/v1/me", v.Token, map[string]string{"name": "  "}, nil); code != 400 {
		t.Fatalf("empty name: %d", code)
	}
	var me User
	if code := doJSON(t, "PUT", ts.URL+"/v1/me", v.Token, map[string]string{"name": "Ali", "about": "Naaksu par hoon"}, &me); code != 200 {
		t.Fatalf("profile: %d", code)
	}
	if me.Name != "Ali" || me.About != "Naaksu par hoon" {
		t.Fatalf("me %+v", me)
	}

	// Others can find the account by email.
	bob := login(t, ts.URL, "+923002222222", "Bob")
	var found User
	if code := doJSON(t, "GET", ts.URL+"/v1/users/lookup?email=ALI@example.com", bob.Token, nil, &found); code != 200 || found.ID != v.User.ID {
		t.Fatalf("lookup: %d %+v", code, found)
	}
}

func TestUsersTableMigration(t *testing.T) {
	path := filepath.Join(t.TempDir(), "old.db")
	old, err := sql.Open("sqlite", "file:"+path)
	if err != nil {
		t.Fatal(err)
	}
	_, err = old.Exec(`CREATE TABLE users (id TEXT PRIMARY KEY, phone TEXT NOT NULL UNIQUE, name TEXT NOT NULL DEFAULT '',
		last_seen INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL);
		CREATE TABLE sessions (token TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id), created_at INTEGER NOT NULL);
		INSERT INTO users VALUES ('u1', '+923001111111', 'Old Alice', 5, 1);
		INSERT INTO sessions VALUES ('tok', 'u1', 1);`)
	if err != nil {
		t.Fatal(err)
	}
	old.Close()

	store, err := OpenStore(path)
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	u, err := store.UserForToken("tok")
	if err != nil || u.Name != "Old Alice" || u.Phone != "+923001111111" || u.Email != "" {
		t.Fatalf("after migration: %+v %v", u, err)
	}
	if _, isNew, err := store.UpsertUser(Identity{Value: "new@example.com", Email: true}, "N"); err != nil || !isNew {
		t.Fatalf("email user: %v %v", isNew, err)
	}
}

func TestLiveTypingIsPassedOnNotKept(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	a := dial(t, ts.URL, alice.Token)
	b := dial(t, ts.URL, bob.Token)
	a.send(Frame{Type: "live", To: bob.User.ID, Body: "c2VjcmV0"})
	if f := b.until("live"); f.From != alice.User.ID || f.Body != "c2VjcmV0" {
		t.Fatalf("bob got %+v", f)
	}
	// Too big, or to nobody: refused.
	a.send(Frame{Type: "live", To: bob.User.ID, Body: strings.Repeat("x", 5000)})
	if f := a.until("error"); f.Error == "" {
		t.Fatal("no error for a huge live frame")
	}
	// Nothing was stored for later.
	b.conn.CloseNow()
	a.send(Frame{Type: "live", To: bob.User.ID, Body: "bGF0ZXI="})
	time.Sleep(100 * time.Millisecond)
	b2 := dial(t, ts.URL, bob.Token)
	b2.send(Frame{Type: "ping"})
	for i := 0; i < 5; i++ {
		if f := b2.next(); f.Type == "live" {
			t.Fatal("a live frame was kept for later")
		} else if f.Type == "pong" {
			break
		}
	}
}

func TestQuietConnectionIsNotOnline(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923003333333", "Alice")
	bob := login(t, ts.URL, "+923004444444", "Bob")
	a := dial(t, ts.URL, alice.Token)
	a.send(Frame{Type: "presence_sub", Users: []string{bob.User.ID}})
	if f := a.until("presence"); *f.Online {
		t.Fatal("bob online before connecting")
	}
	// Bob's phone wakes up in the background: Alice is not told.
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	u := "ws" + strings.TrimPrefix(ts.URL, "http") + "/v1/ws?quiet=1&token=" + bob.Token
	q, _, err := websocket.Dial(ctx, u, nil)
	if err != nil {
		t.Fatal(err)
	}
	qc := &wsClient{t: t, conn: q}
	if f := qc.until("synced"); f.Type != "synced" {
		t.Fatal("no synced frame")
	}
	a.send(Frame{Type: "presence_sub", Users: []string{bob.User.ID}})
	if f := a.until("presence"); *f.Online {
		t.Fatal("a quiet connection showed bob online")
	}
	// Bob opens the app: now he is online.
	b := dial(t, ts.URL, bob.Token)
	_ = b
	if f := a.until("presence"); !*f.Online {
		t.Fatal("bob not online after opening the app")
	}
	q.CloseNow()
}

func TestStampsNeverRepeat(t *testing.T) {
	last := stampMs()
	for i := 0; i < 5000; i++ {
		if s := stampMs(); s <= last {
			t.Fatalf("%d after %d", s, last)
		} else {
			last = s
		}
	}
}

// The app stays connected in the background for its messages, but the
// others see "last seen", not "online".
func TestAwayShowsLastSeen(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111121", "Alice")
	bob := login(t, ts.URL, "+923002222232", "Bob")
	a := dial(t, ts.URL, alice.Token)
	b := dial(t, ts.URL, bob.Token)
	presence := func(want bool) Frame {
		t.Helper()
		for i := 0; i < 5; i++ {
			if f := a.next(); f.Type == "presence" && f.User == bob.User.ID && f.Online != nil && *f.Online == want {
				return f
			}
		}
		t.Fatalf("no presence %v", want)
		return Frame{}
	}
	a.send(Frame{Type: "presence_sub", Users: []string{bob.User.ID}})
	presence(true)
	off, on := false, true
	b.send(Frame{Type: "active", Online: &off})
	if f := presence(false); time.Now().UnixMilli()-f.LastSeen > 10000 {
		t.Fatalf("last seen %d", f.LastSeen)
	}
	b.send(Frame{Type: "active", Online: &on})
	presence(true)
}
