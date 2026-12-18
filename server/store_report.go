package main

import "encoding/json"

// Abuse reports. They keep plain ids (no foreign keys) so a report survives
// if the reported person deletes their account; they are dropped after a
// year (Postgres cleanup).

func (s *Store) migrateReports() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS reports (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	reporter   TEXT NOT NULL,
	reported   TEXT NOT NULL,
	reason     TEXT NOT NULL,
	note       TEXT NOT NULL DEFAULT '',
	messages   TEXT NOT NULL DEFAULT '[]',
	status     TEXT NOT NULL DEFAULT 'open',
	created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_reports_reported ON reports(reported);`)
	return err
}

func (s *Store) SaveReport(r *Report) error {
	msgs, _ := json.Marshal(r.Messages)
	_, err := s.db.Exec(`INSERT INTO reports(reporter, reported, reason, note, messages, created_at) VALUES(?,?,?,?,?,?)`,
		r.Reporter, r.Reported, r.Reason, r.Note, string(msgs), nowMs())
	return err
}

func (s *Store) ReportsAbout(userID string) ([]Report, error) {
	rows, err := s.db.Query(`SELECT reporter, reported, reason, note, messages FROM reports WHERE reported=? ORDER BY id`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Report
	for rows.Next() {
		var r Report
		var msgs string
		if err := rows.Scan(&r.Reporter, &r.Reported, &r.Reason, &r.Note, &msgs); err != nil {
			return nil, err
		}
		json.Unmarshal([]byte(msgs), &r.Messages)
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PGStore) SaveReport(r *Report) error {
	c, cancel := ctx()
	defer cancel()
	msgs, _ := json.Marshal(r.Messages)
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.reports (reporter, reported, reason, note, messages)
		VALUES ($1, $2, $3, $4, $5::jsonb)`, r.Reporter, r.Reported, r.Reason, r.Note, string(msgs))
	return err
}

func (s *PGStore) ReportsAbout(userID string) ([]Report, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT reporter, reported, reason, note, messages::text FROM naaksu.reports
		WHERE reported = $1 ORDER BY id`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Report
	for rows.Next() {
		var r Report
		var msgs string
		if err := rows.Scan(&r.Reporter, &r.Reported, &r.Reason, &r.Note, &msgs); err != nil {
			return nil, err
		}
		json.Unmarshal([]byte(msgs), &r.Messages)
		out = append(out, r)
	}
	return out, rows.Err()
}
