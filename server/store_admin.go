package main

import (
	"database/sql"
	"encoding/json"
	"errors"
	"strings"
	"time"
)

// What the admin dashboard reads: accounts (never messages: those are
// end-to-end encrypted and gone from the server once delivered), reports
// people chose to send, chats people chose to send to support, and bans.

type AdminUser struct {
	User
	CreatedAt int64 `json:"createdAt"`
	Banned    bool  `json:"banned"`
	Reports   int   `json:"reports"` // reports about this person
}

type AdminStats struct {
	Users       int `json:"users"`
	ActiveToday int `json:"activeToday"`
	NewThisWeek int `json:"newThisWeek"`
	Reports     int `json:"reports"`
	OpenReports int `json:"openReports"`
	Support     int `json:"support"`
	Banned      int `json:"banned"`
}

type ReportRow struct {
	ID int64 `json:"id"`
	Report
	Status    string `json:"status"`
	CreatedAt int64  `json:"createdAt"`
}

// SupportRow: a chat a user sent to support themselves (their choice, in the app).
type SupportRow struct {
	ID        int64           `json:"id"`
	UserID    string          `json:"userId"`
	Note      string          `json:"note"`
	Messages  json.RawMessage `json:"messages"`
	CreatedAt int64           `json:"createdAt"`
}

func (s *Store) migrateAdmin() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS bans (
	user_id TEXT PRIMARY KEY,
	reason  TEXT NOT NULL DEFAULT '',
	at      INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS support (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	user_id    TEXT NOT NULL,
	note       TEXT NOT NULL DEFAULT '',
	messages   TEXT NOT NULL DEFAULT '[]',
	created_at INTEGER NOT NULL
);`)
	return err
}

func likeQuery(q string) string {
	q = strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`).Replace(strings.TrimSpace(q))
	return "%" + q + "%"
}

func (s *Store) AdminUsers(q string, limit, offset int) ([]AdminUser, int, error) {
	where := `WHERE ?='' OR name LIKE ? ESCAPE '\' OR coalesce(phone,'') LIKE ? ESCAPE '\' OR coalesce(email,'') LIKE ? ESCAPE '\' OR id = ?`
	lq := likeQuery(q)
	args := []any{strings.TrimSpace(q), lq, lq, lq, strings.TrimSpace(q)}
	var total int
	if err := s.db.QueryRow(`SELECT count(*) FROM users `+where, args...).Scan(&total); err != nil {
		return nil, 0, err
	}
	rows, err := s.db.Query(`SELECT `+userCols+`, created_at,
		EXISTS(SELECT 1 FROM bans b WHERE b.user_id = users.id),
		(SELECT count(*) FROM reports r WHERE r.reported = users.id)
		FROM users `+where+` ORDER BY created_at DESC LIMIT ? OFFSET ?`, append(args, limit, offset)...)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()
	var out []AdminUser
	for rows.Next() {
		var a AdminUser
		if err := rows.Scan(&a.ID, &a.Phone, &a.Email, &a.Name, &a.About, &a.Photo, &a.LastSeen, &a.CreatedAt, &a.Banned, &a.Reports); err != nil {
			return nil, 0, err
		}
		out = append(out, a)
	}
	return out, total, rows.Err()
}

func (s *Store) AdminStats() (AdminStats, error) {
	var st AdminStats
	day := time.Now().Add(-24 * time.Hour).UnixMilli()
	week := time.Now().Add(-7 * 24 * time.Hour).UnixMilli()
	err := s.db.QueryRow(`SELECT
		(SELECT count(*) FROM users),
		(SELECT count(*) FROM users WHERE last_seen >= ?),
		(SELECT count(*) FROM users WHERE created_at >= ?),
		(SELECT count(*) FROM reports),
		(SELECT count(*) FROM reports WHERE status = 'open'),
		(SELECT count(*) FROM support),
		(SELECT count(*) FROM bans)`, day, week).
		Scan(&st.Users, &st.ActiveToday, &st.NewThisWeek, &st.Reports, &st.OpenReports, &st.Support, &st.Banned)
	return st, err
}

