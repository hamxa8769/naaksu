package main

import (
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestPrivacyHidesPhotoAboutAndLastSeen(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923005550001", "Alice")
	bob := login(t, ts.URL, "+923005550002", "Bob")
	carol := login(t, ts.URL, "+923005550003", "Carol")
	if code := doJSON(t, "PUT", ts.URL+"/v1/me", alice.Token, map[string]string{"name": "Alice", "about": "busy", "photo": ""}, nil); code != 200 {
		t.Fatalf("profile: %d", code)
	}
	// Alice shows her about only to contacts, and Bob is one.
	if code := doJSON(t, "PUT", ts.URL+"/v1/privacy", alice.Token, Privacy{LastSeen: "none", Photo: "all", About: "contacts"}, nil); code != 200 {
		t.Fatalf("privacy: %d", code)
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/privacy", alice.Token, Privacy{LastSeen: "sometimes", Photo: "all", About: "all"}, nil); code != 400 {
		t.Fatalf("a bad value was accepted: %d", code)
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/contacts", alice.Token, map[string][]string{"ids": {bob.User.ID}}, nil); code != 200 {
		t.Fatalf("contacts: %d", code)
	}
	var seenByBob, seenByCarol User
	doJSON(t, "GET", ts.URL+"/v1/users/"+alice.User.ID, bob.Token, nil, &seenByBob)
	doJSON(t, "GET", ts.URL+"/v1/users/"+alice.User.ID, carol.Token, nil, &seenByCarol)
	if seenByBob.About != "busy" || seenByCarol.About != "" {
		t.Fatalf("about: bob %q carol %q", seenByBob.About, seenByCarol.About)
	}
	// Online status: nobody sees Alice's.
	b := dial(t, ts.URL, bob.Token)
	b.send(Frame{Type: "presence_sub", Users: []string{alice.User.ID}})
	dial(t, ts.URL, alice.Token)
	if f := b.until("presence"); f.User == alice.User.ID && *f.Online {
		t.Fatal("Bob saw Alice online although she hides it")
	}
	var mine struct {
		LastSeen string `json:"lastSeen"`
		PIN      bool   `json:"pin"`
	}
	doJSON(t, "GET", ts.URL+"/v1/privacy", alice.Token, nil, &mine)
	if mine.LastSeen != "none" || mine.PIN {
		t.Fatalf("own settings: %+v", mine)
	}
}

func TestTwoStepPIN(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923005550011", "Alice")
	if code := doJSON(t, "PUT", ts.URL+"/v1/pin", alice.Token, map[string]string{"pin": "12a456"}, nil); code != 400 {
		t.Fatalf("bad PIN accepted: %d", code)
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/pin", alice.Token, map[string]string{"pin": "246810"}, nil); code != 200 {
		t.Fatalf("set PIN: %d", code)
	}
	// A new phone: the code is right, but the PIN is still needed, and the
	// old phone stays signed in meanwhile.
	var otp struct {
		DevCode string `json:"devCode"`
	}
	postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "+923005550011"}, &otp)
	var step struct {
		NeedPin bool   `json:"needPin"`
		Ticket  string `json:"ticket"`
		Token   string `json:"token"`
	}
	postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+923005550011", "code": otp.DevCode}, &step)
	if !step.NeedPin || step.Ticket == "" || step.Token != "" {
		t.Fatalf("no PIN step: %+v", step)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", alice.Token, nil, nil); code != 200 {
		t.Fatalf("old phone signed out before the PIN: %d", code)
	}
	var wrong struct {
		TriesLeft int `json:"triesLeft"`
	}
	if code := postJSON(t, ts.URL+"/v1/auth/pin", map[string]string{"ticket": step.Ticket, "pin": "111111"}, &wrong); code != 401 || wrong.TriesLeft != 4 {
		t.Fatalf("wrong PIN: %d %+v", code, wrong)
	}
	var s session
	if code := postJSON(t, ts.URL+"/v1/auth/pin", map[string]string{"ticket": step.Ticket, "pin": "246810"}, &s); code != 200 || s.Token == "" {
		t.Fatalf("right PIN: %d", code)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", alice.Token, nil, nil); code != 401 {
		t.Fatalf("old phone still signed in: %d", code)
	}
	// Forgot PIN: a 7-day wait starts.
	postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "+923005550011"}, &otp)
	postJSON(t, ts.URL+"/v1/auth/verify", map[string]string{"phone": "+923005550011", "code": otp.DevCode}, &step)
	var wait struct {
		ResetAt int64 `json:"resetAt"`
	}
	if code := postJSON(t, ts.URL+"/v1/auth/pin/reset", map[string]string{"ticket": step.Ticket}, &wait); code != 202 || wait.ResetAt < time.Now().Add(6*24*time.Hour).UnixMilli() {
		t.Fatalf("reset: %d %+v", code, wait)
	}
}

func TestPINLocksAfterTooManyTries(t *testing.T) {
	if lockFor(4) != 0 || lockFor(5) != time.Hour || lockFor(6) != 2*time.Hour || lockFor(30) != 24*time.Hour {
		t.Fatal("lock times")
	}
	h := hashPIN("135790")
	if !checkPIN(h, "135790") || checkPIN(h, "135791") || checkPIN("junk", "135790") {
		t.Fatal("PIN hash check")
	}
}

