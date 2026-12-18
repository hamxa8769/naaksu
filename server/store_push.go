package main

// Push device tokens. A token belongs to one device; if that device signs in
// to another account, the token moves with it.

func (s *Store) migratePush() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS push_tokens (
	token      TEXT PRIMARY KEY,
	user_id    TEXT NOT NULL REFERENCES users(id),
	platform   TEXT NOT NULL,
	updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_push_user ON push_tokens(user_id);`)
	return err
}

func (s *Store) SavePushToken(userID, token, platform string) error {
	_, err := s.db.Exec(`INSERT INTO push_tokens(token, user_id, platform, updated_at) VALUES(?,?,?,?)
		ON CONFLICT(token) DO UPDATE SET user_id=excluded.user_id, platform=excluded.platform, updated_at=excluded.updated_at`,
		token, userID, platform, nowMs())
	if err == nil {
		// Keep at most 10 devices per account.
		_, err = s.db.Exec(`DELETE FROM push_tokens WHERE user_id=? AND token NOT IN
			(SELECT token FROM push_tokens WHERE user_id=? ORDER BY updated_at DESC LIMIT 10)`, userID, userID)
	}
	return err
}

func (s *Store) DeletePushToken(token string) {
	s.db.Exec(`DELETE FROM push_tokens WHERE token=?`, token)
}

func (s *Store) PushTokens(userID string) ([]string, error) {
	return s.ids(`SELECT token FROM push_tokens WHERE user_id=?`, userID)
}

// ---- Postgres ----

func (s *PGStore) SavePushToken(userID, token, platform string) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `
		INSERT INTO naaksu.push_tokens (token, user_id, platform) VALUES ($1, $2, $3)
		ON CONFLICT (token) DO UPDATE SET user_id = excluded.user_id, platform = excluded.platform, updated_at = now()`,
		token, userID, platform)
	if err == nil {
		_, err = s.db.ExecContext(c, `DELETE FROM naaksu.push_tokens WHERE user_id = $1 AND token NOT IN
			(SELECT token FROM naaksu.push_tokens WHERE user_id = $1 ORDER BY updated_at DESC LIMIT 10)`, userID)
	}
	return err
}

func (s *PGStore) DeletePushToken(token string) {
	c, cancel := ctx()
	defer cancel()
	s.db.ExecContext(c, `DELETE FROM naaksu.push_tokens WHERE token = $1`, token)
}

func (s *PGStore) PushTokens(userID string) ([]string, error) {
	return s.ids(`SELECT token FROM naaksu.push_tokens WHERE user_id = $1`, userID)
}
