package main

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/anthropics/anthropic-sdk-go/v2"
	"github.com/anthropics/anthropic-sdk-go/v2/option"
)

// The Naaksu AI agent ("smart mode").
//
// The agent's tools read and act on the user's chats, which exist only on the
// phone (end-to-end encrypted), so the tool loop runs in the app. The server
// is a thin proxy: it keeps the Anthropic API key, fixes the model, system
// prompt and tool list, rate-limits each user, and makes one Messages API
// call per step. The app sends the conversation and its tool results; the
// server returns Claude's reply unchanged (thinking blocks included, which
// the app passes back as-is on the next step).
//
// Credentials: the zero-argument client reads ANTHROPIC_API_KEY (or a
// profile from `ant auth login`) from the server's environment.

const agentModel = "claude-opus-5-5"

const agentSystem = `You are the assistant inside Naaksu, a private, end-to-end encrypted messaging app (like WhatsApp). You help the user with their chats: find and summarise messages, draft and send replies, start calls, make groups and post status updates.

The user usually writes in Roman Urdu (Urdu in Latin letters) or English. Reply in the language and script the user used, briefly and warmly.

How to work:
- Use the tools to look things up; never invent messages, names or numbers.
- To find a person or group, call find_contact first and use the id it returns.
- Actions (send_message, start_call, create_group, post_status, schedule_task) are shown to the user for approval before they happen. Call the tool directly; do not ask "should I?" in text first. If the user declines, accept that and do not retry the same action.
- For anything later ("remind me", "tomorrow at 5", "every morning"), use schedule_task. The user's message carries the phone's current time; work the time out from it. Use kind "reminder" to tell the user something, "task" when you should look something up or prepare something then.
- When you write a message for the user to send, write it as the user would, in their voice and language.
- Keep summaries short: who said what, what needs a reply.
- Write plain text only: no markdown (no asterisks, headings or bullet symbols). The app shows your words as they are.`

// agentTools are run by the app; the schemas here are the contract.
var agentTools = []anthropic.BetaToolUnionParam{
	agentTool("list_chats", "List the user's recent chats (people and groups) with unread counts and the last message.",
		map[string]any{"limit": map[string]any{"type": "integer", "description": "How many chats, default 15, max 50"}}),
	agentTool("find_contact", "Find people or groups by name, phone or email. Returns ids to use with other tools.",
		map[string]any{"query": map[string]any{"type": "string", "description": "Name, phone number or email (partial is fine)"}}, "query"),
	agentTool("read_messages", "Read the latest messages of one chat (decrypted on the phone). Oldest first.",
		map[string]any{
			"chat_id": map[string]any{"type": "string", "description": "Chat id from list_chats or find_contact"},
			"limit":   map[string]any{"type": "integer", "description": "How many messages, default 30, max 100"},
		}, "chat_id"),
	agentTool("search_messages", "Search all chats for messages containing some text.",
		map[string]any{"query": map[string]any{"type": "string"}}, "query"),
	agentTool("list_statuses", "List status updates from the last 24 hours.", map[string]any{}),
	agentTool("send_message", "Send a text message to a person or group. The user approves it first.",
		map[string]any{
			"chat_id": map[string]any{"type": "string"},
			"text":    map[string]any{"type": "string", "description": "The exact message to send"},
		}, "chat_id", "text"),
	agentTool("start_call", "Start a voice or video call with a person. The user approves it first.",
		map[string]any{
			"chat_id": map[string]any{"type": "string", "description": "A person's id (not a group)"},
			"video":   map[string]any{"type": "boolean"},
		}, "chat_id"),
	agentTool("create_group", "Create an encrypted group. The user approves it first.",
		map[string]any{
			"name":       map[string]any{"type": "string"},
			"member_ids": map[string]any{"type": "array", "items": map[string]any{"type": "string"}},
		}, "name", "member_ids"),
	agentTool("schedule_task", "Remind the user of something, or do a task, at a later time. The user approves it first.",
		map[string]any{
			"what":   map[string]any{"type": "string", "description": "The reminder's words, or the full instruction for the task"},
			"at":     map[string]any{"type": "string", "description": "When, in the phone's own time: YYYY-MM-DD HH:MM"},
			"repeat": map[string]any{"type": "string", "enum": []string{"none", "daily", "weekly"}},
			"kind":   map[string]any{"type": "string", "enum": []string{"reminder", "task"}},
		}, "what", "at"),
	agentTool("list_tasks", "List the reminders and tasks saved for later.", map[string]any{}),
	agentTool("cancel_task", "Remove a saved reminder or task.",
		map[string]any{"task_id": map[string]any{"type": "string", "description": "task_id from list_tasks"}}, "task_id"),
	agentTool("post_status", "Post a 24-hour text status to all contacts. The user approves it first.",
		map[string]any{"text": map[string]any{"type": "string"}}, "text"),
}

func agentTool(name, desc string, props map[string]any, required ...string) anthropic.BetaToolUnionParam {
	return anthropic.BetaToolUnionParam{OfTool: &anthropic.BetaToolParam{
		Name:        name,
		Description: anthropic.String(desc),
		InputSchema: anthropic.BetaToolInputSchemaParam{Properties: props, Required: required},
	}}
}

// AgentModel makes one model call; swapped for a fake in tests.
type AgentModel interface {
	Step(ctx context.Context, messages json.RawMessage) (json.RawMessage, error)
}