func (s *Store) SetBan(userID string, on bool, reason string) error {
	if !on {
		_, err := s.db.Exec(`DELETE FROM bans WHERE user_id=?`, userID)
		return err
	}
	_, err := s.db.Exec(`INSERT INTO bans(user_id, reason, at) VALUES(?,?,?) ON CONFLICT(user_id) DO UPDATE SET reason=excluded.reason`, userID, reason, nowMs())
	return err
}

func (s *Store) IsBanned(userID string) bool {
	var one int
	return s.db.QueryRow(`SELECT 1 FROM bans WHERE user_id=?`, userID).Scan(&one) == nil
}

func (s *Store) AllReports(limit int) ([]ReportRow, error) {
	rows, err := s.db.Query(`SELECT id, reporter, reported, reason, note, messages, status, created_at FROM reports ORDER BY id DESC LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []ReportRow
	for rows.Next() {
		var r ReportRow
		var msgs string
		if err := rows.Scan(&r.ID, &r.Reporter, &r.Reported, &r.Reason, &r.Note, &msgs, &r.Status, &r.CreatedAt); err != nil {
			return nil, err
		}
		json.Unmarshal([]byte(msgs), &r.Messages)
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *Store) SetReportStatus(id int64, status string) error {
	res, err := s.db.Exec(`UPDATE reports SET status=? WHERE id=?`, status, id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrNotFound
	}
	return nil
}

func (s *Store) SaveSupport(userID, note string, messages json.RawMessage) error {
	_, err := s.db.Exec(`INSERT INTO support(user_id, note, messages, created_at) VALUES(?,?,?,?)`, userID, note, string(messages), nowMs())
	return err
}

func (s *Store) SupportList(userID string, limit int) ([]SupportRow, error) {
	rows, err := s.db.Query(`SELECT id, user_id, note, messages, created_at FROM support WHERE ?='' OR user_id=? ORDER BY id DESC LIMIT ?`, userID, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []SupportRow
	for rows.Next() {
		var r SupportRow
		var msgs string
		if err := rows.Scan(&r.ID, &r.UserID, &r.Note, &msgs, &r.CreatedAt); err != nil {
			return nil, err
		}
		r.Messages = json.RawMessage(msgs)
		out = append(out, r)
	}
	return out, rows.Err()
}

// ---- Postgres ----

func (s *PGStore) AdminUsers(q string, limit, offset int) ([]AdminUser, int, error) {
	c, cancel := ctx()
	defer cancel()
	where := `WHERE $1 = '' OR u.name ILIKE $2 OR coalesce(u.phone,'') ILIKE $2 OR coalesce(u.email,'') ILIKE $2 OR u.id = $1`
	q = strings.TrimSpace(q)
	var total int
	if err := s.db.QueryRowContext(c, `SELECT count(*) FROM naaksu.users u `+where, q, likeQuery(q)).Scan(&total); err != nil {
		return nil, 0, err
	}
	rows, err := s.db.QueryContext(c, `SELECT u.id, coalesce(u.phone,''), coalesce(u.email,''), u.name, u.about, coalesce(u.photo,''), coalesce((extract(epoch from u.last_seen) * 1000)::bigint, 0), (extract(epoch from u.created_at) * 1000)::bigint,
		EXISTS(SELECT 1 FROM naaksu.bans b WHERE b.user_id = u.id),
		(SELECT count(*) FROM naaksu.reports r WHERE r.reported = u.id)
		FROM naaksu.users u `+where+` ORDER BY u.created_at DESC LIMIT $3 OFFSET $4`, q, likeQuery(q), limit, offset)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()
	var out []AdminUser
	for rows.Next() {
		var a AdminUser
		if err := rows.Scan(&a.ID, &a.Phone, &a.Email, &a.Name, &a.About, &a.Photo, &a.LastSeen, &a.CreatedAt, &a.Banned, &a.Reports); err != nil {
			return nil, 0, err
		}
		out = append(out, a)
	}
	return out, total, rows.Err()
}

func (s *PGStore) AdminStats() (AdminStats, error) {
	c, cancel := ctx()
	defer cancel()
	var st AdminStats
	day := time.Now().Add(-24 * time.Hour).UnixMilli()
	week := time.Now().Add(-7 * 24 * time.Hour).UnixMilli()
	err := s.db.QueryRowContext(c, `SELECT
		(SELECT count(*) FROM naaksu.users),
		(SELECT count(*) FROM naaksu.users WHERE last_seen >= $1::timestamptz),
		(SELECT count(*) FROM naaksu.users WHERE created_at >= $2::timestamptz),
		(SELECT count(*) FROM naaksu.reports),
		(SELECT count(*) FROM naaksu.reports WHERE status = 'open'),
		(SELECT count(*) FROM naaksu.support),
		(SELECT count(*) FROM naaksu.bans)`, msTime(day), msTime(week)).
		Scan(&st.Users, &st.ActiveToday, &st.NewThisWeek, &st.Reports, &st.OpenReports, &st.Support, &st.Banned)
	return st, err
}

func (s *PGStore) SetBan(userID string, on bool, reason string) error {
	c, cancel := ctx()
	defer cancel()
	if !on {
		_, err := s.db.ExecContext(c, `DELETE FROM naaksu.bans WHERE user_id = $1`, userID)
		return err
	}
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.bans (user_id, reason, at) VALUES ($1, $2, now())
		ON CONFLICT (user_id) DO UPDATE SET reason = excluded.reason`, userID, reason)
	return err
}

