package main

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestBlockStopsMessagesAndPresence(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")

	if code := doJSON(t, "PUT", ts.URL+"/v1/blocks/"+alice.User.ID, alice.Token, nil, nil); code != 400 {
		t.Fatalf("self block: %d", code)
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/blocks/"+bob.User.ID, alice.Token, nil, nil); code != 200 {
		t.Fatalf("block: %d", code)
	}
	var list struct{ Blocked []string }
	doJSON(t, "GET", ts.URL+"/v1/blocks", alice.Token, nil, &list)
	if len(list.Blocked) != 1 || list.Blocked[0] != bob.User.ID {
		t.Fatalf("list: %+v", list)
	}

	b := dial(t, ts.URL, bob.Token)
	// Bob gets an ack (one tick) but the message is dropped.
	b.send(Frame{Type: "send", ID: "x1", To: alice.User.ID, Body: "hi", Kind: "whisper", Ts: 1})
	if ack := b.until("ack"); ack.ID != "x1" {
		t.Fatalf("ack: %+v", ack)
	}
	// Bob cannot see Alice's presence.
	b.send(Frame{Type: "presence_sub", Users: []string{alice.User.ID}})
	a := dial(t, ts.URL, alice.Token)
	a.send(Frame{Type: "ping"})
	for {
		f := a.next()
		if f.Type == "messages" || f.Type == "message" {
			t.Fatalf("blocked message delivered: %+v", f)
		}
		if f.Type == "pong" {
			break
		}
	}
	for {
		f := b.next()
		if f.Type == "presence" && f.User == alice.User.ID && f.Online != nil && *f.Online {
			t.Fatal("blocked user sees online status")
		}
		if f.Type == "presence" && f.User == alice.User.ID {
			break
		}
	}

	// Unblock: messages flow again.
	if code := doJSON(t, "DELETE", ts.URL+"/v1/blocks/"+bob.User.ID, alice.Token, nil, nil); code != 200 {
		t.Fatalf("unblock: %d", code)
	}
	b.send(Frame{Type: "send", ID: "x2", To: alice.User.ID, Body: "hi again", Kind: "whisper", Ts: 2})
	if m := a.until("message"); len(m.Messages) != 1 || m.Messages[0].ID != "x2" {
		t.Fatalf("after unblock: %+v", m)
	}
}

