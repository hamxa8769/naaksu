package main

import (
	"database/sql"
	"errors"
)

// Privacy settings, the two-step PIN, and each user's contacts (the people
// they chat with), used for "My contacts" in the privacy settings.

// Privacy is who may see what: "all", "contacts" or "none".
type Privacy struct {
	LastSeen string `json:"lastSeen"` // also "online"
	Photo    string `json:"photo"`
	About    string `json:"about"`
}

var defaultPrivacy = Privacy{LastSeen: "all", Photo: "all", About: "all"}

// PIN is the two-step verification state. Hash is "" when there is no PIN.
type PIN struct {
	Hash        string
	Fails       int
	LockedUntil int64 // ms
	ResetAt     int64 // ms; when "forgot PIN" was asked (0 = not asked)
}

func validAudience(v string) bool { return v == "all" || v == "contacts" || v == "none" }

func (s *Store) migratePrivacy() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS privacy (
	user_id         TEXT PRIMARY KEY REFERENCES users(id),
	last_seen       TEXT NOT NULL DEFAULT 'all',
	photo           TEXT NOT NULL DEFAULT 'all',
	about           TEXT NOT NULL DEFAULT 'all',
	pin_hash        TEXT NOT NULL DEFAULT '',
	pin_fails       INTEGER NOT NULL DEFAULT 0,
	pin_locked      INTEGER NOT NULL DEFAULT 0,
	pin_reset_at    INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS contacts (
	owner   TEXT NOT NULL REFERENCES users(id),
	contact TEXT NOT NULL,
	PRIMARY KEY (owner, contact)
);
CREATE TABLE IF NOT EXISTS last_seen_rules (
	owner   TEXT NOT NULL REFERENCES users(id),
	viewer  TEXT NOT NULL,
	mode    TEXT NOT NULL,
	PRIMARY KEY (owner, viewer)
);`)
	return err
}

func (s *Store) Privacy(userID string) (Privacy, error) {
	p := defaultPrivacy
	err := s.db.QueryRow(`SELECT last_seen, photo, about FROM privacy WHERE user_id=?`, userID).Scan(&p.LastSeen, &p.Photo, &p.About)
	if errors.Is(err, sql.ErrNoRows) {
		return defaultPrivacy, nil
	}
	return p, err
}

func (s *Store) SetPrivacy(userID string, p Privacy) error {
	_, err := s.db.Exec(`INSERT INTO privacy(user_id, last_seen, photo, about) VALUES(?,?,?,?)
		ON CONFLICT(user_id) DO UPDATE SET last_seen=excluded.last_seen, photo=excluded.photo, about=excluded.about`,
		userID, p.LastSeen, p.Photo, p.About)
	return err
}

func (s *Store) SetContacts(owner string, ids []string) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(`DELETE FROM contacts WHERE owner=?`, owner); err != nil {
		return err
	}
	for _, id := range ids {
		if _, err := tx.Exec(`INSERT OR IGNORE INTO contacts(owner, contact) VALUES(?,?)`, owner, id); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s *Store) HasContact(owner, contact string) bool {
	var one int
	return s.db.QueryRow(`SELECT 1 FROM contacts WHERE owner=? AND contact=?`, owner, contact).Scan(&one) == nil
}

func (s *Store) LastSeenRule(owner, viewer string) string {
	var m string
	_ = s.db.QueryRow(`SELECT mode FROM last_seen_rules WHERE owner=? AND viewer=?`, owner, viewer).Scan(&m)
	return m
}

func (s *Store) SetLastSeenRule(owner, viewer, mode string) error {
	if mode == "" {
		_, err := s.db.Exec(`DELETE FROM last_seen_rules WHERE owner=? AND viewer=?`, owner, viewer)
		return err
	}
	_, err := s.db.Exec(`INSERT INTO last_seen_rules(owner, viewer, mode) VALUES(?,?,?)
		ON CONFLICT(owner, viewer) DO UPDATE SET mode=excluded.mode`, owner, viewer, mode)
	return err
}

func (s *Store) PINState(userID string) (PIN, error) {
	var p PIN
	err := s.db.QueryRow(`SELECT pin_hash, pin_fails, pin_locked, pin_reset_at FROM privacy WHERE user_id=?`, userID).
		Scan(&p.Hash, &p.Fails, &p.LockedUntil, &p.ResetAt)
	if errors.Is(err, sql.ErrNoRows) {
		return PIN{}, nil
	}
	return p, err
}

func (s *Store) SavePIN(userID string, p PIN) error {
	_, err := s.db.Exec(`INSERT INTO privacy(user_id, pin_hash, pin_fails, pin_locked, pin_reset_at) VALUES(?,?,?,?,?)
		ON CONFLICT(user_id) DO UPDATE SET pin_hash=excluded.pin_hash, pin_fails=excluded.pin_fails,
		pin_locked=excluded.pin_locked, pin_reset_at=excluded.pin_reset_at`,
		userID, p.Hash, p.Fails, p.LockedUntil, p.ResetAt)
	return err
}

// ---- Postgres ----

func (s *PGStore) Privacy(userID string) (Privacy, error) {
	c, cancel := ctx()
	defer cancel()
	p := defaultPrivacy
	err := s.db.QueryRowContext(c, `SELECT last_seen, photo, about FROM naaksu.privacy WHERE user_id = $1`, userID).Scan(&p.LastSeen, &p.Photo, &p.About)
	if errors.Is(err, sql.ErrNoRows) {
		return defaultPrivacy, nil
	}
	return p, err
}

func (s *PGStore) SetPrivacy(userID string, p Privacy) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.privacy (user_id, last_seen, photo, about) VALUES ($1, $2, $3, $4)
		ON CONFLICT (user_id) DO UPDATE SET last_seen = excluded.last_seen, photo = excluded.photo, about = excluded.about`,
		userID, p.LastSeen, p.Photo, p.About)
	return err
}

