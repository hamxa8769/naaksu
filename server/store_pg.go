package main

import (
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/base64"
	"errors"
	"fmt"
	"log"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	_ "github.com/jackc/pgx/v5/stdlib"
)

// PGStore keeps the server's data in Postgres (Supabase in production).
// The tables are in schema "naaksu" and are created by
// supabase/migrations/20261214000000_naaksu_server.sql; this code never
// creates or alters tables, it only checks they are there.
//
// Differences from the SQLite store, all for safety:
//   - sign-in codes and session tokens are stored only as SHA-256 hashes;
//   - public keys are bytea with their exact lengths checked by the database;
//   - the offline queue and blobs expire inside the database (naaksu.cleanup).
type PGStore struct {
	db *sql.DB
	// Called with blob ids that cleanup removed, to delete their files too.
	OnBlobsExpired func(ids []string)
}

const pgTimeout = 10 * time.Second

func OpenPGStore(dsn string) (*PGStore, error) {
	db, err := sql.Open("pgx", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(15)
	db.SetMaxIdleConns(5)
	db.SetConnMaxIdleTime(5 * time.Minute)
	ctx, cancel := context.WithTimeout(context.Background(), pgTimeout)
	defer cancel()
	var ok bool
	err = db.QueryRowContext(ctx, `SELECT to_regclass('naaksu.users') IS NOT NULL AND to_regclass('naaksu.blocks') IS NOT NULL AND to_regclass('naaksu.push_tokens') IS NOT NULL AND to_regclass('naaksu.reports') IS NOT NULL AND to_regclass('naaksu.backups') IS NOT NULL AND to_regclass('naaksu.privacy') IS NOT NULL AND to_regclass('naaksu.usernames') IS NOT NULL`).Scan(&ok)
	if err == nil && !ok {
		err = errors.New("database schema is missing or old: apply every file in supabase/migrations in order")
	}
	if err != nil {
		db.Close()
		return nil, fmt.Errorf("postgres: %w", err)
	}
	return &PGStore{db: db}, nil
}

func (s *PGStore) Close() error { return s.db.Close() }

func ctx() (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.Background(), pgTimeout)
}

func sha(s string) []byte {
	h := sha256.Sum256([]byte(s))
	return h[:]
}

func msTime(ms int64) time.Time { return time.UnixMilli(ms).UTC() }

// StartCleanup runs naaksu.cleanup() every hour.
func (s *PGStore) StartCleanup() {
	go func() {
		for {
			s.cleanup()
			time.Sleep(time.Hour)
		}
	}()
}

