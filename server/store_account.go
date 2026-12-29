package main

import "database/sql"

// Account deletion and blocks, SQLite version.

func (s *Store) migrateBlocks() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS blocks (
	blocker    TEXT NOT NULL REFERENCES users(id),
	blocked    TEXT NOT NULL REFERENCES users(id),
	created_at INTEGER NOT NULL,
	PRIMARY KEY (blocker, blocked)
);
CREATE INDEX IF NOT EXISTS idx_blocks_blocked ON blocks(blocked);`)
	return err
}

func (s *Store) DeleteUser(id string) (string, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	var photo, phone, email sql.NullString
	if err := tx.QueryRow(`SELECT photo, phone, email FROM users WHERE id=?`, id).Scan(&photo, &phone, &email); err != nil {
		return "", err
	}
	for _, q := range []string{
		`DELETE FROM sessions WHERE user_id=?1`,
		`DELETE FROM one_time_prekeys WHERE user_id=?1`,
		`DELETE FROM identity_keys WHERE user_id=?1`,
		`DELETE FROM pending_messages WHERE recipient=?1 OR sender=?1`,
		`DELETE FROM pending_receipts WHERE recipient=?1 OR sender=?1`,
		`DELETE FROM blocks WHERE blocker=?1 OR blocked=?1`,
		`DELETE FROM push_tokens WHERE user_id=?1`,
		`DELETE FROM backups WHERE user_id=?1`,
		`DELETE FROM privacy WHERE user_id=?1`,
		`DELETE FROM contacts WHERE owner=?1 OR contact=?1`,
		`DELETE FROM last_seen_rules WHERE owner=?1 OR viewer=?1`,
		`DELETE FROM usernames WHERE user_id=?1`,
		`DELETE FROM support WHERE user_id=?1`,
		`DELETE FROM credits WHERE user_id=?1`,
		`DELETE FROM credit_ledger WHERE user_id=?1`,
		`DELETE FROM ai_free WHERE user_id=?1`,
		`DELETE FROM users WHERE id=?1`,
	} {
		if _, err := tx.Exec(q, id); err != nil {
			return "", err
		}
	}
	if _, err := tx.Exec(`DELETE FROM otps WHERE phone IN (?, ?)`, phone.String, email.String); err != nil {
		return "", err
	}
	return photo.String, tx.Commit()
}

func (s *Store) SetBlocked(blocker, blocked string, on bool) error {
	var err error
	if on {
		_, err = s.db.Exec(`INSERT OR IGNORE INTO blocks(blocker, blocked, created_at) VALUES(?,?,?)`, blocker, blocked, nowMs())
	} else {
		_, err = s.db.Exec(`DELETE FROM blocks WHERE blocker=? AND blocked=?`, blocker, blocked)
	}
	return err
}

func (s *Store) IsBlocked(blocker, blocked string) bool {
	var n int
	return s.db.QueryRow(`SELECT COUNT(*) FROM blocks WHERE blocker=? AND blocked=?`, blocker, blocked).Scan(&n) == nil && n > 0
}

func (s *Store) BlockedBy(blocker string) ([]string, error) {
	return s.ids(`SELECT blocked FROM blocks WHERE blocker=? ORDER BY created_at`, blocker)
}

func (s *Store) BlockersOf(blocked string) ([]string, error) {
	return s.ids(`SELECT blocker FROM blocks WHERE blocked=?`, blocked)
}

func (s *Store) ids(q string, arg string) ([]string, error) {
	rows, err := s.db.Query(q, arg)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

// ---- Postgres version ----

func (s *PGStore) DeleteUser(id string) (string, error) {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	var photo, phone, email sql.NullString
	// Everything else (sessions, keys, queue, receipts, blocks, agent usage)
	// goes with the user row through ON DELETE CASCADE.
	// Being in others' contact lists does not: remove that too.
	if _, err := tx.ExecContext(c, `DELETE FROM naaksu.contacts WHERE contact = $1`, id); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(c, `DELETE FROM naaksu.last_seen_rules WHERE viewer = $1`, id); err != nil {
		return "", err
	}
	for _, t := range []string{"support", "credits", "credit_ledger", "ai_free"} {
		if _, err := tx.ExecContext(c, `DELETE FROM naaksu.`+t+` WHERE user_id = $1`, id); err != nil {
			return "", err
		}
	}
	if err := tx.QueryRowContext(c, `DELETE FROM naaksu.users WHERE id = $1 RETURNING photo, phone, email`, id).
		Scan(&photo, &phone, &email); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(c, `DELETE FROM naaksu.otp_codes WHERE handle = ANY($1)`,
		[]string{phone.String, email.String}); err != nil {
		return "", err
	}
	if photo.Valid {
		if _, err := tx.ExecContext(c, `DELETE FROM naaksu.blobs WHERE id = $1`, photo.String); err != nil {
			return "", err
		}
	}
	return photo.String, tx.Commit()
}

func (s *PGStore) SetBlocked(blocker, blocked string, on bool) error {
	c, cancel := ctx()
	defer cancel()
	var err error
	if on {
		_, err = s.db.ExecContext(c, `INSERT INTO naaksu.blocks (blocker, blocked) VALUES ($1, $2) ON CONFLICT DO NOTHING`, blocker, blocked)
	} else {
		_, err = s.db.ExecContext(c, `DELETE FROM naaksu.blocks WHERE blocker = $1 AND blocked = $2`, blocker, blocked)
	}
	return err
}

func (s *PGStore) IsBlocked(blocker, blocked string) bool {
	c, cancel := ctx()
	defer cancel()
	var ok bool
	return s.db.QueryRowContext(c, `SELECT EXISTS (SELECT 1 FROM naaksu.blocks WHERE blocker = $1 AND blocked = $2)`,
		blocker, blocked).Scan(&ok) == nil && ok
}

func (s *PGStore) BlockedBy(blocker string) ([]string, error) {
	return s.ids(`SELECT blocked FROM naaksu.blocks WHERE blocker = $1 ORDER BY created_at`, blocker)
}

func (s *PGStore) BlockersOf(blocked string) ([]string, error) {
	return s.ids(`SELECT blocker FROM naaksu.blocks WHERE blocked = $1`, blocked)
}

func (s *PGStore) ids(q string, arg string) ([]string, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, q, arg)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

// ---- one phone per account: signing in logs the old phone out ----

func (s *Store) RevokeSessions(userID string) error {
	if _, err := s.db.Exec(`DELETE FROM push_tokens WHERE user_id=?`, userID); err != nil {
		return err
	}
	_, err := s.db.Exec(`DELETE FROM sessions WHERE user_id=?`, userID)
	return err
}

func (s *PGStore) RevokeSessions(userID string) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `WITH t AS (DELETE FROM naaksu.push_tokens WHERE user_id = $1)
		DELETE FROM naaksu.sessions WHERE user_id = $1`, userID)
	return err
}
