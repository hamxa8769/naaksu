package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"strings"
	"syscall"
	"time"

	"github.com/coder/websocket"
)

type Server struct {
	store      DB
	hub        *Hub
	blobs      *BlobStore
	mail       *Mailer
	agent      AgentModel
	agentName  string                                   // shown to users before they opt in, e.g. "Google Gemini"
	mascot     *mascotAI                                // the mascot's voice conversation (Gemini), nil when off
	paidAI     map[string]func(model string) AgentModel // paid models by id, for those with a key
	payLocks   userLocks
	limits     *abuseLimits
	adminEmail string       // where abuse reports are mailed (optional)
	review     *reviewLogin // store reviewers' fixed-code account (REVIEW_LOGIN), or nil
	updates    updates      // in-app updates: latest.json and installers
	dev        bool         // dev mode: OTP code is returned in the API response instead of sent by SMS
	admin      *adminAuth   // the admin dashboard (ADMIN_PASSWORD), nil when off
}

func main() {
	addr := flag.String("addr", ":8080", "listen address")
	dbPath := flag.String("db", "chat.db", "SQLite database path")
	dev := flag.Bool("dev", true, "dev mode: return OTP codes in API responses (no SMS)")
	blobDir := flag.String("blobs", "blobs", "directory for encrypted attachments (when Supabase Storage is not set)")
	updateDir := flag.String("updates", "updates", "directory with latest.json and the app installers for in-app updates")
	bucket := flag.String("bucket", "naaksu-blobs", "private Supabase Storage bucket for attachments")
	agentOn := flag.Bool("agent", true, "enable the AI agent proxy")
	provider := flag.String("agent-provider", "auto", "auto (Gemini if GEMINI_API_KEY is set, else Claude), claude or gemini")
	gemModel := flag.String("gemini-model", defaultGeminiModel, "Gemini model for the agent")
	adminEmail := flag.String("admin-email", "", "email address that receives abuse reports (needs SMTP)")
	mail := &Mailer{}
	flag.StringVar(&mail.Host, "smtp-host", "", "SMTP server for email sign-in codes")
	flag.StringVar(&mail.Port, "smtp-port", "587", "SMTP port")
	flag.StringVar(&mail.User, "smtp-user", "", "SMTP user")
	flag.StringVar(&mail.From, "smtp-from", "", "sender address for sign-in emails")
	flag.Parse()
	// An explicit -db or -blobs wins over the environment, so a local test run
	// on a machine with production secrets cannot touch production by accident.
	localDB, localBlobs := false, false
	flag.Visit(func(f *flag.Flag) {
		localDB = localDB || f.Name == "db"
		localBlobs = localBlobs || f.Name == "blobs"
	})

	// Secrets come from the environment, never flags (flags show up in process lists):
	//   DATABASE_URL          Postgres / Supabase; without it (or with an explicit -db), SQLite is used
	//   SUPABASE_URL          https://<project>.supabase.co, for attachments in Storage
	//   SUPABASE_SERVICE_KEY  service_role key (server only); without these, -blobs folder is used
	var store DB
	if dsn := os.Getenv("DATABASE_URL"); dsn != "" && !localDB {
		pg, err := OpenPGStore(dsn)
		if err != nil {
			log.Fatalf("open database: %v", err)
		}
		log.Printf("database: postgres %s", redactDSN(dsn))
		store = pg
	} else {
		sq, err := OpenStore(*dbPath)
		if err != nil {
			log.Fatalf("open store: %v", err)
		}
		log.Printf("database: sqlite %s", *dbPath)
		store = sq
	}
	defer store.Close()

	var blobs *BlobStore
	if u, k := os.Getenv("SUPABASE_URL"), os.Getenv("SUPABASE_SERVICE_KEY"); u != "" && k != "" && !localBlobs {
		blobs = NewSupabaseBlobStore(u, k, *bucket)
		log.Printf("attachments: Supabase Storage bucket %q", *bucket)
	} else {
		var err error
		if blobs, err = NewBlobStore(*blobDir, store.BlobInUse); err != nil {
			log.Fatalf("blob store: %v", err)
		}
		log.Printf("attachments: folder %s", *blobDir)
	}
	if pg, ok := store.(*PGStore); ok {
		pg.OnBlobsExpired = func(ids []string) {
			if err := blobs.backend.Delete(ids); err != nil {
				log.Printf("delete expired blobs: %v", err)
			}
		}
		pg.StartCleanup()
	}
	mail.Pass = os.Getenv("SMTP_PASS") // secrets via environment, not flags
	s := &Server{store: store, hub: NewHub(store), blobs: blobs, mail: mail, dev: *dev, adminEmail: *adminEmail, updates: updates{dir: *updateDir}}
	if *dev && os.Getenv("NAAKSU_TEST_LIMITS") == "1" {
		// Local test runs sign up dozens of accounts from one address.
		s.limits = looseLimits()
		log.Printf("test limits: sign-in limits are loose (dev only)")
	}
	if *agentOn {
		// GEMINI_API_KEY in the environment selects Gemini unless -agent-provider says otherwise.
		gemKey := os.Getenv("GEMINI_API_KEY")
		p := *provider
		if p == "auto" {
			p = "claude"
			if gemKey != "" {
				p = "gemini"
			}
		}
		switch p {
		case "gemini":
			if gemKey == "" {
				log.Fatal("-agent-provider gemini needs GEMINI_API_KEY in the environment")
			}
			s.agent = newGeminiAgent(gemKey, *gemModel)
			s.agentName = "Google Gemini"
			log.Printf("agent: Gemini (%s)", s.agent.(*geminiAgent).model)
		case "claude":
			s.agent = newClaudeAgent()
			s.agentName = "Anthropic Claude"
			log.Printf("agent: Claude (%s)", agentModel)
		default:
			log.Fatalf("unknown -agent-provider %q (auto, claude, gemini)", p)
		}
	}
	if *agentOn {
		s.paidAI = paidModels()
	}
	if p := os.Getenv("ADMIN_PASSWORD"); p != "" {
		if s.admin = newAdminAuth(p); s.admin != nil {
			log.Printf("admin: dashboard on at /admin")
		}
	}
	if k := os.Getenv("GEMINI_API_KEY"); k != "" {
		s.mascot = newMascotAI(k)
		log.Printf("mascot: voice conversation on (Gemini)")
	}
	if s.review = parseReviewLogin(os.Getenv("REVIEW_LOGIN")); s.review != nil {
		log.Printf("review login: ON for %s (turn off after the store review)", s.review.handle)
	}
	// FCM_CREDENTIALS_FILE: Firebase service-account JSON (push notifications).
	if path := os.Getenv("FCM_CREDENTIALS_FILE"); path != "" {
		if p, err := newFCMPusherFromFile(path); err != nil {
			log.Printf("push: OFF, could not load %s: %v", path, err)
		} else {
			s.hub.notify = newNotifier(store, p)
			log.Printf("push: Firebase project %s", p.project)
		}
	} else {
		log.Printf("push: off (set FCM_CREDENTIALS_FILE to enable)")
	}
	if s.dev {
		log.Println("DEV MODE: OTP codes are returned in responses. Never run like this in production.")
	}

	srv := &http.Server{Addr: *addr, Handler: s.routes(), ReadHeaderTimeout: 10 * time.Second, IdleTimeout: 2 * time.Minute}
	go func() {
		log.Printf("listening on %s", *addr)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatal(err)
		}
	}()

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, os.Interrupt, syscall.SIGTERM)
	<-sig
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	srv.Shutdown(ctx)
}

