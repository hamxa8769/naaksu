package main

import (
	"errors"
	"fmt"
	"log"
	"net/http"
	"net/smtp"
	"regexp"
	"strings"
	"time"
)

// Sign-in, WhatsApp style: an account belongs to a phone number or an email
// address. A 6-digit code proves you own it; then you set your profile.

// Identity is a verified-by-code login: a phone number or an email address.
type Identity struct {
	Value string // "+923001234567" or "ali@example.com"
	Email bool
}

var emailRe = regexp.MustCompile(`^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$`)

func normalizeEmail(e string) (string, bool) {
	e = strings.ToLower(strings.TrimSpace(e))
	return e, len(e) <= 254 && emailRe.MatchString(e)
}

// identityFrom reads {"phone": ...} or {"email": ...}.
func identityFrom(phone, email string) (Identity, string) {
	if strings.TrimSpace(email) != "" {
		e, ok := normalizeEmail(email)
		if !ok {
			return Identity{}, "email address sahi nahi"
		}
		return Identity{Value: e, Email: true}, ""
	}
	p, ok := normalizePhone(phone)
	if !ok {
		return Identity{}, "phone must be in international format, e.g. +923001234567"
	}
	return Identity{Value: p}, ""
}

// ---- email delivery ----

type Mailer struct {
	Host, Port, User, Pass, From string
}

func (m *Mailer) configured() bool { return m != nil && m.Host != "" && m.From != "" }

func (m *Mailer) SendCode(to, code string) error {
	return m.Send(to, "Naaksu code: "+code,
		"Your Naaksu code: "+code+"\r\n\r\n"+
			"It works for 5 minutes. Never share it, Naaksu will never ask for it.\r\n\r\n"+
			"Aap ka Naaksu code: "+code+"\r\n\r\n"+
			"Ye code 5 minute tak chalega. Kisi ko na batayein, Naaksu bhi kabhi nahi poochega.\r\n"+
			"Agar aap ne nahi manga to is email ko nazar-andaaz kar dein.\r\n")
}

// Send mails a plain-text message. subject and to must come from the server,
// never from user input (they go into headers).
func (m *Mailer) Send(to, subject, text string) error {
	body := "From: Naaksu <" + m.From + ">\r\n" +
		"To: " + to + "\r\n" +
		"Subject: " + subject + "\r\n" +
		"MIME-Version: 1.0\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n" + text
	var auth smtp.Auth
	if m.User != "" {
		auth = smtp.PlainAuth("", m.User, m.Pass, m.Host)
	}
	return smtp.SendMail(m.Host+":"+m.Port, auth, m.From, []string{to}, []byte(body))
}

// ---- handlers ----

// phoneSignIn: codes to phone numbers need an SMS provider, which is not
// connected yet; in dev mode the code comes back in the response instead.
func (s *Server) phoneSignIn() bool { return s.dev }

// signInMethods lets the app offer only what this server can deliver.
func (s *Server) signInMethods(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]bool{"phone": s.phoneSignIn(), "email": s.dev || s.mail.configured()})
}

