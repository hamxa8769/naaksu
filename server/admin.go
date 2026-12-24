package main

import (
	"crypto/sha256"
	"crypto/subtle"
	_ "embed"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"
)

// The admin dashboard (/admin): accounts, reports, support chats people sent,
// bans, and the server's settings. Turned on by ADMIN_PASSWORD in the
// server's environment; off without it.
//
// It cannot show anyone's messages: they are end-to-end encrypted on the
// phones and deleted from the server once delivered. What people choose to
// share (a report, or "send this chat to support") is what admins can read.

//go:embed admin/index.html
var adminPage []byte

type adminAuth struct {
	pass   [32]byte // sha256 of ADMIN_PASSWORD
	mu     sync.Mutex
	tokens map[string]time.Time // token -> expiry
	fails  map[string][]time.Time
}

func newAdminAuth(password string) *adminAuth {
	if len(password) < 10 {
		log.Printf("admin: ADMIN_PASSWORD must be at least 10 characters; the dashboard stays off")
		return nil
	}
	return &adminAuth{pass: sha256.Sum256([]byte(password)), tokens: map[string]time.Time{}, fails: map[string][]time.Time{}}
}

const adminSession = 12 * time.Hour

func (a *adminAuth) login(ip, password string) (string, bool) {
	a.mu.Lock()
	defer a.mu.Unlock()
	now := time.Now()
	recent := a.fails[ip][:0]
	for _, t := range a.fails[ip] {
		if now.Sub(t) < 15*time.Minute {
			recent = append(recent, t)
		}
	}
	a.fails[ip] = recent
	if len(recent) >= 5 {
		return "", false // too many tries: wait
	}
	sum := sha256.Sum256([]byte(password))
	if subtle.ConstantTimeCompare(sum[:], a.pass[:]) != 1 {
		a.fails[ip] = append(recent, now)
		return "", false
	}
	tok := randomHex(32)
	a.tokens[tok] = now.Add(adminSession)
	return tok, true
}

func (a *adminAuth) valid(tok string) bool {
	if tok == "" {
		return false
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	exp, ok := a.tokens[tok]
	if ok && time.Now().After(exp) {
		delete(a.tokens, tok)
		return false
	}
	return ok
}

func (s *Server) adminOnly(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if s.admin == nil || !s.admin.valid(bearer(r)) {
			writeErr(w, http.StatusUnauthorized, "admin login needed")
			return
		}
		next(w, r)
	}
}

func (s *Server) routesForAdmin(mux *http.ServeMux) {
	mux.HandleFunc("GET /admin", func(w http.ResponseWriter, r *http.Request) {
		if s.admin == nil {
			http.Error(w, "The admin dashboard is off. Set ADMIN_PASSWORD on the server.", http.StatusNotFound)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Content-Security-Policy", "default-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; img-src 'self' data: blob:")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Cache-Control", "no-store")
		w.Write(adminPage)
	})
	mux.HandleFunc("POST /v1/admin/login", s.adminLogin)
	mux.HandleFunc("GET /v1/admin/stats", s.adminOnly(s.adminStats))
	mux.HandleFunc("GET /v1/admin/users", s.adminOnly(s.adminUsers))
	mux.HandleFunc("GET /v1/admin/users/{id}", s.adminOnly(s.adminUser))
	mux.HandleFunc("POST /v1/admin/users/{id}/ban", s.adminOnly(s.adminBan))
	mux.HandleFunc("DELETE /v1/admin/users/{id}", s.adminOnly(s.adminDeleteUser))
	mux.HandleFunc("GET /v1/admin/reports", s.adminOnly(s.adminReports))
	mux.HandleFunc("POST /v1/admin/reports/{id}", s.adminOnly(s.adminReportStatus))
	mux.HandleFunc("GET /v1/admin/support", s.adminOnly(s.adminSupport))
	mux.HandleFunc("GET /v1/admin/settings", s.adminOnly(s.adminSettings))
	mux.HandleFunc("GET /v1/admin/ai", s.adminOnly(s.adminAI))
	mux.HandleFunc("PUT /v1/admin/ai", s.adminOnly(s.adminSetAI))
	mux.HandleFunc("POST /v1/admin/users/{id}/credits", s.adminOnly(s.adminCredits))
}