func (s *PGStore) cleanup() {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT naaksu.cleanup()`)
	if err != nil {
		log.Printf("cleanup: %v", err)
		return
	}
	defer rows.Close()
	var ids []string
	for rows.Next() {
		var id string
		if rows.Scan(&id) == nil {
			ids = append(ids, id)
		}
	}
	if len(ids) > 0 && s.OnBlobsExpired != nil {
		s.OnBlobsExpired(ids)
	}
}

// ---- sign-in ----

func (s *PGStore) CreateOTP(handle string, ttl time.Duration) (string, error) {
	c, cancel := ctx()
	defer cancel()
	code := randomDigits(6)
	// One statement: replaces the old code only if the resend wait is over.
	res, err := s.db.ExecContext(c, `
		INSERT INTO naaksu.otp_codes (handle, code_hash, sent_at, expires_at, attempts)
		VALUES ($1, $2, now(), now() + $3::interval, 0)
		ON CONFLICT (handle) DO UPDATE
			SET code_hash = excluded.code_hash, sent_at = excluded.sent_at,
			    expires_at = excluded.expires_at, attempts = 0
			WHERE naaksu.otp_codes.sent_at < now() - $4::interval`,
		handle, sha(code), fmt.Sprintf("%d seconds", int(ttl.Seconds())), fmt.Sprintf("%d seconds", int(otpResendWait.Seconds())))
	if err != nil {
		return "", err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return "", ErrTooSoon
	}
	return code, nil
}

func (s *PGStore) VerifyOTP(handle, code string) (bool, error) {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	var want []byte
	var live bool
	var attempts int
	err = tx.QueryRowContext(c, `SELECT code_hash, expires_at > now(), attempts FROM naaksu.otp_codes
		WHERE handle = $1 FOR UPDATE`, handle).Scan(&want, &live, &attempts)
	if errors.Is(err, sql.ErrNoRows) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	if attempts >= 5 || !live {
		return false, nil
	}
	if subtle.ConstantTimeCompare(want, sha(code)) != 1 {
		_, err = tx.ExecContext(c, `UPDATE naaksu.otp_codes SET attempts = attempts + 1 WHERE handle = $1`, handle)
		if err == nil {
			err = tx.Commit()
		}
		return false, err
	}
	if _, err = tx.ExecContext(c, `DELETE FROM naaksu.otp_codes WHERE handle = $1`, handle); err != nil {
		return false, err
	}
	return true, tx.Commit()
}

const pgUserCols = `id, coalesce(phone,''), coalesce(email,''), name, about, coalesce(photo,''),
	coalesce((extract(epoch from last_seen) * 1000)::bigint, 0)`

func scanPGUser(row *sql.Row) (*User, error) {
	u := &User{}
	err := row.Scan(&u.ID, &u.Phone, &u.Email, &u.Name, &u.About, &u.Photo, &u.LastSeen)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	return u, err
}

func (s *PGStore) UpsertUser(id Identity, name string) (*User, bool, error) {
	u, err := s.UserByIdentity(id)
	if err == nil {
		if name != "" && name != u.Name {
			c, cancel := ctx()
			defer cancel()
			if _, err := s.db.ExecContext(c, `UPDATE naaksu.users SET name = $1 WHERE id = $2`, name, u.ID); err != nil {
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
	c, cancel := ctx()
	defer cancel()
	_, err = s.db.ExecContext(c, `INSERT INTO naaksu.users (id, phone, email, name) VALUES ($1, $2, $3, $4)`,
		u.ID, phone, email, u.Name)
	var pe *pgconn.PgError
	if errors.As(err, &pe) && pe.Code == "23505" {
		// Two first sign-ins raced; the other one created the account.
		u, err = s.UserByIdentity(id)
		return u, false, err
	}
	return u, true, err
}

func (s *PGStore) CreateSession(userID string) (string, error) {
	c, cancel := ctx()
	defer cancel()
	tok := randomHex(32)
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.sessions (token_hash, user_id) VALUES ($1, $2)`, sha(tok), userID)
	return tok, err
}

func (s *PGStore) UserForToken(tok string) (*User, error) {
	c, cancel := ctx()
	defer cancel()
	// Marks the session used at most once an hour, so reads stay cheap.
	return scanPGUser(s.db.QueryRowContext(c, `
		WITH t AS (
			UPDATE naaksu.sessions SET last_used_at = now()
			WHERE token_hash = $1 AND last_used_at < now() - interval '1 hour'
		)
		SELECT `+pgUserColsU+` FROM naaksu.sessions s JOIN naaksu.users u ON u.id = s.user_id
		WHERE s.token_hash = $1`, sha(tok)))
}

const pgUserColsU = `u.id, coalesce(u.phone,''), coalesce(u.email,''), u.name, u.about, coalesce(u.photo,''),
	coalesce((extract(epoch from u.last_seen) * 1000)::bigint, 0)`

// ---- profiles ----

func (s *PGStore) UserByID(id string) (*User, error) {
	c, cancel := ctx()
	defer cancel()
	return scanPGUser(s.db.QueryRowContext(c, `SELECT `+pgUserCols+` FROM naaksu.users WHERE id = $1`, id))
}

func (s *PGStore) UserByIdentity(id Identity) (*User, error) {
	col := "phone"
	if id.Email {
		col = "email"
	}
	c, cancel := ctx()
	defer cancel()
	return scanPGUser(s.db.QueryRowContext(c, `SELECT `+pgUserCols+` FROM naaksu.users WHERE `+col+` = $1`, id.Value))
}