func (s *Server) requestOTP(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Phone string `json:"phone"`
		Email string `json:"email"`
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
	if !s.limits.otpPerIP.allow(clientIP(r)) || !s.limits.otpPerHandle.allow(id.Value) {
		tooMany(w)
		return
	}
	if s.review.is(id.Value) {
		// Store reviewer account: fixed code, nothing is sent.
		writeJSON(w, http.StatusOK, map[string]any{"expiresIn": 300, "resendIn": int(otpResendWait.Seconds())})
		return
	}
	if !id.Email && !s.phoneSignIn() {
		writeErr(w, http.StatusServiceUnavailable, "Phone se sign-in abhi dastyab nahi. Email istemal karein.")
		return
	}
	if id.Email && !s.dev && !s.mail.configured() {
		writeErr(w, http.StatusServiceUnavailable, "email sign-in is not set up on this server")
		return
	}
	code, err := s.store.CreateOTP(id.Value, 5*time.Minute)
	if errors.Is(err, ErrTooSoon) {
		writeErr(w, http.StatusTooManyRequests, "thora ruk kar dobara code mangein")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	resp := map[string]any{"expiresIn": 300, "resendIn": int(otpResendWait.Seconds())}
	if id.Email {
		resp["email"] = id.Value
	} else {
		resp["phone"] = id.Value
	}
	switch {
	case id.Email && s.mail.configured():
		if err := s.mail.SendCode(id.Value, code); err != nil {
			log.Printf("email to %s failed: %v", id.Value, err)
			writeErr(w, http.StatusBadGateway, "email nahi ja saki, dobara koshish karein")
			return
		}
	}
	if s.dev {
		log.Printf("OTP for %s: %s", id.Value, code)
		resp["devCode"] = code
	}
	writeJSON(w, http.StatusOK, resp)
}

func (s *Server) verifyOTP(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Phone string `json:"phone"`
		Email string `json:"email"`
		Code  string `json:"code"`
		Name  string `json:"name"`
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
	var valid bool
	var err error
	if s.review.is(id.Value) {
		valid = s.review.accepts(id.Value, strings.TrimSpace(req.Code))
	} else {
		valid, err = s.store.VerifyOTP(id.Value, strings.TrimSpace(req.Code))
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if !valid {
		writeErr(w, http.StatusUnauthorized, "wrong or expired code")
		return
	}
	u, isNew, err := s.store.UpsertUser(id, clip(strings.TrimSpace(req.Name), 64))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	// Two-step verification: the code alone is not enough. The old phone
	// stays signed in until the PIN is right.
	if !isNew {
		if p, err := s.store.PINState(u.ID); err == nil && p.Hash != "" {
			resp := map[string]any{"needPin": true, "ticket": newPINTicket(u.ID)}
			if p.ResetAt > 0 {
				resp["resetAt"] = p.ResetAt + pinResetWait.Milliseconds()
			}
			writeJSON(w, http.StatusOK, resp)
			return
		}
	}
	// One phone per account, like WhatsApp: two phones with different keys would
	// each make messages to the other unreadable.
	s.finishLogin(w, u, isNew)
}

// putMe saves the profile: name (required), about line, photo blob id.
func (s *Server) putMe(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Name  string `json:"name"`
		About string `json:"about"`
		Photo string `json:"photo"`
	}
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	name := clip(strings.TrimSpace(req.Name), 64)
	if name == "" {
		writeErr(w, http.StatusBadRequest, "naam zaroori hai")
		return
	}
	if req.Photo != "" && !blobIDRe.MatchString(req.Photo) {
		writeErr(w, http.StatusBadRequest, "bad photo id")
		return
	}
	if err := s.store.UpdateProfile(u.ID, name, clip(strings.TrimSpace(req.About), 140), req.Photo); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	me, _ := s.store.UserByID(u.ID)
	writeJSON(w, http.StatusOK, me)
}

func (s *Server) lookup(w http.ResponseWriter, r *http.Request, me *User) {
	if !s.limits.lookupPerUsr.allow(me.ID) {
		tooMany(w)
		return
	}
	q := r.URL.Query()
	if q.Has("username") {
		s.lookupUsername(w, me, q.Get("username"), q.Get("key"))
		return
	}
	id, msg := identityFrom(q.Get("phone"), q.Get("email"))
	if msg != "" {
		writeErr(w, http.StatusBadRequest, msg)
		return
	}
	u, err := s.store.UserByIdentity(id)
	if err != nil {
		writeErr(w, http.StatusNotFound, "ye "+map[bool]string{true: "email", false: "number"}[id.Email]+" Naaksu par nahi hai")
		return
	}
	v := *viewOf(s.store, me.ID, u)
	v.Phone, v.Email = u.Phone, "" // what they looked up by, they already know
	if id.Email {
		v.Phone, v.Email = "", u.Email
	}
	writeJSON(w, http.StatusOK, &v)
}

func clip(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[:n])
	}
	return s
}

// ---- schema ----

// migrateUsers moves the users table to the version with email, about and
// photo (phone becomes optional for email-only accounts).
func (s *Store) migrateUsers() error {
	var n int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM pragma_table_info('users') WHERE name='email'`).Scan(&n); err != nil {
		return err
	}
	if n > 0 {
		return nil
	}
	// Foreign keys must be off while the parent table is swapped (SQLite's
	// documented procedure); the store uses a single connection.
	if _, err := s.db.Exec(`PRAGMA foreign_keys=OFF`); err != nil {
		return err
	}
	defer s.db.Exec(`PRAGMA foreign_keys=ON`)
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, q := range []string{
		`CREATE TABLE users_v2 (
			id         TEXT PRIMARY KEY,
			phone      TEXT UNIQUE,
			email      TEXT UNIQUE,
			name       TEXT NOT NULL DEFAULT '',
			about      TEXT NOT NULL DEFAULT '',
			photo      TEXT NOT NULL DEFAULT '',
			last_seen  INTEGER NOT NULL DEFAULT 0,
			created_at INTEGER NOT NULL,
			CHECK (phone IS NOT NULL OR email IS NOT NULL)
		)`,
		`INSERT INTO users_v2(id, phone, name, last_seen, created_at) SELECT id, phone, name, last_seen, created_at FROM users`,
		`DROP TABLE users`,
		`ALTER TABLE users_v2 RENAME TO users`,
	} {
		if _, err := tx.Exec(q); err != nil {
			return fmt.Errorf("migrate users: %w", err)
		}
	}
	return tx.Commit()
}
