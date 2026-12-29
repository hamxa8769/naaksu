package main

import (
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"sync/atomic"
	"time"

	_ "modernc.org/sqlite"
)

// Store keeps users, sessions and the store-and-forward queue.
// The server never keeps message history: a message lives here only until
// the recipient's device confirms delivery. Message bodies are opaque bytes
// to the server (they become Signal ciphertext in phase 2).
type Store struct {
	db          *sql.DB
	agentLimits agentLimiter
}

type User struct {
	ID       string `json:"id"`
	Phone    string `json:"phone"` // E.164, or "" for email-only accounts
	Email    string `json:"email"` // lower-case, or ""
	Name     string `json:"name"`
	About    string `json:"about"`
	Photo    string `json:"photo"` // blob id of the profile photo, or ""
	LastSeen int64  `json:"lastSeen"`
	Username string `json:"username,omitempty"` // only set when shown to others (viewOf)
}

var ErrNotFound = errors.New("not found")

func OpenStore(path string) (*Store, error) {
	dsn := fmt.Sprintf("file:%s?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_pragma=foreign_keys(1)", path)
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1) // SQLite: one writer; keeps things simple and safe.
	s := &Store{db: db}
	err = s.migrate()
	if err == nil {
		err = s.migrateUsers()
	}
	if err == nil {
		err = s.migrateKeys()
	}
	if err == nil {
		err = s.migrateBlocks()
	}
	if err == nil {
		err = s.migratePush()
	}
	if err == nil {
		err = s.migrateReports()
	}
	if err == nil {
		err = s.migratePrivacy()
	}
	if err == nil {
		err = s.migrateUsernames()
	}
	if err == nil {
		err = s.migrateBackups()
	}
	if err == nil {
		err = s.migrateAdmin()
	}
	if err == nil {
		err = s.migrateCredits()
	}
	if err != nil {
		db.Close()
		return nil, err
	}
	return s, nil
}

func (s *Store) Close() error { return s.db.Close() }

