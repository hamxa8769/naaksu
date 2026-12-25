package main

import (
	"net/http"
	"sync"
	"time"
)

// Ringing a phone whose app is closed.
//
// Call set-up messages are end-to-end encrypted, so the server cannot tell
// them from chat messages. The caller's app therefore adds a small hint to
// the frame: "this is a voice/video call, ring the phone" or "stop ringing".
// The push that goes through Google or Apple says only that there is a call;
// the phone then asks this server who it is (GET /v1/calls/ringing).
//
// State is in memory only: nothing about calls is written to the database.

// Values of Frame.Push.
const (
	hintNone  = "none"  // not worth a notification (receipts, call candidates...)
	hintVoice = "voice" // an incoming call: ring
	hintVideo = "video"
	hintEnd   = "end"  // the caller gave up: stop ringing, show a missed call
	hintDone  = "done" // the person called has answered or declined
)

const (
	ringFor    = 60 * time.Second
	keepMissed = 24 * time.Hour // so a phone that was off can still show it
)

type ringing struct {
	Call  string    `json:"call"`
	From  string    `json:"from"`
	Video bool      `json:"video"`
	Ended bool      `json:"ended"`
	at    time.Time // when it started
	told  bool      // the caller knows the phone is ringing
}

// callBook remembers the latest call to each person until it is answered.
type callBook struct {
	mu   sync.Mutex
	to   map[string]*ringing
	rate *limiter // rings from one person to another
}

func newCallBook() *callBook {
	return &callBook{to: map[string]*ringing{}, rate: newLimiter(window{6, time.Minute}, window{40, time.Hour})}
}

// start records a call and reports whether the phone should ring.
func (b *callBook) start(from, to, call string, video bool) bool {
	if !b.rate.allow(from + ">" + to) {
		return false
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	now := time.Now()
	for k, r := range b.to {
		if now.Sub(r.at) > keepMissed {
			delete(b.to, k)
		}
	}
	if r := b.to[to]; r != nil && r.From != from && !r.Ended && now.Sub(r.at) < ringFor {
		return false // already ringing for someone else: the app says "busy"
	}
	b.to[to] = &ringing{Call: call, From: from, Video: video, at: now}
	return true
}

// end marks a call as missed; false if it was answered, declined or unknown.
func (b *callBook) end(from, to, call string) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	r := b.to[to]
	if r == nil || r.Call != call || r.From != from || r.Ended {
		return false
	}
	r.Ended = true
	return true
}

// done forgets a call the person called has dealt with, and returns it.
func (b *callBook) done(to, call string) *ringing {
	b.mu.Lock()
	defer b.mu.Unlock()
	r := b.to[to]
	if r == nil || r.Call != call {
		return nil
	}
	delete(b.to, to)
	return r
}

func (b *callBook) current(to string) *ringing {
	b.mu.Lock()
	defer b.mu.Unlock()
	r := b.to[to]
	if r == nil || time.Since(r.at) > keepMissed {
		return nil
	}
	out := *r
	out.Ended = out.Ended || time.Since(r.at) > ringFor // the caller's phone died
	return &out
}

// notifyFor wakes the recipient's phone as the sender's hint asks.
// delivered says whether a live connection took the message.
func (h *Hub) notifyFor(from string, f *Frame, delivered bool) {
	switch f.Push {
	case hintVoice, hintVideo:
		// Ring even when connected: Android freezes apps in the background,
		// and their connection looks alive for a while.
		if f.Call != "" && h.calls.start(from, f.To, f.Call, f.Push == hintVideo) {
			h.notify.ring(f.To, pushCall)
		}
	case hintEnd:
		if h.calls.end(from, f.To, f.Call) {
			h.notify.ring(f.To, pushCallEnd)
		}
	case hintDone:
		h.calls.done(from, f.Call)
	case hintNone:
	default:
		if !delivered {
			h.notify.wake(f.To)
		}
	}
}

// getRinging tells a phone woken by a call push who is calling.
func (s *Server) getRinging(w http.ResponseWriter, r *http.Request, u *User) {
	c := s.hub.calls.current(u.ID)
	if c == nil || s.store.IsBlocked(u.ID, c.From) {
		writeErr(w, http.StatusNotFound, "no call")
		return
	}
	// The app is closed, so the caller hears from us that the phone rings.
	if !c.Ended && s.hub.calls.rings(u.ID, c.Call) {
		s.hub.sendTo(c.From, Frame{Type: "call", ID: c.Call, From: u.ID, Status: "ringing"})
	}
	name := ""
	if from, err := s.store.UserByID(c.From); err == nil {
		name = from.Name
	}
	writeJSON(w, http.StatusOK, struct {
		*ringing
		Name string `json:"name"` // the caller's public profile name
	}{c, name})
}

// rings notes that the phone called has the call; true the first time.
func (b *callBook) rings(to, call string) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	r := b.to[to]
	if r == nil || r.Call != call || r.told {
		return false
	}
	r.told = true
	return true
}

// declineCall lets a phone refuse a call without opening the app (and so
// without the encrypted session it would need to answer the caller itself).
func (s *Server) declineCall(w http.ResponseWriter, r *http.Request, u *User) {
	id := r.PathValue("id")
	if c := s.hub.calls.done(u.ID, id); c != nil && !c.Ended {
		s.hub.sendTo(c.From, Frame{Type: "call", ID: id, From: u.ID, Status: "declined"})
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
