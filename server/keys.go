package main

import (
	"crypto/mlkem"
	"database/sql"
	"encoding/base64"
	"errors"
	"net/http"
)

// Public key directory for the Signal protocol (X3DH).
//
// Each user uploads only PUBLIC keys: a long-term identity key, a signed
// prekey (rotated now and then, signed by the identity key) and a batch of
// one-time prekeys. Someone starting a chat downloads a bundle and consumes
// one one-time prekey. Private keys never leave the device, so the server
// cannot read messages. Phase 2 supports one device per account.

const (
	maxPreKeysPerUpload = 200
	maxPreKeysStored    = 500
)

type SignedPreKey struct {
	ID        int    `json:"id"`
	PublicKey string `json:"publicKey"`
	Signature string `json:"signature"`
	// The quantum-safe half (ML-KEM-768, FIPS 203), signed by the same identity
	// key. Empty for apps older than 1.0.12.
	KemKey string `json:"kemKey,omitempty"`
	KemSig string `json:"kemSig,omitempty"`
}

type OneTimePreKey struct {
	ID        int    `json:"id"`
	PublicKey string `json:"publicKey"`
}

type KeyUpload struct {
	RegistrationID int             `json:"registrationId"`
	IdentityKey    string          `json:"identityKey"`
	SignedPreKey   SignedPreKey    `json:"signedPreKey"`
	PreKeys        []OneTimePreKey `json:"preKeys"`
}

type KeyBundle struct {
	UserID         string         `json:"userId"`
	DeviceID       int            `json:"deviceId"`
	RegistrationID int            `json:"registrationId"`
	IdentityKey    string         `json:"identityKey"`
	SignedPreKey   SignedPreKey   `json:"signedPreKey"`
	PreKey         *OneTimePreKey `json:"preKey,omitempty"` // nil once the user ran out
}

func (s *Store) migrateKeys() error {
	_, err := s.db.Exec(`
CREATE TABLE IF NOT EXISTS identity_keys (
	user_id          TEXT PRIMARY KEY REFERENCES users(id),
	registration_id  INTEGER NOT NULL,
	identity_key     TEXT NOT NULL,
	signed_prekey_id INTEGER NOT NULL,
	signed_prekey    TEXT NOT NULL,
	signed_prekey_sig TEXT NOT NULL,
	updated_at       INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS one_time_prekeys (
	user_id    TEXT NOT NULL REFERENCES users(id),
	key_id     INTEGER NOT NULL,
	public_key TEXT NOT NULL,
	PRIMARY KEY (user_id, key_id)
);`)
	if err != nil {
		return err
	}
	for _, c := range []string{"kem_key", "kem_sig"} {
		var n int
		if err := s.db.QueryRow(`SELECT COUNT(*) FROM pragma_table_info('identity_keys') WHERE name=?`, c).Scan(&n); err != nil {
			return err
		}
		if n == 0 {
			if _, err := s.db.Exec(`ALTER TABLE identity_keys ADD COLUMN ` + c + ` TEXT NOT NULL DEFAULT ''`); err != nil {
				return err
			}
		}
	}
	return nil
}

// validKem reports whether k is no ML-KEM key at all, or a proper signed one.
func (k *SignedPreKey) validKem() bool {
	if k.KemKey == "" && k.KemSig == "" {
		return true
	}
	if !keyLen(k.KemSig, 64) {
		return false
	}
	b, err := base64.StdEncoding.DecodeString(k.KemKey)
	if err != nil {
		return false
	}
	_, err = mlkem.NewEncapsulationKey768(b)
	return err == nil
}

// keyLen checks that s is base64 of exactly n bytes.
func keyLen(s string, n int) bool {
	b, err := base64.StdEncoding.DecodeString(s)
	return err == nil && len(b) == n
}

func (k *KeyUpload) valid() bool {
	// Curve25519 public keys are 33 bytes (type byte 0x05 + 32), XEdDSA
	// signatures 64 bytes. Signal registration ids fit in 14 bits.
	if k.RegistrationID < 1 || k.RegistrationID > 16380 {
		return false
	}
	if !keyLen(k.IdentityKey, 33) || !keyLen(k.SignedPreKey.PublicKey, 33) || !keyLen(k.SignedPreKey.Signature, 64) {
		return false
	}
	if !k.SignedPreKey.validKem() || k.SignedPreKey.ID < 0 || len(k.PreKeys) > maxPreKeysPerUpload {
		return false
	}
	for _, p := range k.PreKeys {
		if p.ID < 1 || !keyLen(p.PublicKey, 33) {
			return false
		}
	}
	return true
}