func (s *Store) migrate() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS users (
	id         TEXT PRIMARY KEY,
	phone      TEXT NOT NULL UNIQUE,
	name       TEXT NOT NULL DEFAULT '',
	last_seen  INTEGER NOT NULL DEFAULT 0,
	created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS otps (
	phone      TEXT PRIMARY KEY,
	code       TEXT NOT NULL,
	expires_at INTEGER NOT NULL,
	attempts   INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS sessions (
	token      TEXT PRIMARY KEY,
	user_id    TEXT NOT NULL REFERENCES users(id),
	created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS pending_messages (
	id         TEXT PRIMARY KEY,
	sender     TEXT NOT NULL,
	recipient  TEXT NOT NULL,
	body       TEXT NOT NULL,
	kind       TEXT NOT NULL DEFAULT 'text',
	client_ts  INTEGER NOT NULL,
	server_ts  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_pending_recipient ON pending_messages(recipient, server_ts);
CREATE TABLE IF NOT EXISTS pending_receipts (
	seq        INTEGER PRIMARY KEY AUTOINCREMENT,
	recipient  TEXT NOT NULL,
	sender     TEXT NOT NULL,
	message_id TEXT NOT NULL,
	status     TEXT NOT NULL,
	ts         INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_receipts_recipient ON pending_receipts(recipient, seq);
`)
	return err
}

func randomHex(n int) string {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}

func randomDigits(n int) string {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	for i := range b {
		b[i] = '0' + b[i]%10
	}
	return string(b)
}

func nowMs() int64 { return time.Now().UnixMilli() }

var lastStamp atomic.Int64

// stampMs is the time given to a message. Never the same twice, and always
// later than the one before: two messages in the same millisecond would
// otherwise have no order, and could arrive swapped.
func stampMs() int64 {
	for {
		last, now := lastStamp.Load(), nowMs()
		if now <= last {
			now = last + 1
		}
		if lastStamp.CompareAndSwap(last, now) {
			return now
		}
	}
}

// ---- auth ----

// ErrTooSoon: a new code was asked for before the resend wait is over.
var ErrTooSoon = errors.New("too soon")

const otpResendWait = 30 * time.Second

func (s *Store) CreateOTP(phone string, ttl time.Duration) (string, error) {
	var exp int64
	if err := s.db.QueryRow(`SELECT expires_at FROM otps WHERE phone=?`, phone).Scan(&exp); err == nil {
		sent := time.UnixMilli(exp).Add(-ttl)
		if time.Since(sent) < otpResendWait {
			return "", ErrTooSoon
		}
	}
	code := randomDigits(6)
	_, err := s.db.Exec(`INSERT INTO otps(phone, code, expires_at, attempts) VALUES(?,?,?,0)
		ON CONFLICT(phone) DO UPDATE SET code=excluded.code, expires_at=excluded.expires_at, attempts=0`,
		phone, code, time.Now().Add(ttl).UnixMilli())
	return code, err
}

// VerifyOTP checks the code (max 5 attempts) and consumes it on success.
func (s *Store) VerifyOTP(phone, code string) (bool, error) {
	var want string
	var exp int64
	var attempts int
	err := s.db.QueryRow(`SELECT code, expires_at, attempts FROM otps WHERE phone=?`, phone).Scan(&want, &exp, &attempts)
	if errors.Is(err, sql.ErrNoRows) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	if attempts >= 5 || nowMs() > exp {
		return false, nil
	}
	if want != code {
		_, err = s.db.Exec(`UPDATE otps SET attempts=attempts+1 WHERE phone=?`, phone)
		return false, err
	}
	_, err = s.db.Exec(`DELETE FROM otps WHERE phone=?`, phone)
	return err == nil, err
}

// UpsertUser finds the account for a verified phone or email, creating it
// on first sign-in. isNew tells the app to show profile set-up.
func (s *Store) UpsertUser(id Identity, name string) (u *User, isNew bool, err error) {
	u, err = s.UserByIdentity(id)
	if err == nil {
		if name != "" && name != u.Name {
			if _, err := s.db.Exec(`UPDATE users SET name=? WHERE id=?`, name, u.ID); err != nil {
				return nil, false, err
			}
			u.Name = name
		}
		return u, false, nil
	}
	if !errors.Is(err, ErrNotFound) {
		return nil, false, err
	}
	u = &User{ID: randomHex(12), Name: name}
	var phone, email any
	if id.Email {
		u.Email, email = id.Value, id.Value
	} else {
		u.Phone, phone = id.Value, id.Value
	}
	_, err = s.db.Exec(`INSERT INTO users(id, phone, email, name, created_at) VALUES(?,?,?,?,?)`, u.ID, phone, email, u.Name, nowMs())
	return u, true, err
}

const userCols = `id, coalesce(phone,''), coalesce(email,''), name, about, photo, last_seen`

func (s *Store) scanUser(row *sql.Row) (*User, error) {
	u := &User{}
	err := row.Scan(&u.ID, &u.Phone, &u.Email, &u.Name, &u.About, &u.Photo, &u.LastSeen)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	return u, err
}

func (s *Store) UserByIdentity(id Identity) (*User, error) {
	col := "phone"
	if id.Email {
		col = "email"
	}
	return s.scanUser(s.db.QueryRow(`SELECT `+userCols+` FROM users WHERE `+col+`=?`, id.Value))
}

// UpdateProfile sets name, about line and photo (blob id).
func (s *Store) UpdateProfile(id, name, about, photo string) error {
	_, err := s.db.Exec(`UPDATE users SET name=?, about=?, photo=? WHERE id=?`, name, about, photo, id)
	return err
}

func (s *Store) UserByID(id string) (*User, error) {
	return s.scanUser(s.db.QueryRow(`SELECT `+userCols+` FROM users WHERE id=?`, id))
}

func (s *Store) TouchLastSeen(id string, ts int64) error {
	_, err := s.db.Exec(`UPDATE users SET last_seen=? WHERE id=?`, ts, id)
	return err
}

func (s *Store) CreateSession(userID string) (string, error) {
	tok := randomHex(32)
	_, err := s.db.Exec(`INSERT INTO sessions(token, user_id, created_at) VALUES(?,?,?)`, tok, userID, nowMs())
	return tok, err
}

func (s *Store) UserForToken(tok string) (*User, error) {
	return s.scanUser(s.db.QueryRow(`SELECT u.id, coalesce(u.phone,''), coalesce(u.email,''), u.name, u.about, u.photo, u.last_seen
		FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token=?`, tok))
}

// ---- store and forward ----

type Envelope struct {
	ID       string `json:"id"`
	From     string `json:"from"`
	To       string `json:"to"`
	Body     string `json:"body"`
	Kind     string `json:"kind"`
	ClientTs int64  `json:"ts"`
	ServerTs int64  `json:"serverTs"`
}

// QueueMessage stores the message for delivery. It is idempotent on the
// client-generated id: a resend after a dropped ack returns the original
// server timestamp and inserted=false.
func (s *Store) QueueMessage(e *Envelope) (inserted bool, err error) {
	res, err := s.db.Exec(`INSERT OR IGNORE INTO pending_messages(id, sender, recipient, body, kind, client_ts, server_ts)
		VALUES(?,?,?,?,?,?,?)`, e.ID, e.From, e.To, e.Body, e.Kind, e.ClientTs, e.ServerTs)
	if err != nil {
		return false, err
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		var sender string
		if err := s.db.QueryRow(`SELECT sender, server_ts FROM pending_messages WHERE id=?`, e.ID).Scan(&sender, &e.ServerTs); err != nil {
			// Already delivered and removed: treat as a duplicate.
			if errors.Is(err, sql.ErrNoRows) {
				return false, nil
			}
			return false, err
		}
		if sender != e.From {
			return false, errors.New("message id collision")
		}
		return false, nil
	}
	return true, nil
}

func (s *Store) PendingFor(recipient string) ([]Envelope, error) {
	rows, err := s.db.Query(`SELECT id, sender, recipient, body, kind, client_ts, server_ts
		FROM pending_messages WHERE recipient=? ORDER BY server_ts`, recipient)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Envelope
	for rows.Next() {
		var e Envelope
		if err := rows.Scan(&e.ID, &e.From, &e.To, &e.Body, &e.Kind, &e.ClientTs, &e.ServerTs); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

// DeleteDelivered removes messages the recipient confirmed and returns
// sender -> ids so delivery receipts can be routed.
func (s *Store) DeleteDelivered(recipient string, ids []string) (map[string][]string, error) {
	out := map[string][]string{}
	for _, id := range ids {
		var sender string
		err := s.db.QueryRow(`DELETE FROM pending_messages WHERE id=? AND recipient=? RETURNING sender`, id, recipient).Scan(&sender)
		if errors.Is(err, sql.ErrNoRows) {
			continue
		}
		if err != nil {
			return nil, err
		}
		out[sender] = append(out[sender], id)
	}
	return out, nil
}

type Receipt struct {
	Seq    int64  `json:"-"`
	From   string `json:"from"`
	ID     string `json:"id"`
	Status string `json:"status"`
	Ts     int64  `json:"ts"`
}

func (s *Store) QueueReceipt(recipient, sender, messageID, status string, ts int64) error {
	_, err := s.db.Exec(`INSERT INTO pending_receipts(recipient, sender, message_id, status, ts) VALUES(?,?,?,?,?)`,
		recipient, sender, messageID, status, ts)
	return err
}

func (s *Store) PendingReceipts(recipient string) ([]Receipt, error) {
	rows, err := s.db.Query(`SELECT seq, sender, message_id, status, ts FROM pending_receipts WHERE recipient=? ORDER BY seq`, recipient)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Receipt
	for rows.Next() {
		var r Receipt
		if err := rows.Scan(&r.Seq, &r.From, &r.ID, &r.Status, &r.Ts); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *Store) DeleteReceiptsUpTo(recipient string, seq int64) error {
	_, err := s.db.Exec(`DELETE FROM pending_receipts WHERE recipient=? AND seq<=?`, recipient, seq)
	return err
}

// ---- attachments and agent limits (SQLite) ----
// On disk, a blob's age is its file time; only profile photos are kept past
// blobTTL. Agent limits live in memory (one server process).

func (s *Store) RecordBlob(id, owner string, size int64) error { return nil }

// Backups are private to their owner: GET /v1/blobs never serves them.
func (s *Store) BlobLive(id string) (bool, error) {
	var n int
	err := s.db.QueryRow(`SELECT COUNT(*) FROM backups WHERE blob_id=?`, id).Scan(&n)
	return n == 0, err
}

// BlobInUse: profile photos and backups survive the 30-day sweep.
func (s *Store) BlobInUse(id string) bool {
	var n int
	err := s.db.QueryRow(`SELECT (SELECT COUNT(*) FROM users WHERE photo=?1) + (SELECT COUNT(*) FROM backups WHERE blob_id=?1)`, id).Scan(&n)
	return err != nil || n > 0 // on error keep the file
}

func (s *Store) AllowAgent(userID string) (bool, error) { return s.agentLimits.allow(userID), nil }