// UpdateProfile also marks the new photo's blob as an avatar, so it never expires.
func (s *PGStore) UpdateProfile(id, name, about, photo string) error {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	// The previous photo, if replaced, expires a day later like any attachment.
	if _, err := tx.ExecContext(c, `UPDATE naaksu.blobs SET purpose = 'attachment', expires_at = now() + interval '1 day'
		WHERE purpose = 'avatar' AND id = (SELECT photo FROM naaksu.users WHERE id = $1) AND id IS DISTINCT FROM $2`, id, photo); err != nil {
		return err
	}
	var p any
	if photo != "" {
		p = photo
		if _, err := tx.ExecContext(c, `UPDATE naaksu.blobs SET purpose = 'avatar', expires_at = NULL
			WHERE id = $1 AND owner = $2`, photo, id); err != nil {
			return err
		}
	}
	if _, err := tx.ExecContext(c, `UPDATE naaksu.users SET name = $1, about = $2, photo = $3 WHERE id = $4`,
		name, about, p, id); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *PGStore) TouchLastSeen(id string, ts int64) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `UPDATE naaksu.users SET last_seen = $1 WHERE id = $2`, msTime(ts), id)
	return err
}

// ---- store and forward ----

func (s *PGStore) QueueMessage(e *Envelope) (bool, error) {
	c, cancel := ctx()
	defer cancel()
	res, err := s.db.ExecContext(c, `
		INSERT INTO naaksu.pending_messages (recipient, id, sender, kind, body, client_ts, server_ts)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
		ON CONFLICT (recipient, id) DO NOTHING`,
		e.To, e.ID, e.From, e.Kind, e.Body, msTime(e.ClientTs), msTime(e.ServerTs))
	if err != nil {
		return false, err
	}
	if n, _ := res.RowsAffected(); n > 0 {
		return true, nil
	}
	var sender string
	var st time.Time
	err = s.db.QueryRowContext(c, `SELECT sender, server_ts FROM naaksu.pending_messages WHERE recipient = $1 AND id = $2`,
		e.To, e.ID).Scan(&sender, &st)
	if errors.Is(err, sql.ErrNoRows) {
		return false, nil // already delivered and removed: a duplicate
	}
	if err != nil {
		return false, err
	}
	if sender != e.From {
		return false, errors.New("message id collision")
	}
	e.ServerTs = st.UnixMilli()
	return false, nil
}

func (s *PGStore) PendingFor(recipient string) ([]Envelope, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT id, sender, recipient, body, kind, client_ts, server_ts
		FROM naaksu.pending_messages WHERE recipient = $1 AND expires_at > now() ORDER BY server_ts, id`, recipient)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Envelope
	for rows.Next() {
		var e Envelope
		var ct, st time.Time
		if err := rows.Scan(&e.ID, &e.From, &e.To, &e.Body, &e.Kind, &ct, &st); err != nil {
			return nil, err
		}
		e.ClientTs, e.ServerTs = ct.UnixMilli(), st.UnixMilli()
		out = append(out, e)
	}
	return out, rows.Err()
}

func (s *PGStore) DeleteDelivered(recipient string, ids []string) (map[string][]string, error) {
	out := map[string][]string{}
	if len(ids) == 0 {
		return out, nil
	}
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `DELETE FROM naaksu.pending_messages
		WHERE recipient = $1 AND id = ANY($2) RETURNING sender, id`, recipient, ids)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var sender, id string
		if err := rows.Scan(&sender, &id); err != nil {
			return nil, err
		}
		out[sender] = append(out[sender], id)
	}
	return out, rows.Err()
}

func (s *PGStore) QueueReceipt(recipient, sender, messageID, status string, ts int64) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.pending_receipts (recipient, sender, message_id, status, ts)
		VALUES ($1, $2, $3, $4, $5)`, recipient, sender, messageID, status, msTime(ts))
	return err
}

func (s *PGStore) PendingReceipts(recipient string) ([]Receipt, error) {
	c, cancel := ctx()
	defer cancel()
	rows, err := s.db.QueryContext(c, `SELECT seq, sender, message_id, status, ts FROM naaksu.pending_receipts
		WHERE recipient = $1 ORDER BY seq`, recipient)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Receipt
	for rows.Next() {
		var r Receipt
		var ts time.Time
		if err := rows.Scan(&r.Seq, &r.From, &r.ID, &r.Status, &ts); err != nil {
			return nil, err
		}
		r.Ts = ts.UnixMilli()
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PGStore) DeleteReceiptsUpTo(recipient string, seq int64) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `DELETE FROM naaksu.pending_receipts WHERE recipient = $1 AND seq <= $2`, recipient, seq)
	return err
}