// SaveKeys stores a user's public keys. A new identity key (reinstall)
// throws away the one-time prekeys that belonged to the old one.
func (s *Store) SaveKeys(userID string, k *KeyUpload) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()

	var old string
	err = tx.QueryRow(`SELECT identity_key FROM identity_keys WHERE user_id=?`, userID).Scan(&old)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	if old != "" && old != k.IdentityKey {
		if _, err := tx.Exec(`DELETE FROM one_time_prekeys WHERE user_id=?`, userID); err != nil {
			return err
		}
	}
	if _, err := tx.Exec(`INSERT INTO identity_keys(user_id, registration_id, identity_key, signed_prekey_id, signed_prekey, signed_prekey_sig, kem_key, kem_sig, updated_at)
		VALUES(?,?,?,?,?,?,?,?,?)
		ON CONFLICT(user_id) DO UPDATE SET registration_id=excluded.registration_id, identity_key=excluded.identity_key,
			signed_prekey_id=excluded.signed_prekey_id, signed_prekey=excluded.signed_prekey,
			signed_prekey_sig=excluded.signed_prekey_sig, kem_key=excluded.kem_key, kem_sig=excluded.kem_sig, updated_at=excluded.updated_at`,
		userID, k.RegistrationID, k.IdentityKey, k.SignedPreKey.ID, k.SignedPreKey.PublicKey, k.SignedPreKey.Signature, k.SignedPreKey.KemKey, k.SignedPreKey.KemSig, nowMs()); err != nil {
		return err
	}
	for _, p := range k.PreKeys {
		if _, err := tx.Exec(`INSERT OR REPLACE INTO one_time_prekeys(user_id, key_id, public_key) VALUES(?,?,?)`,
			userID, p.ID, p.PublicKey); err != nil {
			return err
		}
	}
	// Keep the table bounded even if a client misbehaves.
	if _, err := tx.Exec(`DELETE FROM one_time_prekeys WHERE user_id=? AND key_id NOT IN
		(SELECT key_id FROM one_time_prekeys WHERE user_id=? ORDER BY key_id DESC LIMIT ?)`,
		userID, userID, maxPreKeysStored); err != nil {
		return err
	}
	return tx.Commit()
}

// KeyStatus reports what the server holds for the user, so the app can
// re-upload after a server reset and top up one-time prekeys.
func (s *Store) KeyStatus(userID string) (identityKey string, preKeys int, kem bool, err error) {
	err = s.db.QueryRow(`SELECT identity_key, kem_key<>'' FROM identity_keys WHERE user_id=?`, userID).Scan(&identityKey, &kem)
	if errors.Is(err, sql.ErrNoRows) {
		return "", 0, false, nil
	}
	if err != nil {
		return "", 0, false, err
	}
	err = s.db.QueryRow(`SELECT COUNT(*) FROM one_time_prekeys WHERE user_id=?`, userID).Scan(&preKeys)
	return identityKey, preKeys, kem, err
}

// TakeBundle returns the user's bundle and removes the one-time prekey it
// hands out, so each prekey is used for at most one new session.
func (s *Store) TakeBundle(userID string) (*KeyBundle, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()

	b := &KeyBundle{UserID: userID, DeviceID: 1}
	err = tx.QueryRow(`SELECT registration_id, identity_key, signed_prekey_id, signed_prekey, signed_prekey_sig, kem_key, kem_sig
		FROM identity_keys WHERE user_id=?`, userID).
		Scan(&b.RegistrationID, &b.IdentityKey, &b.SignedPreKey.ID, &b.SignedPreKey.PublicKey, &b.SignedPreKey.Signature, &b.SignedPreKey.KemKey, &b.SignedPreKey.KemSig)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	var p OneTimePreKey
	err = tx.QueryRow(`DELETE FROM one_time_prekeys WHERE rowid =
		(SELECT rowid FROM one_time_prekeys WHERE user_id=? ORDER BY key_id LIMIT 1)
		RETURNING key_id, public_key`, userID).Scan(&p.ID, &p.PublicKey)
	switch {
	case err == nil:
		b.PreKey = &p
	case errors.Is(err, sql.ErrNoRows):
		// Out of one-time prekeys: X3DH still works with the signed prekey alone.
	default:
		return nil, err
	}
	return b, tx.Commit()
}

// ---- HTTP ----

func (s *Server) putKeys(w http.ResponseWriter, r *http.Request, u *User) {
	var k KeyUpload
	if err := decode(r, &k); err != nil || !k.valid() {
		writeErr(w, http.StatusBadRequest, "invalid keys")
		return
	}
	if err := s.store.SaveKeys(u.ID, &k); err != nil {
		writeErr(w, http.StatusInternalServerError, "could not save keys")
		return
	}
	_, n, _, _ := s.store.KeyStatus(u.ID)
	writeJSON(w, http.StatusOK, map[string]any{"preKeys": n})
}

func (s *Server) keyStatus(w http.ResponseWriter, r *http.Request, u *User) {
	ik, n, kem, err := s.store.KeyStatus(u.ID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"identityKey": ik, "preKeys": n, "kem": kem})
}

func (s *Server) getBundle(w http.ResponseWriter, r *http.Request, _ *User) {
	b, err := s.store.TakeBundle(r.PathValue("id"))
	if errors.Is(err, ErrNotFound) {
		writeErr(w, http.StatusNotFound, "this user has no encryption keys yet")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	writeJSON(w, http.StatusOK, b)
}
