package main

import (
	"database/sql"
	"errors"
	"time"
)

// One encrypted backup per account. SetBackup and DeleteBackup return the
// blob id that is no longer used ("" if none), so its file can be removed.

func (s *Store) migrateBackups() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS backups (
	user_id    TEXT PRIMARY KEY REFERENCES users(id),
	blob_id    TEXT NOT NULL UNIQUE,
	size       INTEGER NOT NULL,
	updated_at INTEGER NOT NULL
);`)
	return err
}

func (s *Store) SetBackup(userID, blobID string, size int64) (string, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	var old string
	if err := tx.QueryRow(`SELECT blob_id FROM backups WHERE user_id=?`, userID).Scan(&old); err != nil && !errors.Is(err, sql.ErrNoRows) {
		return "", err
	}
	if _, err := tx.Exec(`INSERT INTO backups(user_id, blob_id, size, updated_at) VALUES(?,?,?,?)
		ON CONFLICT(user_id) DO UPDATE SET blob_id=excluded.blob_id, size=excluded.size, updated_at=excluded.updated_at`,
		userID, blobID, size, nowMs()); err != nil {
		return "", err
	}
	return old, tx.Commit()
}

func (s *Store) Backup(userID string) (*BackupInfo, error) {
	b := &BackupInfo{}
	err := s.db.QueryRow(`SELECT blob_id, size, updated_at FROM backups WHERE user_id=?`, userID).Scan(&b.BlobID, &b.Size, &b.UpdatedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	return b, err
}

func (s *Store) DeleteBackup(userID string) (string, error) {
	var old string
	err := s.db.QueryRow(`DELETE FROM backups WHERE user_id=? RETURNING blob_id`, userID).Scan(&old)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	return old, err
}

// ---- Postgres ----

func (s *PGStore) SetBackup(userID, blobID string, size int64) (string, error) {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	var old string
	if err := tx.QueryRowContext(c, `SELECT blob_id FROM naaksu.backups WHERE user_id = $1 FOR UPDATE`, userID).Scan(&old); err != nil && !errors.Is(err, sql.ErrNoRows) {
		return "", err
	}
	if _, err := tx.ExecContext(c, `INSERT INTO naaksu.backups (user_id, blob_id, size_bytes) VALUES ($1, $2, $3)
		ON CONFLICT (user_id) DO UPDATE SET blob_id = excluded.blob_id, size_bytes = excluded.size_bytes, updated_at = now()`,
		userID, blobID, size); err != nil {
		return "", err
	}
	return old, tx.Commit()
}

func (s *PGStore) Backup(userID string) (*BackupInfo, error) {
	c, cancel := ctx()
	defer cancel()
	b := &BackupInfo{}
	var at time.Time
	err := s.db.QueryRowContext(c, `SELECT blob_id, size_bytes, updated_at FROM naaksu.backups WHERE user_id = $1`, userID).
		Scan(&b.BlobID, &b.Size, &at)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	b.UpdatedAt = at.UnixMilli()
	return b, err
}

func (s *PGStore) DeleteBackup(userID string) (string, error) {
	c, cancel := ctx()
	defer cancel()
	var old string
	err := s.db.QueryRowContext(c, `DELETE FROM naaksu.backups WHERE user_id = $1 RETURNING blob_id`, userID).Scan(&old)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	return old, err
}