// ---- encryption keys (base64 in the API, bytea in the database) ----

func pgBytes(s string) []byte {
	b, _ := base64.StdEncoding.DecodeString(s) // inputs were validated by KeyUpload.valid
	return b
}

// pgOptional is null for a value that was not given.
func pgOptional(s string) []byte {
	if s == "" {
		return nil
	}
	return pgBytes(s)
}

func pgB64(b []byte) string { return base64.StdEncoding.EncodeToString(b) }

func (s *PGStore) SaveKeys(userID string, k *KeyUpload) error {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()

	var old []byte
	err = tx.QueryRowContext(c, `SELECT identity_key FROM naaksu.identity_keys WHERE user_id = $1 FOR UPDATE`, userID).Scan(&old)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	if old != nil && pgB64(old) != k.IdentityKey {
		// New identity (reinstall): prekeys of the old one are useless.
		if _, err := tx.ExecContext(c, `DELETE FROM naaksu.one_time_prekeys WHERE user_id = $1`, userID); err != nil {
			return err
		}
	}
	if _, err := tx.ExecContext(c, `
		INSERT INTO naaksu.identity_keys (user_id, registration_id, identity_key, signed_prekey_id, signed_prekey, signed_prekey_sig, kem_key, kem_sig, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, now())
		ON CONFLICT (user_id) DO UPDATE SET registration_id = excluded.registration_id,
			identity_key = excluded.identity_key, signed_prekey_id = excluded.signed_prekey_id,
			signed_prekey = excluded.signed_prekey, signed_prekey_sig = excluded.signed_prekey_sig,
			kem_key = excluded.kem_key, kem_sig = excluded.kem_sig,
			updated_at = now()`,
		userID, k.RegistrationID, pgBytes(k.IdentityKey), k.SignedPreKey.ID, pgBytes(k.SignedPreKey.PublicKey), pgBytes(k.SignedPreKey.Signature),
		pgOptional(k.SignedPreKey.KemKey), pgOptional(k.SignedPreKey.KemSig)); err != nil {
		return err
	}
	if len(k.PreKeys) > 0 {
		ids := make([]int32, len(k.PreKeys))
		keys := make([][]byte, len(k.PreKeys))
		for i, p := range k.PreKeys {
			ids[i], keys[i] = int32(p.ID), pgBytes(p.PublicKey)
		}
		if _, err := tx.ExecContext(c, `
			INSERT INTO naaksu.one_time_prekeys (user_id, key_id, public_key)
			SELECT $1, t.id, t.key FROM unnest($2::int[], $3::bytea[]) AS t(id, key)
			ON CONFLICT (user_id, key_id) DO UPDATE SET public_key = excluded.public_key, created_at = now()`,
			userID, ids, keys); err != nil {
			return err
		}
	}
	// Keep the table bounded even if a client misbehaves.
	if _, err := tx.ExecContext(c, `DELETE FROM naaksu.one_time_prekeys WHERE user_id = $1 AND key_id NOT IN
		(SELECT key_id FROM naaksu.one_time_prekeys WHERE user_id = $1 ORDER BY key_id DESC LIMIT $2)`,
		userID, maxPreKeysStored); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *PGStore) KeyStatus(userID string) (string, int, bool, error) {
	c, cancel := ctx()
	defer cancel()
	var ik []byte
	var n int
	var kem bool
	err := s.db.QueryRowContext(c, `SELECT k.identity_key, k.kem_key is not null,
		(SELECT count(*) FROM naaksu.one_time_prekeys p WHERE p.user_id = k.user_id)
		FROM naaksu.identity_keys k WHERE k.user_id = $1`, userID).Scan(&ik, &kem, &n)
	if errors.Is(err, sql.ErrNoRows) {
		return "", 0, false, nil
	}
	if err != nil {
		return "", 0, false, err
	}
	return pgB64(ik), n, kem, nil
}