func TestChangeNumberOrEmail(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923005550021", "Alice")
	login(t, ts.URL, "+923005550022", "Bob")
	code := func(email string) string {
		var otp struct {
			DevCode string `json:"devCode"`
		}
		postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"email": email}, &otp)
		return otp.DevCode
	}
	if c := doJSON(t, "PUT", ts.URL+"/v1/me/handle", alice.Token, map[string]string{"email": "alice@new.test", "code": "000000"}, nil); c != 401 {
		t.Fatalf("wrong code accepted: %d", c)
	}
	var me User
	if c := doJSON(t, "PUT", ts.URL+"/v1/me/handle", alice.Token, map[string]string{"email": "alice@new.test", "code": code("alice@new.test")}, &me); c != 200 {
		t.Fatalf("change: %d", c)
	}
	if me.Email != "alice@new.test" || me.Phone != "" {
		t.Fatalf("now: %+v", me)
	}
	// The old number is free again; a number in use is refused.
	var phone struct {
		DevCode string `json:"devCode"`
	}
	postJSON(t, ts.URL+"/v1/auth/request-otp", map[string]string{"phone": "+923005550022"}, &phone)
	if c := doJSON(t, "PUT", ts.URL+"/v1/me/handle", alice.Token, map[string]string{"phone": "+923005550022", "code": phone.DevCode}, nil); c != 409 {
		t.Fatalf("taken number: %d", c)
	}
}

// Last seen hidden from one person (or shown to one person) beats the
// general setting, and works both ways.
func TestLastSeenRuleForOnePerson(t *testing.T) {
	ts, store := newTestServerStore(t)
	alice := login(t, ts.URL, "+923005550011", "Alice")
	bob := login(t, ts.URL, "+923005550012", "Bob")
	carol := login(t, ts.URL, "+923005550013", "Carol")

	if !lastSeenVisible(store, alice.User.ID, bob.User.ID) {
		t.Fatal("everyone sees last seen by default")
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/privacy/lastseen", alice.Token, map[string]string{"peer": bob.User.ID, "mode": "hide"}, nil); code != 200 {
		t.Fatalf("rule: %d", code)
	}
	if lastSeenVisible(store, alice.User.ID, bob.User.ID) || lastSeenVisible(store, bob.User.ID, alice.User.ID) {
		t.Fatal("hidden from Bob: neither should see the other")
	}
	if !lastSeenVisible(store, alice.User.ID, carol.User.ID) {
		t.Fatal("Carol was not hidden from")
	}
	// Alice hides from everyone, but shows Carol.
	doJSON(t, "PUT", ts.URL+"/v1/privacy", alice.Token, Privacy{LastSeen: "none", Photo: "all", About: "all"}, nil)
	doJSON(t, "PUT", ts.URL+"/v1/privacy/lastseen", alice.Token, map[string]string{"peer": carol.User.ID, "mode": "show"}, nil)
	if !lastSeenVisible(store, alice.User.ID, carol.User.ID) || !lastSeenVisible(store, carol.User.ID, alice.User.ID) {
		t.Fatal("shown to Carol: both should see each other")
	}
	// Back to the general setting.
	doJSON(t, "PUT", ts.URL+"/v1/privacy/lastseen", alice.Token, map[string]string{"peer": carol.User.ID, "mode": ""}, nil)
	if lastSeenVisible(store, alice.User.ID, carol.User.ID) {
		t.Fatal("rule removed: the general 'nobody' applies again")
	}
	if code := doJSON(t, "PUT", ts.URL+"/v1/privacy/lastseen", alice.Token, map[string]string{"peer": bob.User.ID, "mode": "maybe"}, nil); code != 400 {
		t.Fatalf("bad mode accepted: %d", code)
	}
}

// A silent delivered receipt: the message leaves the server, but the sender
// keeps one tick.
func TestSilentDeliveredReceipt(t *testing.T) {
	ts := newTestServer(t)
	alice := login(t, ts.URL, "+923005550021", "Alice")
	bob := login(t, ts.URL, "+923005550022", "Bob")
	a := dial(t, ts.URL, alice.Token)
	b := dial(t, ts.URL, bob.Token)
	a.send(Frame{Type: "send", ID: "s1", To: bob.User.ID, Body: "hi", Kind: "whisper", Ts: 1})
	a.until("ack")
	b.until("message")
	b.send(Frame{Type: "receipt", Status: "delivered", IDs: []string{"s1"}, Silent: true})
	b.send(Frame{Type: "ping"})
	b.until("pong") // the server has handled the receipt
	a.send(Frame{Type: "ping"})
	for f := a.next(); f.Type != "pong"; f = a.next() {
		if f.Type == "receipts" {
			t.Fatalf("the sender was told: %+v", f)
		}
	}
	// And Bob does not get it again.
	b.conn.Close(websocket.StatusNormalClosure, "")
	b2 := dial(t, ts.URL, bob.Token)
	b2.send(Frame{Type: "ping"})
	if f := b2.next(); f.Type != "pong" {
		t.Fatalf("message should be gone from the server, got %+v", f)
	}
}
