package main

import (
	"context"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"os"
	"regexp"
	"strings"
	"sync"
)

// Paying for the AI agent.
//
// Everyone gets some free questions a day on the server's own model. Paid
// models (Gemini, Grok, Qwen) draw on the person's credit balance: each call
// costs what the provider charges for its tokens, plus the admin's markup.
// Prices and markup are typed in by the admin; nothing is assumed here, so a
// paid model stays off until it has a price and its provider has a key.
//
// Money is counted in micro-dollars (1 USD = 1,000,000). The app and the
// dashboard show credits: 1 credit = 1,000 micro-dollars = $0.001.
//
// Buying credits needs a payment provider and is not part of this; for now
// the admin adds them.

const (
	microPerCredit   = 1000
	defaultFreeDaily = 30
	freeModelID      = "free"
)

// AIModel is one paid model. Prices are micro-dollars per million tokens.
type AIModel struct {
	ID       string `json:"id"`       // "gemini", "grok" or "qwen"
	Label    string `json:"label"`    // shown to users
	Model    string `json:"model"`    // the provider's model name
	InPrice  int64  `json:"inPrice"`  // per 1M input tokens
	OutPrice int64  `json:"outPrice"` // per 1M output tokens
	Markup   int64  `json:"markup"`   // percent on top of the cost
	Enabled  bool   `json:"enabled"`
}

type AIConfig struct {
	FreePerDay int       `json:"freePerDay"`
	Models     []AIModel `json:"models"`
}

// Who really runs each model; users are told before their chats go there.
var aiProviders = map[string]string{"gemini": "Google", "grok": "xAI", "qwen": "Alibaba Cloud"}

func defaultAIConfig() AIConfig {
	return AIConfig{FreePerDay: defaultFreeDaily, Models: []AIModel{
		{ID: "gemini", Label: "Gemini", Markup: 30},
		{ID: "grok", Label: "Grok", Markup: 30},
		{ID: "qwen", Label: "Qwen", Markup: 30},
	}}
}

type LedgerRow struct {
	Delta int64  `json:"delta"` // micro-dollars: + added, - used
	Cost  int64  `json:"cost"`  // what the provider charged us, for uses
	Kind  string `json:"kind"`  // "grant" or "use"
	Note  string `json:"note"`
	At    int64  `json:"at"`
}

type CreditTotals struct {
	Granted int64 `json:"granted"`
	Charged int64 `json:"charged"`
	Cost    int64 `json:"cost"`
}

var modelNameRe = regexp.MustCompile(`^[A-Za-z0-9._:/-]{1,100}$`)

func (s *Server) aiConfig() (AIConfig, error) {
	cfg := defaultAIConfig()
	raw, err := s.store.Setting("ai_config")
	if errors.Is(err, ErrNotFound) {
		return cfg, nil
	}
	if err != nil {
		return cfg, err
	}
	var saved AIConfig
	if err := json.Unmarshal([]byte(raw), &saved); err != nil {
		return cfg, err
	}
	cfg.FreePerDay = saved.FreePerDay
	for i := range cfg.Models {
		for _, m := range saved.Models {
			if m.ID == cfg.Models[i].ID {
				cfg.Models[i] = m
			}
		}
	}
	return cfg, nil
}

// checkAIConfig returns why a config cannot be saved, or "".
func (s *Server) checkAIConfig(c AIConfig) string {
	if c.FreePerDay < 0 || c.FreePerDay > agentPerDay {
		return "free questions a day must be 0 to 400"
	}
	seen := map[string]bool{}
	for _, m := range c.Models {
		if aiProviders[m.ID] == "" || seen[m.ID] {
			return "unknown or repeated model"
		}
		seen[m.ID] = true
		if len(m.Label) > 40 || m.InPrice < 0 || m.OutPrice < 0 || m.InPrice > 1e9 || m.OutPrice > 1e9 || m.Markup < 0 || m.Markup > 1000 {
			return m.ID + ": a value is out of range"
		}
		if !m.Enabled {
			continue
		}
		switch {
		case s.paidAI[m.ID] == nil:
			return m.ID + ": its API key is not set on the server"
		case strings.TrimSpace(m.Label) == "" || !modelNameRe.MatchString(m.Model):
			return m.ID + ": needs a label and the provider's model name"
		case m.InPrice == 0 || m.OutPrice == 0:
			return m.ID + ": needs both prices before it can be turned on"
		}
	}
	return ""
}

