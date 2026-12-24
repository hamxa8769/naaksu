package main

import (
	"database/sql"
	"errors"
	"time"
)

// Server settings the admin can change, credit balances, and free questions.

func (s *Store) migrateCredits() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS settings (
	key   TEXT PRIMARY KEY,
	value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS credits (
	user_id TEXT PRIMARY KEY,
	balance INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS credit_ledger (
	id      INTEGER PRIMARY KEY AUTOINCREMENT,
	user_id TEXT NOT NULL,
	delta   INTEGER NOT NULL,
	cost    INTEGER NOT NULL DEFAULT 0,
	kind    TEXT NOT NULL,
	note    TEXT NOT NULL DEFAULT '',
	at      INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ledger_user ON credit_ledger(user_id, id);
CREATE TABLE IF NOT EXISTS ai_free (
	user_id TEXT PRIMARY KEY,
	day     TEXT NOT NULL,
	used    INTEGER NOT NULL
);`)
	return err
}

func today() string { return time.Now().UTC().Format("2006-01-02") }

func (s *Store) Setting(key string) (string, error) {
	var v string
	err := s.db.QueryRow(`SELECT value FROM settings WHERE key=?`, key).Scan(&v)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrNotFound
	}
	return v, err
}

func (s *Store) SetSetting(key, value string) error {
	_, err := s.db.Exec(`INSERT INTO settings(key, value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value`, key, value)
	return err
}

func (s *Store) Credits(userID string) (int64, error) {
	var b int64
	err := s.db.QueryRow(`SELECT balance FROM credits WHERE user_id=?`, userID).Scan(&b)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return b, err
}

func (s *Store) AddCredits(userID string, delta, cost int64, kind, note string) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(`INSERT INTO credits(user_id, balance) VALUES(?,?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + excluded.balance`, userID, delta); err != nil {
		return err
	}
	if _, err := tx.Exec(`INSERT INTO credit_ledger(user_id, delta, cost, kind, note, at) VALUES(?,?,?,?,?,?)`, userID, delta, cost, kind, note, nowMs()); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Store) Ledger(userID string, limit int) ([]LedgerRow, error) {
	rows, err := s.db.Query(`SELECT delta, cost, kind, note, at FROM credit_ledger WHERE user_id=? ORDER BY id DESC LIMIT ?`, userID, limit)
	return scanLedger(rows, err)
}

func scanLedger(rows *sql.Rows, err error) ([]LedgerRow, error) {
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []LedgerRow{}
	for rows.Next() {
		var l LedgerRow
		if err := rows.Scan(&l.Delta, &l.Cost, &l.Kind, &l.Note, &l.At); err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

func (s *Store) CreditTotals() (CreditTotals, error) {
	var t CreditTotals
	err := s.db.QueryRow(`SELECT
		coalesce(sum(CASE WHEN kind='grant' THEN delta END), 0),
		coalesce(-sum(CASE WHEN kind='use' THEN delta END), 0),
		coalesce(sum(cost), 0) FROM credit_ledger`).Scan(&t.Granted, &t.Charged, &t.Cost)
	return t, err
}

// TakeFree uses one of today's free questions; false when none are left.
func (s *Store) TakeFree(userID string, limit int) (bool, error) {
	if limit <= 0 {
		return false, nil
	}
	res, err := s.db.Exec(`INSERT INTO ai_free(user_id, day, used) VALUES(?1,?2,1)
		ON CONFLICT(user_id) DO UPDATE SET used = CASE WHEN day = ?2 THEN used + 1 ELSE 1 END, day = ?2
		WHERE day <> ?2 OR used < ?3`, userID, today(), limit)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	return n > 0, err
}

func (s *Store) ReturnFree(userID string) error {
	_, err := s.db.Exec(`UPDATE ai_free SET used = used - 1 WHERE user_id=? AND day=? AND used > 0`, userID, today())
	return err
}

func (s *Store) FreeUsed(userID string) (int, error) {
	var n int
	err := s.db.QueryRow(`SELECT used FROM ai_free WHERE user_id=? AND day=?`, userID, today()).Scan(&n)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return n, err
}

// ---- Postgres ----

func (s *PGStore) Setting(key string) (string, error) {
	c, cancel := ctx()
	defer cancel()
	var v string
	err := s.db.QueryRowContext(c, `SELECT value FROM naaksu.settings WHERE key = $1`, key).Scan(&v)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrNotFound
	}
	return v, err
}

func (s *PGStore) SetSetting(key, value string) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.settings (key, value) VALUES ($1, $2) ON CONFLICT (key) DO UPDATE SET value = excluded.value`, key, value)
	return err
}

func (s *PGStore) Credits(userID string) (int64, error) {
	c, cancel := ctx()
	defer cancel()
	var b int64
	err := s.db.QueryRowContext(c, `SELECT balance FROM naaksu.credits WHERE user_id = $1`, userID).Scan(&b)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return b, err
}

func (s *PGStore) AddCredits(userID string, delta, cost int64, kind, note string) error {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(c, `INSERT INTO naaksu.credits AS cr (user_id, balance) VALUES ($1, $2)
		ON CONFLICT (user_id) DO UPDATE SET balance = cr.balance + excluded.balance`, userID, delta); err != nil {
		return err
	}
	if _, err := tx.ExecContext(c, `INSERT INTO naaksu.credit_ledger (user_id, delta, cost, kind, note) VALUES ($1, $2, $3, $4, $5)`, userID, delta, cost, kind, note); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *PGStore) Ledger(userID string, limit int) ([]LedgerRow, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT delta, cost, kind, note, (extract(epoch from at) * 1000)::bigint
		FROM naaksu.credit_ledger WHERE user_id = $1 ORDER BY id DESC LIMIT $2`, userID, limit)
	return scanLedger(rows, err)
}

func (s *PGStore) CreditTotals() (CreditTotals, error) {
	c, cancel := ctx()
	defer cancel()
	var t CreditTotals
	err := s.db.QueryRowContext(c, `SELECT
		coalesce(sum(delta) FILTER (WHERE kind = 'grant'), 0)::bigint,
		coalesce(-sum(delta) FILTER (WHERE kind = 'use'), 0)::bigint,
		coalesce(sum(cost), 0)::bigint FROM naaksu.credit_ledger`).Scan(&t.Granted, &t.Charged, &t.Cost)
	return t, err
}

func (s *PGStore) TakeFree(userID string, limit int) (bool, error) {
	if limit <= 0 {
		return false, nil
	}
	c, cancel := ctx()
	defer cancel()
	res, err := s.db.ExecContext(c, `INSERT INTO naaksu.ai_free AS f (user_id, day, used) VALUES ($1, $2, 1)
		ON CONFLICT (user_id) DO UPDATE SET used = CASE WHEN f.day = excluded.day THEN f.used + 1 ELSE 1 END, day = excluded.day
		WHERE f.day <> excluded.day OR f.used < $3`, userID, today(), limit)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	return n > 0, err
}

func (s *PGStore) ReturnFree(userID string) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `UPDATE naaksu.ai_free SET used = used - 1 WHERE user_id = $1 AND day = $2 AND used > 0`, userID, today())
	return err
}

func (s *PGStore) FreeUsed(userID string) (int, error) {
	c, cancel := ctx()
	defer cancel()
	var n int
	err := s.db.QueryRowContext(c, `SELECT used FROM naaksu.ai_free WHERE user_id = $1 AND day = $2`, userID, today()).Scan(&n)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return n, err
}
