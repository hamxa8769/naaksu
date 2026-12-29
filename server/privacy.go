package main

import (
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

// ---- who may see what ----

// canSee: may viewer see owner's item with this audience setting?
func canSee(store DB, owner, viewer, audience string) bool {
	if owner == viewer {
		return true
	}
	switch audience {
	case "all":
		return true
	case "contacts":
		return store.HasContact(owner, viewer)
	}
	return false
}

// lastSeenVisible: may viewer see owner's online status and last seen?
// Like WhatsApp, someone who hides their own last seen cannot see others'.
// Someone owner blocked sees nothing.
func lastSeenVisible(store DB, owner, viewer string) bool {
	if owner == viewer {
		return true
	}
	if store.IsBlocked(owner, viewer) {
		return false
	}
	// A rule for this one person (set in that chat) beats the general setting.
	switch store.LastSeenRule(owner, viewer) {
	case "hide":
		return false
	case "show":
	default:
		p, err := store.Privacy(owner)
		if err != nil || !canSee(store, owner, viewer, p.LastSeen) {
			return false
		}
	}
	// And the same the other way: hiding from someone hides them from you.
	switch store.LastSeenRule(viewer, owner) {
	case "hide":
		return false
	case "show":
		return true
	}
	mine, err := store.Privacy(viewer)
	return err == nil && mine.LastSeen != "none"
}

// putLastSeenRule: show or hide my last seen and online from one person,
// whatever the general setting says ("" goes back to the general setting).
func (s *Server) putLastSeenRule(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Peer string `json:"peer"`
		Mode string `json:"mode"`
	}
	if err := decode(r, &req); err != nil || req.Peer == "" || len(req.Peer) > 64 || req.Peer == u.ID ||
		(req.Mode != "" && req.Mode != "show" && req.Mode != "hide") {
		writeErr(w, http.StatusBadRequest, "bad rule")
		return
	}
	if err := s.store.SetLastSeenRule(u.ID, req.Peer, req.Mode); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	// Both sides see the change at once (the rule works both ways).
	s.hub.presenceFor(u.ID, req.Peer)
	s.hub.presenceFor(req.Peer, u.ID)
	writeJSON(w, http.StatusOK, map[string]string{"peer": req.Peer, "mode": req.Mode})
}

// viewOf is u as viewer may see it: photo, about, last seen, and the number
// or email can be hidden.
func viewOf(store DB, viewer string, u *User) *User {
	if u == nil || u.ID == viewer {
		return u
	}
	v := *u
	p, err := store.Privacy(u.ID)
	if err != nil {
		p = Privacy{LastSeen: "none", Photo: "none", About: "none"}
	}
	blocked := store.IsBlocked(u.ID, viewer)
	if blocked || !canSee(store, u.ID, viewer, p.Photo) {
		v.Photo = ""
	}
	if blocked || !canSee(store, u.ID, viewer, p.About) {
		v.About = ""
	}
	if !lastSeenVisible(store, u.ID, viewer) {
		v.LastSeen = 0
	}
	// With a username, the number and email stay private.
	if n, err := store.Username(u.ID); err != nil || n.Name != "" {
		v.Phone, v.Email, v.Username = "", "", n.Name
	}
	return &v
}

func (s *Server) getPrivacy(w http.ResponseWriter, r *http.Request, u *User) {
	p, err := s.store.Privacy(u.ID)
	pin, err2 := s.store.PINState(u.ID)
	if err != nil || err2 != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"lastSeen": p.LastSeen, "photo": p.Photo, "about": p.About, "pin": pin.Hash != ""})
}

func (s *Server) putPrivacy(w http.ResponseWriter, r *http.Request, u *User) {
	var p Privacy
	if err := decode(r, &p); err != nil || !validAudience(p.LastSeen) || !validAudience(p.Photo) || !validAudience(p.About) {
		writeErr(w, http.StatusBadRequest, "bad privacy setting")
		return
	}
	if err := s.store.SetPrivacy(u.ID, p); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, p)
}