type claudeAgent struct{ client anthropic.Client }

func newClaudeAgent() *claudeAgent { return &claudeAgent{client: anthropic.NewClient()} }

func (a *claudeAgent) Step(ctx context.Context, messages json.RawMessage) (json.RawMessage, error) {
	params := anthropic.BetaMessageNewParams{
		Model:     agentModel,
		MaxTokens: 16000,
		System: []anthropic.BetaTextBlockParam{{
			Text:         agentSystem,
			CacheControl: anthropic.NewBetaCacheControlEphemeralParam(), // tools + system are the same every call
		}},
		Tools:        agentTools,
		OutputConfig: anthropic.BetaOutputConfigParam{Effort: anthropic.BetaOutputConfigEffortMedium},
		// If a safety classifier declines, let the API re-serve the request
		// on a suitable fallback model instead of failing the user.
		Fallbacks: anthropic.BetaFallbacksParamOfDefault(),
		Betas:     []anthropic.AnthropicBeta{anthropic.AnthropicBetaServerSideFallback2026_07_01},
	}
	// The conversation comes from the app as JSON (it must round-trip
	// thinking blocks byte for byte), so it is placed into the body as-is.
	resp, err := a.client.Beta.Messages.New(ctx, params, option.WithJSONSet("messages", messages))
	if err != nil {
		return nil, err
	}
	return json.RawMessage(resp.RawJSON()), nil
}

// ---- per-user limits ----

type agentLimiter struct {
	mu   sync.Mutex
	used map[string][]time.Time
}

const (
	agentPerMinute = 20
	agentPerDay    = 400
)

func (l *agentLimiter) allow(user string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.used == nil {
		l.used = map[string][]time.Time{}
	}
	now := time.Now()
	keep := l.used[user][:0]
	minute := 0
	for _, t := range l.used[user] {
		if now.Sub(t) < 24*time.Hour {
			keep = append(keep, t)
			if now.Sub(t) < time.Minute {
				minute++
			}
		}
	}
	l.used[user] = keep
	if minute >= agentPerMinute || len(keep) >= agentPerDay {
		return false
	}
	l.used[user] = append(keep, now)
	return true
}

// ---- HTTP ----

const maxAgentBody = 1 << 20

// agentInfo tells the app which AI smart mode uses, so the opt-in dialog can name it.
func (s *Server) agentInfo(w http.ResponseWriter, r *http.Request, u *User) {
	writeJSON(w, http.StatusOK, map[string]any{"enabled": s.agent != nil, "name": s.agentName, "mascot": s.mascot != nil})
}

func (s *Server) agentStep(w http.ResponseWriter, r *http.Request, u *User) {
	if s.agent == nil && len(s.paidAI) == 0 {
		writeErr(w, http.StatusServiceUnavailable, "AI agent is server par band hai")
		return
	}
	var req struct {
		Messages json.RawMessage `json:"messages"`
		Model    string          `json:"model"` // "" or "free": the free one; else a paid model's id
	}
	body, err := io.ReadAll(io.LimitReader(r.Body, maxAgentBody+1))
	if err != nil || len(body) > maxAgentBody || json.Unmarshal(body, &req) != nil || len(req.Messages) < 2 || req.Messages[0] != '[' {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if ok, err := s.store.AllowAgent(u.ID); err != nil {
		log.Printf("agent limit: %v", err)
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	} else if !ok {
		writeErr(w, http.StatusTooManyRequests, "Agent ki had poori ho gayi, thori der baad koshish karein")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 3*time.Minute)
	defer cancel()
	out, err := s.runAgent(ctx, u.ID, req.Model, req.Messages)
	var pay *payError
	if errors.As(err, &pay) {
		writeErr(w, http.StatusPaymentRequired, pay.msg)
		return
	}
	if err != nil {
		// Upstream HTTP status, from either provider (0 = network or other).
		status := 0
		var apiErr *anthropic.Error
		var pErr *providerError
		switch {
		case errors.As(err, &apiErr):
			status = apiErr.StatusCode
		case errors.As(err, &pErr):
			status = pErr.Status
		}
		switch {
		case status == 401 || status == 403:
			log.Printf("agent: credentials rejected: %v", err)
			writeErr(w, http.StatusServiceUnavailable, "AI agent ki API key server par set nahi")
		case status != 0 && strings.Contains(strings.ToLower(err.Error()), "credit balance"):
			log.Printf("agent: out of credits: %v", err)
			writeErr(w, http.StatusServiceUnavailable, "Smart mode abhi band hai: server ke AI account mein credits khatam hain. Private mode istemal karein.")
		case status == 500 || status == 503 || status == 504 || status == 529:
			log.Printf("agent: upstream busy: %v", err)
			writeErr(w, http.StatusServiceUnavailable, "AI par is waqt bohat load hai, thori der baad dobara koshish karein")
		case status == 429:
			log.Printf("agent: rate limited: %v", err)
			writeErr(w, http.StatusTooManyRequests, "AI abhi masroof hai, thori der baad koshish karein")
		case status == 400:
			log.Printf("agent: bad request: %v", err)
			writeErr(w, http.StatusBadRequest, "AI ne request qabool nahi ki")
		default:
			log.Printf("agent: %v", err)
			writeErr(w, http.StatusBadGateway, "AI se raabta nahi ho saka")
		}
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}