func (s *PGStore) TakeBundle(userID string) (*KeyBundle, error) {
	c, cancel := ctx()
	defer cancel()
	b := &KeyBundle{UserID: userID, DeviceID: 1}
	var ik, spk, sig, kem, kemSig []byte
	err := s.db.QueryRowContext(c, `SELECT registration_id, identity_key, signed_prekey_id, signed_prekey, signed_prekey_sig, kem_key, kem_sig
		FROM naaksu.identity_keys WHERE user_id = $1`, userID).
		Scan(&b.RegistrationID, &ik, &b.SignedPreKey.ID, &spk, &sig, &kem, &kemSig)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	b.IdentityKey, b.SignedPreKey.PublicKey, b.SignedPreKey.Signature = pgB64(ik), pgB64(spk), pgB64(sig)
	b.SignedPreKey.KemKey, b.SignedPreKey.KemSig = pgB64(kem), pgB64(kemSig)
	var p OneTimePreKey
	var pk []byte
	err = s.db.QueryRowContext(c, `SELECT key_id, public_key FROM naaksu.take_prekey($1)`, userID).Scan(&p.ID, &pk)
	switch {
	case err == nil:
		p.PublicKey = pgB64(pk)
		b.PreKey = &p
	case errors.Is(err, sql.ErrNoRows):
		// Out of one-time prekeys: X3DH still works with the signed prekey alone.
	default:
		return nil, err
	}
	return b, nil
}

// ---- attachments ----

func (s *PGStore) RecordBlob(id, owner string, size int64) error {
	c, cancel := ctx()
	defer cancel()
	_, err := s.db.ExecContext(c, `INSERT INTO naaksu.blobs (id, owner, purpose, size_bytes, expires_at)
		VALUES ($1, $2, 'attachment', $3, now() + $4::interval)`,
		id, owner, size, fmt.Sprintf("%d hours", int(blobTTL.Hours())))
	return err
}

func (s *PGStore) BlobLive(id string) (bool, error) {
	c, cancel := ctx()
	defer cancel()
	var ok bool
	err := s.db.QueryRowContext(c, `SELECT expires_at IS NULL OR expires_at > now() FROM naaksu.blobs WHERE id = $1`, id).Scan(&ok)
	if errors.Is(err, sql.ErrNoRows) {
		return false, nil
	}
	return ok, err
}

func (s *PGStore) BlobInUse(id string) bool {
	c, cancel := ctx()
	defer cancel()
	var used bool
	err := s.db.QueryRowContext(c, `SELECT EXISTS (SELECT 1 FROM naaksu.users WHERE photo = $1)
		OR EXISTS (SELECT 1 FROM naaksu.backups WHERE blob_id = $1)`, id).Scan(&used)
	return err != nil || used // on error keep the file
}

// ---- AI agent limits (shared by every server process) ----

func (s *PGStore) AllowAgent(userID string) (bool, error) {
	c, cancel := ctx()
	defer cancel()
	tx, err := s.db.BeginTx(c, nil)
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	// Serialise this user's checks so two quick requests cannot both slip in.
	if _, err := tx.ExecContext(c, `SELECT pg_advisory_xact_lock(hashtext($1))`, "agent:"+userID); err != nil {
		return false, err
	}
	var minute, day int
	if err := tx.QueryRowContext(c, `SELECT
			count(*) FILTER (WHERE at > now() - interval '1 minute'),
			count(*)
		FROM naaksu.agent_calls WHERE user_id = $1 AND at > now() - interval '1 day'`, userID).Scan(&minute, &day); err != nil {
		return false, err
	}
	if minute >= agentPerMinute || day >= agentPerDay {
		return false, nil
	}
	if _, err := tx.ExecContext(c, `INSERT INTO naaksu.agent_calls (user_id) VALUES ($1)`, userID); err != nil {
		return false, err
	}
	return true, tx.Commit()
}

// redactDSN hides the password when logging where we connect.
func redactDSN(dsn string) string {
	if at := strings.LastIndex(dsn, "@"); at > 0 {
		if i := strings.Index(dsn, "://"); i > 0 && i < at {
			return dsn[:i+3] + "***" + dsn[at:]
		}
	}
	return "(postgres)"
}