// putContacts replaces the list of people this user chats with (ids only).
func (s *Server) putContacts(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		IDs []string `json:"ids"`
	}
	if err := decode(r, &req); err != nil || len(req.IDs) > 5000 {
		writeErr(w, http.StatusBadRequest, "bad contacts")
		return
	}
	ids := make([]string, 0, len(req.IDs))
	for _, id := range req.IDs {
		if id != "" && len(id) <= 64 && id != u.ID {
			ids = append(ids, id)
		}
	}
	if err := s.store.SetContacts(u.ID, ids); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int{"saved": len(ids)})
}

// ---- two-step verification ----

const (
	pinIterations = 210_000
	pinResetWait  = 7 * 24 * time.Hour
	pinFreeTries  = 5
)

func validPIN(p string) bool {
	if len(p) != 6 {
		return false
	}
	for _, c := range p {
		if c < '0' || c > '9' {
			return false
		}
	}
	return true
}

func hashPIN(pin string) string {
	salt := make([]byte, 16)
	rand.Read(salt)
	key, _ := pbkdf2.Key(sha256.New, pin, salt, pinIterations, 32)
	return fmt.Sprintf("pbkdf2$%d$%s$%s", pinIterations, base64.RawStdEncoding.EncodeToString(salt), base64.RawStdEncoding.EncodeToString(key))
}

func checkPIN(stored, pin string) bool {
	parts := strings.Split(stored, "$")
	if len(parts) != 4 || parts[0] != "pbkdf2" {
		return false
	}
	iter, err := strconv.Atoi(parts[1])
	salt, err2 := base64.RawStdEncoding.DecodeString(parts[2])
	want, err3 := base64.RawStdEncoding.DecodeString(parts[3])
	if err != nil || err2 != nil || err3 != nil || iter < 1000 {
		return false
	}
	got, err := pbkdf2.Key(sha256.New, pin, salt, iter, len(want))
	return err == nil && subtle.ConstantTimeCompare(got, want) == 1
}

// lockFor: after the free tries, each wrong PIN locks for longer (1 h, 2 h, 4 h … 24 h).
func lockFor(fails int) time.Duration {
	if fails < pinFreeTries {
		return 0
	}
	d := time.Hour << min(fails-pinFreeTries, 5)
	return min(d, 24*time.Hour)
}

func (s *Server) putPIN(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		PIN string `json:"pin"`
	}
	if err := decode(r, &req); err != nil || !validPIN(req.PIN) {
		writeErr(w, http.StatusBadRequest, "PIN 6 hindson ka hona chahiye")
		return
	}
	if err := s.store.SavePIN(u.ID, PIN{Hash: hashPIN(req.PIN)}); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"pin": true})
}

func (s *Server) deletePIN(w http.ResponseWriter, r *http.Request, u *User) {
	if err := s.store.SavePIN(u.ID, PIN{}); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"pin": false})
}

// pinTickets: the sign-in code was right, the PIN is still to come.
type pinTicket struct {
	userID  string
	isNew   bool
	expires time.Time
}

var (
	ticketsMu sync.Mutex
	tickets   = map[string]pinTicket{}
)

func newPINTicket(userID string) string {
	t := randomHex(24)
	ticketsMu.Lock()
	defer ticketsMu.Unlock()
	now := time.Now()
	for k, v := range tickets {
		if now.After(v.expires) {
			delete(tickets, k)
		}
	}
	tickets[t] = pinTicket{userID: userID, expires: now.Add(15 * time.Minute)}
	return t
}

func takeTicket(t string, keep bool) (pinTicket, bool) {
	ticketsMu.Lock()
	defer ticketsMu.Unlock()
	v, ok := tickets[t]
	if !ok || time.Now().After(v.expires) {
		delete(tickets, t)
		return pinTicket{}, false
	}
	if !keep {
		delete(tickets, t)
	}
	return v, true
}