func (s *PGStore) SetContacts(owner string, ids []string) error {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(c, `DELETE FROM naaksu.contacts WHERE owner = $1`, owner); err != nil {
		return err
	}
	if len(ids) > 0 {
		if _, err := tx.ExecContext(c, `INSERT INTO naaksu.contacts (owner, contact) SELECT $1, unnest($2::text[]) ON CONFLICT DO NOTHING`, owner, ids); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s *PGStore) HasContact(owner, contact string) bool {
	c, cancel := ctx()
	defer cancel()
	var one int
	return s.db.QueryRowContext(c, `SELECT 1 FROM naaksu.contacts WHERE owner = $1 AND contact = $2`, owner, contact).Scan(&one) == nil
}

func (s *PGStore) LastSeenRule(owner, viewer string) string {
	c, cancel := ctx()
	defer cancel()
	var m string
	_ = s.db.QueryRowContext(c, `SELECT mode FROM naaksu.last_seen_rules WHERE owner = $1 AND viewer = $2`, owner, viewer).Scan(&m)
	return m
}

func (s *PGStore) SetLastSeenRule(owner, viewer, mode string) error {
	c, cancel := ctx()
	defer cancel()
	if mode == "" {
		_, err := s.db.ExecContext(c, `DELETE FROM naaksu.last_seen_rules WHERE owner = $1 AND viewer = $2`, owner, viewer)
		return err
	}
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.last_seen_rules (owner, viewer, mode) VALUES ($1, $2, $3)
		ON CONFLICT (owner, viewer) DO UPDATE SET mode = excluded.mode`, owner, viewer, mode)
	return err
}

func (s *PGStore) PINState(userID string) (PIN, error) {
	c, cancel := ctx()
	defer cancel()
	var p PIN
	err := s.db.QueryRowContext(c, `SELECT pin_hash, pin_fails, pin_locked, pin_reset_at FROM naaksu.privacy WHERE user_id = $1`, userID).
		Scan(&p.Hash, &p.Fails, &p.LockedUntil, &p.ResetAt)
	if errors.Is(err, sql.ErrNoRows) {
		return PIN{}, nil
	}
	return p, err
}

func (s *PGStore) SavePIN(userID string, p PIN) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.privacy (user_id, pin_hash, pin_fails, pin_locked, pin_reset_at) VALUES ($1, $2, $3, $4, $5)
		ON CONFLICT (user_id) DO UPDATE SET pin_hash = excluded.pin_hash, pin_fails = excluded.pin_fails,
		pin_locked = excluded.pin_locked, pin_reset_at = excluded.pin_reset_at`,
		userID, p.Hash, p.Fails, p.LockedUntil, p.ResetAt)
	return err
}

// ErrTaken: another account already uses that phone number or email.
var ErrTaken = errors.New("taken")

// SetIdentity moves the account to a new phone number or email (verified by
// a code sent there). The old one is freed.
func (s *Store) SetIdentity(userID string, id Identity) error {
	if u, err := s.UserByIdentity(id); err == nil && u.ID != userID {
		return ErrTaken
	}
	var phone, email any
	if id.Email {
		email = id.Value
	} else {
		phone = id.Value
	}
	_, err := s.db.Exec(`UPDATE users SET phone=?, email=? WHERE id=?`, phone, email, userID)
	return err
}

func (s *PGStore) SetIdentity(userID string, id Identity) error {
	if u, err := s.UserByIdentity(id); err == nil && u.ID != userID {
		return ErrTaken
	}
	var phone, email any
	if id.Email {
		email = id.Value
	} else {
		phone = id.Value
	}
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `UPDATE naaksu.users SET phone = $1, email = $2 WHERE id = $3`, phone, email, userID)
	return err
}