type tokenUse struct {
	In  int64 `json:"input_tokens"`
	Out int64 `json:"output_tokens"`
}

// price: what a call cost us, and what the user pays. Rounded up.
func (m AIModel) price(u tokenUse) (cost, charge int64) {
	raw := u.In*m.InPrice + u.Out*m.OutPrice // millionths of a micro-dollar
	cost = (raw + 999_999) / 1_000_000
	charge = (cost*(100+m.Markup) + 99) / 100
	return cost, charge
}

// userLocks runs one paid call at a time per person, so two at once cannot
// both spend the same last credits. (The server is a single process.)
type userLocks struct {
	mu sync.Mutex
	m  map[string]*userLock
}

type userLock struct {
	sync.Mutex
	users int
}

func (l *userLocks) lock(id string) (unlock func()) {
	l.mu.Lock()
	if l.m == nil {
		l.m = map[string]*userLock{}
	}
	u := l.m[id]
	if u == nil {
		u = &userLock{}
		l.m[id] = u
	}
	u.users++
	l.mu.Unlock()
	u.Lock()
	return func() {
		u.Unlock()
		l.mu.Lock()
		if u.users--; u.users == 0 {
			delete(l.m, id)
		}
		l.mu.Unlock()
	}
}

// payError is shown to the user as it is (402).
type payError struct{ msg string }

func (e *payError) Error() string { return e.msg }

var (
	errFreeUsed  = &payError{"Aaj ke muft sawal khatam ho gaye. Kal dobara milenge, ya credits se koi aur model chunein."}
	errNoCredits = &payError{"Aap ke credits khatam ho gaye hain. Muft model chunein ya credits barhwayein."}
	errModelOff  = &payError{"Yeh AI model abhi band hai. Koi aur model chunein."}
)

// newQuestion: is the last message something the user typed? The later steps
// of the same question only carry tool results and are not counted again.
func newQuestion(messages json.RawMessage) bool {
	var ms []appMessage
	if json.Unmarshal(messages, &ms) != nil || len(ms) == 0 {
		return true
	}
	var blocks []block
	if json.Unmarshal(ms[len(ms)-1].Content, &blocks) != nil {
		return true
	}
	for _, b := range blocks {
		if b.Type != "tool_result" {
			return true
		}
	}
	return len(blocks) == 0
}

// runAgent makes one call on the chosen model and settles for it.
func (s *Server) runAgent(ctx context.Context, userID, modelID string, messages json.RawMessage) (json.RawMessage, error) {
	cfg, err := s.aiConfig()
	if err != nil {
		return nil, err
	}
	if modelID == "" || modelID == freeModelID {
		if s.agent == nil {
			return nil, errModelOff
		}
		counted := newQuestion(messages)
		if counted {
			if ok, err := s.store.TakeFree(userID, cfg.FreePerDay); err != nil {
				return nil, err
			} else if !ok {
				return nil, errFreeUsed
			}
		}
		out, err := s.agent.Step(ctx, messages)
		if err != nil && counted {
			s.store.ReturnFree(userID) // no answer: it does not count
		}
		return out, err
	}

	var m *AIModel
	for i := range cfg.Models {
		if cfg.Models[i].ID == modelID && cfg.Models[i].Enabled {
			m = &cfg.Models[i]
		}
	}
	if m == nil || s.paidAI[modelID] == nil {
		return nil, errModelOff
	}
	defer s.payLocks.lock(userID)()
	bal, err := s.store.Credits(userID)
	if err != nil {
		return nil, err
	}
	if bal <= 0 {
		return nil, errNoCredits
	}
	out, err := s.paidAI[modelID](m.Model).Step(ctx, messages)
	if err != nil {
		return nil, err
	}
	var r struct {
		Usage tokenUse `json:"usage"`
	}
	json.Unmarshal(out, &r)
	if r.Usage.In+r.Usage.Out == 0 {
		log.Printf("credits: %s gave no token counts, call not charged", modelID)
		return out, nil
	}
	cost, charge := m.price(r.Usage)
	// The answer exists and must be paid for even if the balance dips just
	// below zero; the next call is refused until it is topped up.
	if err := s.store.AddCredits(userID, -charge, cost, "use", m.Label); err != nil {
		log.Printf("credits: could not charge %s: %v", userID, err)
	}
	return out, nil
}