func (s *PGStore) IsBanned(userID string) bool {
	c, cancel := ctx()
	defer cancel()
	var one int
	return s.db.QueryRowContext(c, `SELECT 1 FROM naaksu.bans WHERE user_id = $1`, userID).Scan(&one) == nil
}

func (s *PGStore) AllReports(limit int) ([]ReportRow, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT id, reporter, reported, reason, note, messages::text, status, (extract(epoch from created_at) * 1000)::bigint FROM naaksu.reports ORDER BY id DESC LIMIT $1`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []ReportRow
	for rows.Next() {
		var r ReportRow
		var msgs string
		if err := rows.Scan(&r.ID, &r.Reporter, &r.Reported, &r.Reason, &r.Note, &msgs, &r.Status, &r.CreatedAt); err != nil {
			return nil, err
		}
		json.Unmarshal([]byte(msgs), &r.Messages)
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PGStore) SetReportStatus(id int64, status string) error {
	c, cancel := ctx()
	defer cancel()
	res, err := s.db.ExecContext(c, `UPDATE naaksu.reports SET status = $1 WHERE id = $2`, status, id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrNotFound
	}
	return nil
}

func (s *PGStore) SaveSupport(userID, note string, messages json.RawMessage) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.support (user_id, note, messages, created_at) VALUES ($1, $2, $3::jsonb, now())`, userID, note, string(messages))
	return err
}

func (s *PGStore) SupportList(userID string, limit int) ([]SupportRow, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT id, user_id, note, messages::text, (extract(epoch from created_at) * 1000)::bigint FROM naaksu.support WHERE $1 = '' OR user_id = $1 ORDER BY id DESC LIMIT $2`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []SupportRow
	for rows.Next() {
		var r SupportRow
		var msgs string
		if err := rows.Scan(&r.ID, &r.UserID, &r.Note, &msgs, &r.CreatedAt); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				break
			}
			return nil, err
		}
		r.Messages = json.RawMessage(msgs)
		out = append(out, r)
	}
	return out, rows.Err()
}
