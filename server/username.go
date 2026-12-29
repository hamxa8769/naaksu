package main

import (
	"crypto/subtle"
	"database/sql"
	"errors"
	"net/http"
	"regexp"
	"strings"
)

// Usernames: an optional handle others can reach you by without your number
// or email. There is no search and no suggestion: only the exact username
// finds someone. With a key set, the username alone is not enough either.
//
// While someone has a username, their number and email are no longer shown to
// other people (someone who already has the number keeps it, of course).

type Username struct {
	Name string `json:"username"`
	Key  string `json:"key"`
}

var (
	usernameRe    = regexp.MustCompile(`^[a-z0-9_.]{3,35}$`)
	usernameKeyRe = regexp.MustCompile(`^[A-Za-z0-9]{4,12}$`)
	reservedNames = map[string]bool{
		"naaksu": true, "admin": true, "administrator": true, "support": true, "help": true, "security": true,
		"official": true, "system": true, "agent": true, "moderator": true, "staff": true,
	}
)

// usernameFrom cleans what was typed ("@Ali.Khan" is "ali.khan") and says
// what is wrong with it, if anything.
func usernameFrom(raw string) (string, string) {
	n := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(raw), "@"))
	switch {
	case !usernameRe.MatchString(n):
		return "", "username 3 se 35 huroof ka ho: a-z, 0-9, _ aur ."
	case !strings.ContainsAny(n, "abcdefghijklmnopqrstuvwxyz"):
		return "", "username mein kam az kam ek harf ho"
	case strings.HasPrefix(n, ".") || strings.HasSuffix(n, ".") || strings.Contains(n, "..") || strings.HasPrefix(n, "www."):
		return "", "username mein . sirf darmiyan mein aa sakta hai"
	case reservedNames[n] || strings.HasPrefix(n, "naaksu"):
		return "", "ye username nahi liya ja sakta"
	}
	return n, ""
}

func (s *Server) getUsername(w http.ResponseWriter, r *http.Request, u *User) {
	n, err := s.store.Username(u.ID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, n)
}

// putUsername sets, changes or (with an empty name) removes my username.
func (s *Server) putUsername(w http.ResponseWriter, r *http.Request, u *User) {
	var req Username
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	// Trying names tells which are taken: as limited as looking people up.
	if !s.limits.lookupPerUsr.allow(u.ID) {
		tooMany(w)
		return
	}
	var n Username
	if strings.TrimSpace(req.Name) != "" {
		name, msg := usernameFrom(req.Name)
		if msg == "" && req.Key != "" && !usernameKeyRe.MatchString(req.Key) {
			msg = "key 4 se 12 huroof ya hindson ki ho"
		}
		if msg != "" {
			writeErr(w, http.StatusBadRequest, msg)
			return
		}
		n = Username{Name: name, Key: req.Key}
	}
	switch err := s.store.SetUsername(u.ID, n); {
	case errors.Is(err, ErrTaken):
		writeErr(w, http.StatusConflict, "ye username kisi aur ka hai")
	case err != nil:
		writeErr(w, http.StatusInternalServerError, "internal error")
	default:
		writeJSON(w, http.StatusOK, n)
	}
}

// lookupUsername finds someone by exact username (and key, if they set one).
func (s *Server) lookupUsername(w http.ResponseWriter, me *User, raw, key string) {
	name, msg := usernameFrom(raw)
	if msg != "" {
		writeErr(w, http.StatusBadRequest, msg)
		return
	}
	id, want, err := s.store.UserByUsername(name)
	if err != nil {
		writeErr(w, http.StatusNotFound, "ye username Naaksu par nahi hai")
		return
	}
	if want != "" && id != me.ID && subtle.ConstantTimeCompare([]byte(strings.ToLower(want)), []byte(strings.ToLower(strings.TrimSpace(key)))) != 1 {
		if key == "" {
			writeErr(w, http.StatusForbidden, "is username ke liye key bhi chahiye")
		} else {
			writeErr(w, http.StatusForbidden, "key ghalat hai")
		}
		return
	}
	u, err := s.store.UserByID(id)
	if err != nil {
		writeErr(w, http.StatusNotFound, "ye username Naaksu par nahi hai")
		return
	}
	writeJSON(w, http.StatusOK, viewOf(s.store, me.ID, u))
}

// ---- SQLite ----

func (s *Store) migrateUsernames() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS usernames (
	user_id    TEXT PRIMARY KEY REFERENCES users(id),
	name       TEXT NOT NULL UNIQUE,
	access_key TEXT NOT NULL DEFAULT ''
);`)
	return err
}

func (s *Store) Username(userID string) (Username, error) {
	var n Username
	err := s.db.QueryRow(`SELECT name, access_key FROM usernames WHERE user_id=?`, userID).Scan(&n.Name, &n.Key)
	if errors.Is(err, sql.ErrNoRows) {
		return Username{}, nil
	}
	return n, err
}

func (s *Store) UserByUsername(name string) (id, key string, err error) {
	err = s.db.QueryRow(`SELECT user_id, access_key FROM usernames WHERE name=?`, name).Scan(&id, &key)
	return id, key, err
}

func (s *Store) SetUsername(userID string, n Username) error {
	if n.Name == "" {
		_, err := s.db.Exec(`DELETE FROM usernames WHERE user_id=?`, userID)
		return err
	}
	var owner string
	if s.db.QueryRow(`SELECT user_id FROM usernames WHERE name=?`, n.Name).Scan(&owner) == nil && owner != userID {
		return ErrTaken
	}
	_, err := s.db.Exec(`INSERT INTO usernames(user_id, name, access_key) VALUES(?,?,?)
		ON CONFLICT(user_id) DO UPDATE SET name=excluded.name, access_key=excluded.access_key`, userID, n.Name, n.Key)
	if err != nil && strings.Contains(err.Error(), "UNIQUE") {
		return ErrTaken
	}
	return err
}

// ---- Postgres ----

func (s *PGStore) Username(userID string) (Username, error) {
	c, cancel := ctx()
	defer cancel()
	var n Username
	err := s.db.QueryRowContext(c, `SELECT name, access_key FROM naaksu.usernames WHERE user_id = $1`, userID).Scan(&n.Name, &n.Key)
	if errors.Is(err, sql.ErrNoRows) {
		return Username{}, nil
	}
	return n, err
}

func (s *PGStore) UserByUsername(name string) (id, key string, err error) {
	c, cancel := ctx()
	defer cancel()
	err = s.db.QueryRowContext(c, `SELECT user_id, access_key FROM naaksu.usernames WHERE name = $1`, name).Scan(&id, &key)
	return id, key, err
}

func (s *PGStore) SetUsername(userID string, n Username) error {
	c, cancel := ctx()
	defer cancel()
	if n.Name == "" {
		_, err := s.db.ExecContext(c, `DELETE FROM naaksu.usernames WHERE user_id = $1`, userID)
		return err
	}
	var owner string
	if s.db.QueryRowContext(c, `SELECT user_id FROM naaksu.usernames WHERE name = $1`, n.Name).Scan(&owner) == nil && owner != userID {
		return ErrTaken
	}
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.usernames(user_id, name, access_key) VALUES($1, $2, $3)
		ON CONFLICT (user_id) DO UPDATE SET name = excluded.name, access_key = excluded.access_key`, userID, n.Name, n.Key)
	if err != nil && strings.Contains(err.Error(), "usernames_name_key") {
		return ErrTaken
	}
	return err
}
