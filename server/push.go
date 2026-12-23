package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"time"

	"golang.org/x/oauth2"
	"golang.org/x/oauth2/google"
)

// Push notifications wake a phone when a message or call arrives while the app
// is closed. They never contain the message or the caller: they only say "Naya
// message" or "there is a call"; the app then connects and finds out.
//
// Firebase Cloud Messaging (HTTP v1 API) is used. Credentials: a Firebase
// service-account JSON file, path in FCM_CREDENTIALS_FILE.

type pushKind int

const (
	pushMessage pushKind = iota
	pushCall             // ring
	pushCallEnd          // stop ringing
)

// Pusher delivers one wake-up notification to one device token.
type Pusher interface {
	Push(ctx context.Context, token string, kind pushKind) error
}

// errTokenGone means the device uninstalled the app or the token expired.
var errTokenGone = errors.New("push token no longer valid")

type fcmPusher struct {
	project string
	tokens  oauth2.TokenSource
	http    *http.Client
	baseURL string // overridable in tests
}

func newFCMPusherFromFile(path string) (*fcmPusher, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var meta struct {
		ProjectID string `json:"project_id"`
	}
	if err := json.Unmarshal(raw, &meta); err != nil || meta.ProjectID == "" {
		return nil, errors.New("FCM credentials: not a service-account JSON with project_id")
	}
	creds, err := google.CredentialsFromJSON(context.Background(), raw, "https://www.googleapis.com/auth/firebase.messaging")
	if err != nil {
		return nil, err
	}
	return &fcmPusher{project: meta.ProjectID, tokens: creds.TokenSource,
		http: &http.Client{Timeout: 15 * time.Second}, baseURL: "https://fcm.googleapis.com"}, nil
}

func (p *fcmPusher) Push(ctx context.Context, token string, kind pushKind) error {
	tok, err := p.tokens.Token()
	if err != nil {
		return fmt.Errorf("fcm auth: %w", err)
	}
	body, _ := json.Marshal(map[string]any{"message": fcmMessage(token, kind)})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		p.baseURL+"/v1/projects/"+p.project+"/messages:send", bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+tok.AccessToken)
	req.Header.Set("Content-Type", "application/json")
	resp, err := p.http.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusOK {
		return nil
	}
	msg, _ := io.ReadAll(io.LimitReader(resp.Body, 2048))
	// 404 UNREGISTERED / 400 INVALID_ARGUMENT on the token: drop it.
	if resp.StatusCode == http.StatusNotFound || bytes.Contains(msg, []byte("UNREGISTERED")) ||
		(resp.StatusCode == http.StatusBadRequest && bytes.Contains(msg, []byte("registration token"))) {
		return errTokenGone
	}
	return fmt.Errorf("fcm: %d %s", resp.StatusCode, bytes.TrimSpace(msg))
}

// fcmMessage builds the notification. Calls reach Android as data only, so the
// app can ring with its own call screen; iPhone gets a plain alert.
func fcmMessage(token string, kind pushKind) map[string]any {
	switch kind {
	case pushCall:
		return map[string]any{
			"token":   token,
			"data":    map[string]string{"type": "call"},
			"android": map[string]any{"priority": "high", "ttl": "45s"},
			"apns": map[string]any{
				"headers": map[string]string{"apns-priority": "10", "apns-push-type": "alert"},
				"payload": map[string]any{"aps": map[string]any{
					"alert": map[string]string{"title": "Naaksu", "body": "Incoming call · Call aa rahi hai"},
					"sound": "default",
				}},
			},
		}
	case pushCallEnd:
		return map[string]any{
			"token":   token,
			"data":    map[string]string{"type": "call_end"},
			"android": map[string]any{"priority": "high", "ttl": "86400s"},
			"apns": map[string]any{
				"headers": map[string]string{"apns-priority": "5", "apns-push-type": "background"},
				"payload": map[string]any{"aps": map[string]any{"content-available": 1}},
			},
		}
	}
	// Android: data only. The app wakes up, fetches and decrypts the
	// messages itself and shows "Ali: salam"; the push says nothing more.
	// iPhone cannot do that without a notification extension yet, so it
	// gets a plain alert.
	return map[string]any{
		"token": token,
		"data":  map[string]string{"type": "message"},
		"android": map[string]any{
			"priority":     "high",
			"collapse_key": "naaksu",
			"ttl":          "86400s",
		},
		"apns": map[string]any{
			"headers": map[string]string{"apns-priority": "10", "apns-push-type": "alert", "apns-collapse-id": "naaksu-messages"},
			"payload": map[string]any{"aps": map[string]any{
				"alert": map[string]string{"title": "Naaksu", "body": "New message · Naya message"},
				"sound": "default",
			}},
		},
	}
}

// ---- wiring ----

// notifier sends wake-ups to all of a user's devices, at most one burst per
// user every few seconds (a chat of 20 quick messages is one notification).
type notifier struct {
	store  DB
	pusher Pusher
	limit  *limiter
}

func newNotifier(store DB, p Pusher) *notifier {
	return &notifier{store: store, pusher: p, limit: newLimiter(window{1, 8 * time.Second})}
}

// wake is called when a message is queued for a user who is offline.
func (n *notifier) wake(userID string) {
	if n == nil || n.pusher == nil || !n.limit.allow(userID) {
		return
	}
	n.send(userID, pushMessage)
}

// ring sends a call push at once; callBook has its own limits.
func (n *notifier) ring(userID string, kind pushKind) {
	if n != nil && n.pusher != nil {
		n.send(userID, kind)
	}
}

func (n *notifier) send(userID string, kind pushKind) {
	go func() {
		tokens, err := n.store.PushTokens(userID)
		if err != nil {
			log.Printf("push tokens: %v", err)
			return
		}
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		for _, t := range tokens {
			switch err := n.pusher.Push(ctx, t, kind); {
			case errors.Is(err, errTokenGone):
				log.Printf("push: removed a device token Firebase no longer accepts")
				n.store.DeletePushToken(t)
			case err != nil:
				log.Printf("push: %v", err)
			}
		}
	}()
}

// ---- HTTP: the app registers its device token after sign-in ----

func (s *Server) putPushToken(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Token    string `json:"token"`
		Platform string `json:"platform"`
	}
	if err := decode(r, &req); err != nil || len(req.Token) < 20 || len(req.Token) > 4096 {
		writeErr(w, http.StatusBadRequest, "bad token")
		return
	}
	if req.Platform != "android" && req.Platform != "ios" && req.Platform != "web" {
		req.Platform = "android"
	}
	if err := s.store.SavePushToken(u.ID, req.Token, req.Platform); err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) deletePushToken(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Token string `json:"token"`
	}
	if err := decode(r, &req); err != nil || req.Token == "" {
		writeErr(w, http.StatusBadRequest, "bad token")
		return
	}
	s.store.DeletePushToken(req.Token)
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
