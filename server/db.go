package main

import "time"

// DB is everything the server keeps. Two implementations:
//   - Store   (store.go): SQLite file, for development and tests.
//   - PGStore (store_pg.go): Postgres / Supabase, for production. Its schema
//     is supabase/migrations/*.sql, applied once in Supabase.
type DB interface {
	// sign-in
	CreateOTP(handle string, ttl time.Duration) (string, error)
	VerifyOTP(handle, code string) (bool, error)
	UpsertUser(id Identity, name string) (*User, bool, error)
	CreateSession(userID string) (string, error)
	UserForToken(tok string) (*User, error)

	// profiles
	UserByID(id string) (*User, error)
	UserByIdentity(id Identity) (*User, error)
	UpdateProfile(id, name, about, photo string) error
	TouchLastSeen(id string, ts int64) error

	// store and forward
	QueueMessage(e *Envelope) (bool, error)
	PendingFor(recipient string) ([]Envelope, error)
	DeleteDelivered(recipient string, ids []string) (map[string][]string, error)
	QueueReceipt(recipient, sender, messageID, status string, ts int64) error
	PendingReceipts(recipient string) ([]Receipt, error)
	DeleteReceiptsUpTo(recipient string, seq int64) error

	// encryption keys
	SaveKeys(userID string, k *KeyUpload) error
	KeyStatus(userID string) (string, int, error)
	TakeBundle(userID string) (*KeyBundle, error)

	// attachments: record an upload; check one may still be served;
	// say whether a blob is someone's profile photo (kept forever).
	RecordBlob(id, owner string, size int64) error
	BlobLive(id string) (bool, error)
	PhotoInUse(id string) bool

	// AI agent rate limit (per user, per minute and per day)
	AllowAgent(userID string) (bool, error)

	Close() error
}

var (
	_ DB = (*Store)(nil)
	_ DB = (*PGStore)(nil)
)
