package main

import (
	"encoding/json"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func (f *fakePusher) countKind(k pushKind) (n int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	for _, x := range f.kinds {
		if x == k {
			n++
		}
	}
	return
}

func callServer(t *testing.T) (*httptest.Server, *fakePusher, *Hub) {
	t.Helper()
	store := testDB(t)
	fp := &fakePusher{}
	hub := NewHub(store)
	hub.notify = newNotifier(store, fp)
	blobs, _ := NewBlobStore(t.TempDir(), nil)
	ts := httptest.NewServer((&Server{store: store, hub: hub, blobs: blobs, dev: true}).routes())
	t.Cleanup(ts.Close)
	return ts, fp, hub
}

func TestCallRingsClosedPhone(t *testing.T) {
	ts, fp, _ := callServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	eve := login(t, ts.URL, "+923003333333", "Eve")
	doJSON(t, "PUT", ts.URL+"/v1/push", bob.Token, map[string]string{"token": "bob-phone-token-xxxxxxxxxxxx"}, nil)
	a := dial(t, ts.URL, alice.Token)
	n := 0
	send := func(push, call string) {
		t.Helper()
		n++
		a.send(Frame{Type: "send", ID: "f" + string(rune('a'+n)), To: bob.User.ID, Body: "x", Kind: "whisper", Push: push, Call: call})
		a.until("ack")
	}
	var r struct {
		ringing
		Name string `json:"name"`
	}
	get := func(tok string) int {
		t.Helper()
		r.ringing, r.Name = ringing{}, ""
		return doJSON(t, "GET", ts.URL+"/v1/calls/ringing", tok, nil, &r)
	}

	if get(bob.Token) != 404 {
		t.Fatal("ringing without a call")
	}

	// Offer rings once; the candidates after it are silent.
	send(hintVideo, "call-1")
	send(hintNone, "")
	send(hintNone, "")
	waitFor(t, func() bool { return fp.countKind(pushCall) == 1 })
	if get(bob.Token) != 200 || r.Call != "call-1" || r.From != alice.User.ID || !r.Video || r.Ended || r.Name != "Alice" {
		t.Fatalf("ringing: %+v", r)
	}
	// The woken phone asked who is calling: the caller now sees "Ringing", once.
	if f := a.until("call"); f.ID != "call-1" || f.Status != "ringing" || f.From != bob.User.ID {
		t.Fatalf("caller got %+v", f)
	}
	if get(eve.Token) != 404 {
		t.Fatal("someone else can see the call")
	}
	// Someone else cannot end it, and a wrong id does nothing.
	doJSON(t, "POST", ts.URL+"/v1/calls/call-1/decline", eve.Token, nil, nil)
	doJSON(t, "POST", ts.URL+"/v1/calls/other/decline", bob.Token, nil, nil)
	if get(bob.Token) != 200 {
		t.Fatal("call removed by the wrong person or id")
	}

	// Declined from the notification: the caller hears about it.
	if code := doJSON(t, "POST", ts.URL+"/v1/calls/call-1/decline", bob.Token, nil, nil); code != 200 {
		t.Fatalf("decline: %d", code)
	}
	if f := a.until("call"); f.ID != "call-1" || f.Status != "declined" || f.From != bob.User.ID {
		t.Fatalf("caller got %+v", f)
	}
	if get(bob.Token) != 404 {
		t.Fatal("still ringing after decline")
	}

	// Caller gives up: stop ringing, and it shows as missed.
	send(hintVoice, "call-2")
	send(hintEnd, "call-2")
	waitFor(t, func() bool { return fp.countKind(pushCallEnd) == 1 })
	if get(bob.Token) != 200 || !r.Ended || r.Video {
		t.Fatalf("missed call: %+v", r)
	}

	// Answered: hanging up later sends no "missed" push.
	send(hintVoice, "call-3")
	b := dial(t, ts.URL, bob.Token)
	b.send(Frame{Type: "send", ID: "ans", To: alice.User.ID, Body: "x", Kind: "whisper", Push: hintDone, Call: "call-3"})
	b.until("ack")
	send(hintEnd, "call-3")
	time.Sleep(100 * time.Millisecond)
	if fp.countKind(pushCallEnd) != 1 {
		t.Fatal("missed-call push for an answered call")
	}

	// Connected phones ring too (the app may be frozen in the background).
	send(hintVoice, "call-4")
	waitFor(t, func() bool { return fp.countKind(pushCall) == 4 })
	if fp.countKind(pushMessage) != 0 {
		t.Fatal("call messages also notified as chat messages")
	}
}

func TestCallLimitsAndBlocking(t *testing.T) {
	b := newCallBook()
	for i := 0; i < 6; i++ {
		if !b.start("a", "b", "c", false) {
			t.Fatal("refused too early")
		}
	}
	if b.start("a", "b", "c", false) {
		t.Fatal("no limit on ringing someone")
	}
	if b.start("x", "b", "c2", false) || b.current("b").From != "a" {
		t.Fatal("a second caller replaced the one ringing")
	}
	b.to["b"].at = time.Now().Add(-2 * ringFor)
	if c := b.current("b"); c == nil || !c.Ended {
		t.Fatal("an old call still rings")
	}
	if !b.start("x", "b", "c2", false) {
		t.Fatal("an old call blocks new ones")
	}

	ts, fp, _ := callServer(t)
	alice := login(t, ts.URL, "+923001111111", "Alice")
	bob := login(t, ts.URL, "+923002222222", "Bob")
	doJSON(t, "PUT", ts.URL+"/v1/push", bob.Token, map[string]string{"token": "bob-phone-token-xxxxxxxxxxxx"}, nil)
	doJSON(t, "PUT", ts.URL+"/v1/blocks/"+alice.User.ID, bob.Token, nil, nil)
	a := dial(t, ts.URL, alice.Token)
	a.send(Frame{Type: "send", ID: "1", To: bob.User.ID, Body: "x", Kind: "whisper", Push: hintVoice, Call: "c"})
	a.until("ack")
	time.Sleep(100 * time.Millisecond)
	if fp.count() != 0 || doJSON(t, "GET", ts.URL+"/v1/calls/ringing", bob.Token, nil, nil) != 404 {
		t.Fatal("a blocked person can ring")
	}
}

func TestCallPushSaysNothingAboutTheCaller(t *testing.T) {
	raw, _ := json.Marshal(fcmMessage("tok", pushCall))
	s := string(raw)
	if !strings.Contains(s, `"type":"call"`) || !strings.Contains(s, `"priority":"high"`) || !strings.Contains(s, `Call aa rahi hai"`) {
		t.Fatal(s)
	}
	// Data only on Android: a notification block would stop the app ringing.
	if _, ok := fcmMessage("tok", pushCall)["notification"]; ok {
		t.Fatal("call push has a notification block")
	}
}