func (s *Server) routes() http.Handler {
	if s.limits == nil {
		s.limits = newAbuseLimits()
	}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/server/proof", s.proveServer)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok")) })
	mux.HandleFunc("GET /privacy", servePage("privacy.html"))
	mux.HandleFunc("GET /terms", servePage("terms.html"))
	mux.HandleFunc("GET /delete-account", servePage("delete-account.html"))
	mux.HandleFunc("GET /support", servePage("support.html"))
	mux.HandleFunc("GET /v1/app/version", s.updates.version)
	mux.HandleFunc("GET /downloads/{name}", s.updates.download)
	mux.HandleFunc("GET /v1/auth/methods", s.signInMethods)
	mux.HandleFunc("POST /v1/auth/request-otp", s.requestOTP)
	mux.HandleFunc("POST /v1/auth/verify", s.verifyOTP)
	mux.HandleFunc("POST /v1/auth/pin", s.pinLogin)
	mux.HandleFunc("POST /v1/auth/pin/reset", s.pinReset)
	mux.HandleFunc("GET /v1/privacy", s.authed(s.getPrivacy))
	mux.HandleFunc("PUT /v1/privacy", s.authed(s.putPrivacy))
	mux.HandleFunc("PUT /v1/privacy/lastseen", s.authed(s.putLastSeenRule))
	mux.HandleFunc("POST /v1/mascot/talk", s.authed(s.mascotTalk))
	mux.HandleFunc("POST /v1/support", s.authed(s.postSupport))
	mux.HandleFunc("GET /v1/ai/account", s.authed(s.aiAccount))
	s.routesForAdmin(mux)
	mux.HandleFunc("PUT /v1/contacts", s.authed(s.putContacts))
	mux.HandleFunc("PUT /v1/pin", s.authed(s.putPIN))
	mux.HandleFunc("PUT /v1/me/handle", s.authed(s.putHandle))
	mux.HandleFunc("DELETE /v1/pin", s.authed(s.deletePIN))
	mux.HandleFunc("GET /v1/me", s.authed(s.me))
	mux.HandleFunc("PUT /v1/me", s.authed(s.putMe))
	mux.HandleFunc("DELETE /v1/me", s.authed(s.deleteMe))
	mux.HandleFunc("PUT /v1/push", s.authed(s.putPushToken))
	mux.HandleFunc("DELETE /v1/push", s.authed(s.deletePushToken))
	mux.HandleFunc("GET /v1/calls/ringing", s.authed(s.getRinging))
	mux.HandleFunc("POST /v1/calls/{id}/decline", s.authed(s.declineCall))
	mux.HandleFunc("PUT /v1/backup", s.authed(s.putBackup))
	mux.HandleFunc("GET /v1/backup", s.authed(s.getBackup))
	mux.HandleFunc("GET /v1/backup/info", s.authed(s.backupInfo))
	mux.HandleFunc("DELETE /v1/backup", s.authed(s.deleteBackup))
	mux.HandleFunc("POST /v1/reports", s.authed(s.postReport))
	mux.HandleFunc("GET /v1/blocks", s.authed(s.listBlocks))
	mux.HandleFunc("PUT /v1/blocks/{id}", s.authed(s.putBlock))
	mux.HandleFunc("DELETE /v1/blocks/{id}", s.authed(s.deleteBlock))
	mux.HandleFunc("GET /v1/users/lookup", s.authed(s.lookup))
	mux.HandleFunc("GET /v1/username", s.authed(s.getUsername))
	mux.HandleFunc("PUT /v1/username", s.authed(s.putUsername))
	mux.HandleFunc("GET /v1/users/{id}", s.authed(s.userByID))
	mux.HandleFunc("PUT /v1/keys", s.authed(s.putKeys))
	mux.HandleFunc("GET /v1/keys", s.authed(s.keyStatus))
	mux.HandleFunc("GET /v1/keys/{id}", s.authed(s.getBundle))
	mux.HandleFunc("POST /v1/blobs", s.authed(s.putBlob))
	mux.HandleFunc("GET /v1/blobs/{id}", s.authed(s.getBlob))
	mux.HandleFunc("POST /v1/agent/step", s.authed(s.agentStep))
	mux.HandleFunc("GET /v1/agent/info", s.authed(s.agentInfo))
	mux.HandleFunc("GET /v1/ws", s.ws)
	return cors(mux)
}