func (s *Server) adminLogin(w http.ResponseWriter, r *http.Request) {
	if s.admin == nil {
		writeErr(w, http.StatusNotFound, "admin dashboard is off")
		return
	}
	var req struct {
		Password string `json:"password"`
	}
	if err := decode(r, &req); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	tok, ok := s.admin.login(clientIP(r), req.Password)
	if !ok {
		log.Printf("admin: failed login from %s", clientIP(r))
		writeErr(w, http.StatusUnauthorized, "wrong password, or too many tries (wait 15 minutes)")
		return
	}
	log.Printf("admin: login from %s", clientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"token": tok, "expiresIn": int(adminSession.Seconds())})
}

func (s *Server) adminStats(w http.ResponseWriter, r *http.Request) {
	st, err := s.store.AdminStats()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"stats": st, "onlineNow": s.hub.onlineCount()})
}

func intParam(r *http.Request, name string, def, max int) int {
	n, err := strconv.Atoi(r.URL.Query().Get(name))
	if err != nil || n < 0 {
		return def
	}
	if n > max {
		return max
	}
	return n
}

func (s *Server) adminUsers(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query().Get("q")
	if len(q) > 100 {
		q = q[:100]
	}
	users, total, err := s.store.AdminUsers(q, intParam(r, "limit", 50, 200), intParam(r, "offset", 0, 1<<30))
	if err != nil {
		log.Printf("admin users: %v", err)
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if users == nil {
		users = []AdminUser{}
	}
	for i := range users {
		users[i].LastSeen = s.lastSeenNow(users[i].ID, users[i].LastSeen)
	}
	writeJSON(w, http.StatusOK, map[string]any{"users": users, "total": total})
}

// lastSeenNow is -1 for someone connected right now.
func (s *Server) lastSeenNow(id string, last int64) int64 {
	if s.hub.online(id) {
		return -1
	}
	return last
}

func (s *Server) adminUser(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	u, err := s.store.UserByID(id)
	if err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	reports, _ := s.store.ReportsAbout(id)
	support, _ := s.store.SupportList(id, 50)
	if reports == nil {
		reports = []Report{}
	}
	if support == nil {
		support = []SupportRow{}
	}
	bal, _ := s.store.Credits(id)
	ledger, _ := s.store.Ledger(id, 30)
	u.LastSeen = s.lastSeenNow(id, u.LastSeen)
	writeJSON(w, http.StatusOK, map[string]any{
		"user": u, "banned": s.store.IsBanned(id), "reports": reports, "support": support, "devices": s.hub.deviceCount(id),
		"credits": float64(bal) / microPerCredit, "ledger": ledger,
	})
}

func (s *Server) adminBan(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	var req struct {
		On     bool   `json:"on"`
		Reason string `json:"reason"`
	}
	if err := decode(r, &req); err != nil || len(req.Reason) > 300 {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if _, err := s.store.UserByID(id); err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	if err := s.store.SetBan(id, req.On, req.Reason); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if req.On {
		s.hub.kick(id) // off the network at once
	}
	log.Printf("admin: ban %s = %v", id, req.On)
	writeJSON(w, http.StatusOK, map[string]bool{"banned": req.On})
}

func (s *Server) adminDeleteUser(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	s.hub.kick(id)
	backup, _ := s.store.Backup(id) // read before the account goes
	photo, err := s.store.DeleteUser(id)
	if err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	s.dropBlob(photo)
	if backup != nil {
		s.dropBlob(backup.BlobID)
	}
	s.store.SetBan(id, false, "")
	log.Printf("admin: deleted account %s", id)
	writeJSON(w, http.StatusOK, map[string]bool{"deleted": true})
}

func (s *Server) adminReports(w http.ResponseWriter, r *http.Request) {
	rows, err := s.store.AllReports(intParam(r, "limit", 100, 500))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if rows == nil {
		rows = []ReportRow{}
	}
	writeJSON(w, http.StatusOK, map[string]any{"reports": rows})
}

var reportStatuses = map[string]bool{"open": true, "reviewed": true, "actioned": true, "dismissed": true}

func (s *Server) adminReportStatus(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	var req struct {
		Status string `json:"status"`
	}
	if err != nil || decode(r, &req) != nil || !reportStatuses[req.Status] {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if err := s.store.SetReportStatus(id, req.Status); err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": req.Status})
}

func (s *Server) adminSupport(w http.ResponseWriter, r *http.Request) {
	rows, err := s.store.SupportList("", intParam(r, "limit", 100, 500))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if rows == nil {
		rows = []SupportRow{}
	}
	writeJSON(w, http.StatusOK, map[string]any{"support": rows})
}

func (s *Server) adminSettings(w http.ResponseWriter, r *http.Request) {
	info, _ := s.updates.read()
	db := "sqlite"
	if _, ok := s.store.(*PGStore); ok {
		db = "postgres"
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"database":    db,
		"devMode":     s.dev,
		"agent":       s.agentName,
		"agentOn":     s.agent != nil,
		"mascotVoice": s.mascot != nil,
		"push":        s.hub.notify != nil,
		"email":       s.mail.configured(),
		"reportsMail": s.adminEmail,
		"latestApp":   info,
		"reviewLogin": s.review != nil,
		"limits": map[string]int{
			"agentPerMinute": agentPerMinute,
			"agentPerDay":    agentPerDay,
		},
		"serverTime": time.Now().UTC().Format(time.RFC3339),
		"host":       hostname(),
	})
}

func hostname() string {
	h, _ := os.Hostname()
	return h
}

// ---- support: a user sends part of a chat to support, by choice ----

const maxSupportMessages = 50

type supportMessage struct {
	From string `json:"from"` // display name, as the sender's phone has it
	Me   bool   `json:"me"`
	Kind string `json:"kind"`
	Text string `json:"text"`
	Ts   int64  `json:"ts"`
}

// postSupport: POST /v1/support. The app shows the person exactly what is
// sent before they agree.
func (s *Server) postSupport(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Note     string           `json:"note"`
		Messages []supportMessage `json:"messages"`
	}
	body, err := io.ReadAll(io.LimitReader(r.Body, 256<<10+1))
	if err != nil || len(body) > 256<<10 || json.Unmarshal(body, &req) != nil ||
		len(req.Note) > 1000 || len(req.Messages) > maxSupportMessages || (req.Note == "" && len(req.Messages) == 0) {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	for _, m := range req.Messages {
		if len(m.Text) > 4000 || len(m.From) > 80 || len(m.Kind) > 20 {
			writeErr(w, http.StatusBadRequest, "bad request")
			return
		}
	}
	msgs, _ := json.Marshal(req.Messages)
	if err := s.store.SaveSupport(u.ID, strings.TrimSpace(req.Note), msgs); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"sent": true})
}

// ---- hub helpers ----

func (h *Hub) onlineCount() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	n := 0
	for _, set := range h.conns {
		if h.shown(set) > 0 {
			n++
		}
	}
	return n
}

func (h *Hub) deviceCount(userID string) int {
	h.mu.Lock()
	defer h.mu.Unlock()
	return len(h.conns[userID])
}

// kick closes every connection of userID (banned or deleted).
func (h *Hub) kick(userID string) {
	h.mu.Lock()
	var cs []*client
	for c := range h.conns[userID] {
		cs = append(cs, c)
	}
	h.mu.Unlock()
	for _, c := range cs {
		c.conn.Close(websocket.StatusPolicyViolation, "account closed")
	}
}