// finishLogin logs out the account's other device and opens a session.
func (s *Server) finishLogin(w http.ResponseWriter, u *User, isNew bool) {
	if !isNew {
		if err := s.store.RevokeSessions(u.ID); err != nil {
			writeErr(w, http.StatusInternalServerError, "internal error")
			return
		}
		s.hub.disconnect(u.ID)
	}
	tok, err := s.store.CreateSession(u.ID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"token": tok, "user": u, "isNew": isNew})
}

func (s *Server) pinLogin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Ticket string `json:"ticket"`
		PIN    string `json:"pin"`
	}
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if !s.limits.verifyPerIP.allow(clientIP(r)) {
		tooMany(w)
		return
	}
	t, ok := takeTicket(req.Ticket, true)
	if !ok {
		writeErr(w, http.StatusUnauthorized, "waqt guzar gaya: dobara code mangwayein")
		return
	}
	p, err := s.store.PINState(t.userID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	now := time.Now()
	if p.LockedUntil > now.UnixMilli() {
		writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": "bohat ghalat koshishein", "lockedUntil": p.LockedUntil})
		return
	}
	if p.Hash != "" && !checkPIN(p.Hash, req.PIN) {
		p.Fails++
		if d := lockFor(p.Fails); d > 0 {
			p.LockedUntil = now.Add(d).UnixMilli()
		}
		s.store.SavePIN(t.userID, p)
		writeJSON(w, http.StatusUnauthorized, map[string]any{"error": "ghalat PIN", "triesLeft": max(pinFreeTries-p.Fails, 0), "lockedUntil": p.LockedUntil})
		return
	}
	takeTicket(req.Ticket, false)
	p.Fails, p.LockedUntil, p.ResetAt = 0, 0, 0 // signing in with the PIN cancels a reset
	if err := s.store.SavePIN(t.userID, p); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	u, err := s.store.UserByID(t.userID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	s.finishLogin(w, u, false)
}

// pinReset is "Forgot PIN": the first call starts a 7-day wait (so someone
// who stole the sign-in code cannot just skip the PIN); after it, signing in
// works without the PIN and the PIN is removed.
func (s *Server) pinReset(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Ticket string `json:"ticket"`
	}
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	t, ok := takeTicket(req.Ticket, true)
	if !ok {
		writeErr(w, http.StatusUnauthorized, "waqt guzar gaya: dobara code mangwayein")
		return
	}
	p, err := s.store.PINState(t.userID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	now := time.Now().UnixMilli()
	if p.ResetAt == 0 {
		p.ResetAt = now
		if err := s.store.SavePIN(t.userID, p); err != nil {
			writeErr(w, http.StatusInternalServerError, "internal error")
			return
		}
	}
	if ready := p.ResetAt + pinResetWait.Milliseconds(); now < ready {
		writeJSON(w, http.StatusAccepted, map[string]any{"resetAt": ready})
		return
	}
	takeTicket(req.Ticket, false)
	if err := s.store.SavePIN(t.userID, PIN{}); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	u, err := s.store.UserByID(t.userID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	s.finishLogin(w, u, false)
}

// putHandle changes the account's phone number or email. The app first asks
// for a sign-in code to the new one (/v1/auth/request-otp), then sends it here.
func (s *Server) putHandle(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Phone string `json:"phone"`
		Email string `json:"email"`
		Code  string `json:"code"`
	}
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	id, msg := identityFrom(req.Phone, req.Email)
	if msg != "" {
		writeErr(w, http.StatusBadRequest, msg)
		return
	}
	if !s.limits.verifyPerIP.allow(clientIP(r)) {
		tooMany(w)
		return
	}
	ok, err := s.store.VerifyOTP(id.Value, strings.TrimSpace(req.Code))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if !ok {
		writeErr(w, http.StatusUnauthorized, "wrong or expired code")
		return
	}
	switch err := s.store.SetIdentity(u.ID, id); {
	case errors.Is(err, ErrTaken):
		writeErr(w, http.StatusConflict, "ye number ya email pehle se kisi aur account par hai")
		return
	case err != nil:
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	me, _ := s.store.UserByID(u.ID)
	writeJSON(w, http.StatusOK, me)
}
