package main

import (
	"encoding/json"
	"time"
)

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
	RevokeSessions(userID string) error // logs out every device, and stops its push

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
	KeyStatus(userID string) (identityKey string, preKeys int, kem bool, err error)
	TakeBundle(userID string) (*KeyBundle, error)

	// attachments: record an upload; check one may still be served;
	// say whether a blob is a profile photo or a backup (kept past 30 days).
	RecordBlob(id, owner string, size int64) error
	BlobLive(id string) (bool, error)
	BlobInUse(id string) bool

	// AI agent rate limit (per user, per minute and per day)
	AllowAgent(userID string) (bool, error)

	// account deletion: removes the user and everything tied to them;
	// returns the profile photo blob id (if any) so its file can go too.
	DeleteUser(id string) (photo string, err error)

	// blocking
	SetBlocked(blocker, blocked string, on bool) error
	IsBlocked(blocker, blocked string) bool
	BlockedBy(blocker string) ([]string, error)  // whom I blocked
	BlockersOf(blocked string) ([]string, error) // who blocked me

	// push notification device tokens (one row per device)
	SavePushToken(userID, token, platform string) error
	DeletePushToken(token string)
	PushTokens(userID string) ([]string, error)

	// encrypted chat backup: one opaque file per account
	SetBackup(userID, blobID string, size int64) (oldBlob string, err error)
	Backup(userID string) (*BackupInfo, error) // ErrNotFound if none
	DeleteBackup(userID string) (oldBlob string, err error)

	// privacy settings, "My contacts", and the two-step PIN
	Privacy(userID string) (Privacy, error)
	SetPrivacy(userID string, p Privacy) error
	SetContacts(owner string, ids []string) error
	HasContact(owner, contact string) bool

	// usernames (username.go)
	Username(userID string) (Username, error) // empty if none
	UserByUsername(name string) (id, key string, err error)
	SetUsername(userID string, n Username) error // empty name removes it; ErrTaken if in use
	LastSeenRule(owner, viewer string) string    // "show", "hide" or ""

	// Paying for the AI agent (credits.go)
	Setting(key string) (string, error) // ErrNotFound if unset
	SetSetting(key, value string) error
	Credits(userID string) (int64, error)
	AddCredits(userID string, delta, cost int64, kind, note string) error
	Ledger(userID string, limit int) ([]LedgerRow, error)
	CreditTotals() (CreditTotals, error)
	TakeFree(userID string, limit int) (bool, error)
	ReturnFree(userID string) error
	FreeUsed(userID string) (int, error)

	// Admin dashboard
	AdminUsers(q string, limit, offset int) ([]AdminUser, int, error)
	AdminStats() (AdminStats, error)
	SetBan(userID string, on bool, reason string) error
	IsBanned(userID string) bool
	AllReports(limit int) ([]ReportRow, error)
	SetReportStatus(id int64, status string) error
	SaveSupport(userID, note string, messages json.RawMessage) error
	SupportList(userID string, limit int) ([]SupportRow, error)
	SetLastSeenRule(owner, viewer, mode string) error
	PINState(userID string) (PIN, error)
	SavePIN(userID string, p PIN) error
	SetIdentity(userID string, id Identity) error // change number or email; ErrTaken if in use

	// abuse reports (reviewed by the operator)
	SaveReport(r *Report) error
	ReportsAbout(userID string) ([]Report, error)

	Close() error
}

var (
	_ DB = (*Store)(nil)
	_ DB = (*PGStore)(nil)
)