// aiAccount: GET /v1/ai/account. What the person has, and what they can choose.
func (s *Server) aiAccount(w http.ResponseWriter, r *http.Request, u *User) {
	cfg, err := s.aiConfig()
	bal, err2 := s.store.Credits(u.ID)
	used, err3 := s.store.FreeUsed(u.ID)
	rows, err4 := s.store.Ledger(u.ID, 30)
	if err := errors.Join(err, err2, err3, err4); err != nil {
		log.Printf("ai account: %v", err)
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	models := []map[string]any{}
	if s.agent != nil {
		models = append(models, map[string]any{"id": freeModelID, "label": s.agentName, "provider": s.agentName, "free": true})
	}
	for _, m := range cfg.Models {
		if m.Enabled && s.paidAI[m.ID] != nil {
			// Per 1,000 tokens (about 750 words), as the user pays it.
			_, in := m.price(tokenUse{In: 1_000_000})
			_, out := m.price(tokenUse{Out: 1_000_000})
			models = append(models, map[string]any{"id": m.ID, "label": m.Label, "provider": aiProviders[m.ID], "free": false,
				"inPer1k": float64(in) / 1000 / microPerCredit, "outPer1k": float64(out) / 1000 / microPerCredit})
		}
	}
	hist := []map[string]any{}
	for _, l := range rows { // our own cost is not the user's business
		hist = append(hist, map[string]any{"credits": float64(l.Delta) / microPerCredit, "kind": l.Kind, "note": l.Note, "at": l.At})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"credits": float64(bal) / microPerCredit, "freePerDay": cfg.FreePerDay, "freeLeft": max(0, cfg.FreePerDay-used),
		"models": models, "history": hist,
	})
}

// ---- admin ----

func (s *Server) adminAI(w http.ResponseWriter, r *http.Request) {
	cfg, err := s.aiConfig()
	totals, err2 := s.store.CreditTotals()
	if err := errors.Join(err, err2); err != nil {
		log.Printf("admin ai: %v", err)
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	keys := map[string]bool{}
	for id := range aiProviders {
		keys[id] = s.paidAI[id] != nil
	}
	writeJSON(w, http.StatusOK, map[string]any{"config": cfg, "keys": keys, "totals": totals, "freeModel": s.agentName})
}

func (s *Server) adminSetAI(w http.ResponseWriter, r *http.Request) {
	var cfg AIConfig
	if err := decode(r, &cfg); err != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if why := s.checkAIConfig(cfg); why != "" {
		writeErr(w, http.StatusBadRequest, why)
		return
	}
	raw, _ := json.Marshal(cfg)
	if err := s.store.SetSetting("ai_config", string(raw)); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	log.Printf("admin: AI prices and limits changed")
	writeJSON(w, http.StatusOK, cfg)
}

// adminCredits adds (or with a minus, takes back) credits.
func (s *Server) adminCredits(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	var req struct {
		Credits int64  `json:"credits"`
		Note    string `json:"note"`
	}
	if err := decode(r, &req); err != nil || req.Credits == 0 || req.Credits > 10_000_000 || req.Credits < -10_000_000 || len(req.Note) > 200 {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if _, err := s.store.UserByID(id); err != nil {
		writeErr(w, http.StatusNotFound, "not found")
		return
	}
	if err := s.store.AddCredits(id, req.Credits*microPerCredit, 0, "grant", strings.TrimSpace(req.Note)); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	log.Printf("admin: %d credits to %s", req.Credits, id)
	bal, _ := s.store.Credits(id)
	writeJSON(w, http.StatusOK, map[string]any{"credits": float64(bal) / microPerCredit})
}

// paidModels: the providers whose key is in the server's environment.
func paidModels() map[string]func(string) AgentModel {
	out := map[string]func(string) AgentModel{}
	gem := os.Getenv("GEMINI_PAID_API_KEY") // a billed project; else the usual key
	if gem == "" {
		gem = os.Getenv("GEMINI_API_KEY")
	}
	if gem != "" {
		out["gemini"] = func(model string) AgentModel {
			a := newGeminiAgent(gem, model)
			a.fallbacks = nil // the price is for this model only
			return a
		}
	}
	if k := os.Getenv("XAI_API_KEY"); k != "" {
		out["grok"] = func(model string) AgentModel { return newChatAgent(xaiBaseURL, k, model) }
	}
	if k := os.Getenv("DASHSCOPE_API_KEY"); k != "" {
		out["qwen"] = func(model string) AgentModel { return newChatAgent(qwenBaseURL, k, model) }
	}
	return out
}