func TestDeleteAccount(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	if code := doJSON(t, "PUT", ts.URL+"/v1/keys", alice.Token, upload(1, 1, 2), nil); code != 200 {
		t.Fatalf("keys: %d", code)
	}
	// Bob queues a message for Alice and blocks her (rows that must go too).
	b := dial(t, ts.URL, bob.Token)
	b.send(Frame{Type: "send", ID: "q1", To: alice.User.ID, Body: "x", Kind: "whisper", Ts: 1})
	b.until("ack")
	doJSON(t, "PUT", ts.URL+"/v1/blocks/"+alice.User.ID, bob.Token, nil, nil)

	if code := doJSON(t, "DELETE", ts.URL+"/v1/me", alice.Token, map[string]string{}, nil); code != 400 {
		t.Fatalf("delete without confirm: %d", code)
	}
	a := dial(t, ts.URL, alice.Token)
	if code := doJSON(t, "DELETE", ts.URL+"/v1/me", alice.Token, map[string]string{"confirm": "DELETE"}, nil); code != 200 {
		t.Fatalf("delete: %d", code)
	}
	// Her live connection is closed and her token is dead.
	deadline := time.Now().Add(3 * time.Second)
	for {
		if _, _, err := a.conn.Read(t.Context()); err != nil {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("connection still open")
		}
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", alice.Token, nil, nil); code != 401 {
		t.Fatalf("token still works: %d", code)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/keys/"+alice.User.ID, bob.Token, nil, nil); code != 404 {
		t.Fatalf("keys still served: %d", code)
	}
	req, _ := http.NewRequest("GET", ts.URL+"/v1/users/lookup?phone=%2B923001111111", nil)
	req.Header.Set("Authorization", "Bearer "+bob.Token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != 404 {
		t.Fatalf("lookup after delete: %v %v", err, resp.StatusCode)
	}
	resp.Body.Close()
	var blocks struct{ Blocked []string }
	doJSON(t, "GET", ts.URL+"/v1/blocks", bob.Token, nil, &blocks)
	if len(blocks.Blocked) != 0 {
		t.Fatalf("block row left: %+v", blocks)
	}
	// The same number can sign up again as a new account.
	again := login(t, ts.URL, "+923001111111", "Alice 2")
	if again.User.ID == alice.User.ID {
		t.Fatal("old account came back")
	}
}

func TestLimiter(t *testing.T) {
	l := newLimiter(window{3, time.Hour})
	for i := 0; i < 3; i++ {
		if !l.allow("k") {
			t.Fatalf("event %d refused", i)
		}
	}
	if l.allow("k") {
		t.Fatal("4th event allowed")
	}
	if !l.allow("other") {
		t.Fatal("keys are not separate")
	}
	short := newLimiter(window{1, 50 * time.Millisecond})
	short.allow("k")
	time.Sleep(80 * time.Millisecond)
	if !short.allow("k") {
		t.Fatal("window did not expire")
	}
}

func TestLookupLimit(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	got429 := false
	for i := 0; i < 40; i++ {
		req, _ := http.NewRequest("GET", ts.URL+"/v1/users/lookup?phone=%2B9230099999"+string(rune('0'+i%10))+string(rune('0'+i/10)), nil)
		req.Header.Set("Authorization", "Bearer "+alice.Token)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		if resp.StatusCode == 429 {
			got429 = i >= 30
			break
		}
	}
	if !got429 {
		t.Fatal("lookup was not limited after 30 checks")
	}
}

func TestLegalPages(t *testing.T) {
	ts := newTestServer(t)
	for path, want := range map[string]string{"/privacy": "Privacy Policy", "/terms": "Terms of Service", "/delete-account": "Delete your Naaksu account", "/support": "Naaksu Support"} {
		resp, err := http.Get(ts.URL + path)
		if err != nil {
			t.Fatal(err)
		}
		b := make([]byte, 4096)
		n, _ := resp.Body.Read(b)
		resp.Body.Close()
		if resp.StatusCode != 200 || !strings.Contains(string(b[:n]), want) || !strings.HasPrefix(resp.Header.Get("Content-Type"), "text/html") {
			t.Fatalf("%s: %d %q", path, resp.StatusCode, resp.Header.Get("Content-Type"))
		}
	}
}

func TestReportUser(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	spammer := login(t, ts.URL, "+923009999999", "Spammer")

	if code := doJSON(t, "POST", ts.URL+"/v1/reports", alice.Token, map[string]any{"userId": spammer.User.ID, "reason": "nope"}, nil); code != 400 {
		t.Fatalf("bad reason accepted: %d", code)
	}
	if code := doJSON(t, "POST", ts.URL+"/v1/reports", alice.Token, map[string]any{"userId": alice.User.ID, "reason": "spam"}, nil); code != 400 {
		t.Fatalf("self report accepted: %d", code)
	}
	msgs := []map[string]any{}
	for i := 0; i < 8; i++ {
		msgs = append(msgs, map[string]any{"fromReported": true, "text": "buy now " + string(rune('a'+i)), "ts": int64(i)})
	}
	body := map[string]any{"userId": spammer.User.ID, "reason": "spam", "note": " lottery scam ", "messages": msgs, "block": true}
	if code := doJSON(t, "POST", ts.URL+"/v1/reports", alice.Token, body, nil); code != 200 {
		t.Fatalf("report: %d", code)
	}
	// Report saved with only the last 5 messages, and the spammer is blocked.
	var blocks struct{ Blocked []string }
	doJSON(t, "GET", ts.URL+"/v1/blocks", alice.Token, nil, &blocks)
	if len(blocks.Blocked) != 1 || blocks.Blocked[0] != spammer.User.ID {
		t.Fatalf("not blocked: %+v", blocks)
	}
}

func TestReportStore(t *testing.T) {
	db := testDB(t)
	r := &Report{Reporter: "r1", Reported: "x1", Reason: "scam", Note: "n",
		Messages: []ReportMessage{{FromReported: true, Text: "send money", Ts: 5}}}
	if err := db.SaveReport(r); err != nil {
		t.Fatal(err)
	}
	got, err := db.ReportsAbout("x1")
	if err != nil || len(got) != 1 || got[0].Reason != "scam" || len(got[0].Messages) != 1 || got[0].Messages[0].Text != "send money" {
		t.Fatalf("%+v %v", got, err)
	}
}

func TestReviewLogin(t *testing.T) {
	if parseReviewLogin("") != nil || parseReviewLogin("+920000000001:12345") != nil || parseReviewLogin("bad:123456") != nil {
		t.Fatal("invalid REVIEW_LOGIN accepted")
	}
	if r := parseReviewLogin("Review@Naaksu.app:246810"); r == nil || r.handle != "review@naaksu.app" {
		t.Fatalf("email review login: %+v", r)
	}
	store := testDB(t)
	blobs, _ := NewBlobStore(t.TempDir(), nil)
	s := &Server{store: store, hub: NewHub(store), blobs: blobs, dev: false, review: parseReviewLogin("+920000000001:246810")}
	ts := httptest.NewServer(s.routes())
	defer ts.Close()

	var otp map[string]any
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "+920000000001"}, &otp); code != 200 || otp["devCode"] != nil {
		t.Fatalf("request: %d %v", code, otp)
	}
	if code := postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+920000000001", "code": "000000"}, nil); code != 401 {
		t.Fatalf("wrong code accepted: %d", code)
	}
	var sess session
	if code := postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+920000000001", "code": "246810", "name": "Reviewer"}, &sess); code != 200 || sess.Token == "" {
		t.Fatalf("review verify: %d", code)
	}
	// Other numbers still need a real code (none was sent, dev is off).
	if code := postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+923001111111", "code": "246810"}, nil); code != 401 {
		t.Fatalf("fixed code worked for another number: %d", code)
	}
}