// cors allows the Flutter web build to call the API. Auth is a bearer token
// (no cookies), so a wildcard origin does not expose sessions.
func cors(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(v)
}

func writeErr(w http.ResponseWriter, code int, msg string) {
	writeJSON(w, code, map[string]string{"error": msg})
}

var phoneRe = regexp.MustCompile(`^\+[1-9][0-9]{7,14}$`)

// normalizePhone turns "+92 300-1234567" into "+923001234567" (E.164).
func normalizePhone(p string) (string, bool) {
	var b strings.Builder
	for i, r := range strings.TrimSpace(p) {
		switch {
		case r >= '0' && r <= '9':
			b.WriteRune(r)
		case r == '+' && i == 0:
			b.WriteRune(r)
		case r == ' ' || r == '-' || r == '(' || r == ')':
		default:
			return "", false
		}
	}
	out := b.String()
	return out, phoneRe.MatchString(out)
}

func decode(r *http.Request, v any) error {
	r.Body = http.MaxBytesReader(nil, r.Body, 16*1024)
	return json.NewDecoder(r.Body).Decode(v)
}

type ctxKey struct{}

func bearer(r *http.Request) string {
	h := r.Header.Get("Authorization")
	if t, ok := strings.CutPrefix(h, "Bearer "); ok {
		return t
	}
	return ""
}

func (s *Server) authed(next func(http.ResponseWriter, *http.Request, *User)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		u, err := s.store.UserForToken(bearer(r))
		if err != nil {
			writeErr(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		if s.store.IsBanned(u.ID) {
			writeErr(w, http.StatusForbidden, "Yeh account band kar diya gaya hai")
			return
		}
		next(w, r, u)
	}
}

func (s *Server) me(w http.ResponseWriter, r *http.Request, u *User) { writeJSON(w, http.StatusOK, u) }

func (s *Server) userByID(w http.ResponseWriter, r *http.Request, me *User) {
	u, err := s.store.UserByID(r.PathValue("id"))
	if err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	writeJSON(w, http.StatusOK, viewOf(s.store, me.ID, u))
}

func (s *Server) ws(w http.ResponseWriter, r *http.Request) {
	// Browsers cannot set headers on a WebSocket, so the token may also come
	// as a query parameter. Use TLS (wss://) in production.
	tok := bearer(r)
	if tok == "" {
		tok = r.URL.Query().Get("token")
	}
	u, err := s.store.UserForToken(tok)
	if err != nil {
		writeErr(w, http.StatusUnauthorized, "unauthorized")
		return
	}
	if s.store.IsBanned(u.ID) {
		writeErr(w, http.StatusForbidden, "Yeh account band kar diya gaya hai")
		return
	}
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{InsecureSkipVerify: true})
	if err != nil {
		return
	}
	// quiet=1: the phone woke up in the background to fetch its messages
	// (to show them in a notification). It is not "online" for others.
	s.hub.Serve(r.Context(), conn, u, r.URL.Query().Get("quiet") == "1")
}