func TestSecondLoginLogsOutTheFirst(t *testing.T) {
	store := testDB(t)
	blobs, _ := NewBlobStore(t.TempDir(), nil)
	// The fixed-code account can sign in twice without the 30 s resend wait.
	s := &Server{store: store, hub: NewHub(store), blobs: blobs, review: parseReviewLogin("+920000000001:246810")}
	ts := httptest.NewServer(s.routes())
	defer ts.Close()
	signIn := func() (sess session) {
		if code := postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+920000000001", "code": "246810", "name": "R"}, &sess); code != 200 {
			t.Fatalf("verify: %d", code)
		}
		return
	}
	first := signIn()
	c := dial(t, ts.URL, first.Token)
	doJSON(t, "PUT", ts.URL+"/v1/push", first.Token, map[string]string{"token": "old-phone-token-xxxxxxxxxx"}, nil)
	second := signIn()
	if second.User.ID != first.User.ID {
		t.Fatal("different account")
	}
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	if _, _, err := c.conn.Read(ctx); err == nil || ctx.Err() != nil {
		t.Fatalf("old phone still connected: %v", err)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", first.Token, nil, nil); code != 401 {
		t.Fatalf("old token: %d", code)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", second.Token, nil, nil); code != 200 {
		t.Fatalf("new token: %d", code)
	}
	if toks, _ := store.PushTokens(first.User.ID); len(toks) != 0 {
		t.Fatalf("old phone still gets push: %v", toks)
	}
}

// Without an SMS provider a phone sign-in must fail at once, not leave the
// user waiting for a code that never comes.
func TestPhoneSignInNeedsSMS(t *testing.T) {
	store := testDB(t)
	blobs, _ := NewBlobStore(t.TempDir(), nil)
	s := &Server{store: store, hub: NewHub(store), blobs: blobs, mail: &Mailer{Host: "127.0.0.1", Port: "1", From: "a@b.co"}}
	ts := httptest.NewServer(s.routes())
	defer ts.Close()
	var m map[string]bool
	if code := doJSON(t, "GET", ts.URL+"/v1/auth/methods", "", nil, &m); code != 200 || m["phone"] || !m["email"] {
		t.Fatalf("methods: %d %v", code, m)
	}
	if code := postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "+923001111111"}, nil); code != 503 {
		t.Fatalf("phone code promised without SMS: %d", code)
	}
}
