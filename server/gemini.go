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
	"net/url"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
)

// Gemini provider for smart mode.
//
// The app speaks one conversation format (role + content blocks: text,
// tool_use, tool_result, with stop_reason on replies). This adapter turns that
// history into a Gemini generateContent request and turns Gemini's answer back
// into the same shape, so the app works unchanged with either provider.
//
// Gemini returns a thoughtSignature on some parts that must be sent back on
// the next turn; it rides along in the block as "signature", which the app
// keeps byte for byte with the rest of the block.
//
// The key comes from GEMINI_API_KEY in the server's environment.

const defaultGeminiModel = "gemini-3.5-flash-lite"

// Tried in order when the main model is overloaded.
var defaultGeminiFallbacks = []string{"gemini-flash-latest", "gemini-flash-lite-latest"}

type geminiAgent struct {
	key       string
	model     string
	fallbacks []string
	baseURL   string // overridable in tests
	http      *http.Client
	seq       atomic.Int64
}

func newGeminiAgent(key, model string) *geminiAgent {
	if model == "" {
		model = defaultGeminiModel
	}
	return &geminiAgent{key: key, model: model, fallbacks: defaultGeminiFallbacks,
		baseURL: "https://generativelanguage.googleapis.com", http: &http.Client{}}
}

// providerError carries an upstream HTTP status so the handler can map it.
type providerError struct {
	Status int
	Msg    string
}

func (e *providerError) Error() string { return fmt.Sprintf("gemini: %d %s", e.Status, e.Msg) }

// ---- request side ----

type gPart struct {
	Text             string         `json:"text,omitempty"`
	Thought          bool           `json:"thought,omitempty"`
	FunctionCall     *gFuncCall     `json:"functionCall,omitempty"`
	FunctionResponse *gFuncResponse `json:"functionResponse,omitempty"`
	ThoughtSignature string         `json:"thoughtSignature,omitempty"`
}

type gFuncCall struct {
	ID   string         `json:"id,omitempty"`
	Name string         `json:"name"`
	Args map[string]any `json:"args"`
}

type gFuncResponse struct {
	ID       string         `json:"id,omitempty"`
	Name     string         `json:"name"`
	Response map[string]any `json:"response"`
}

type gContent struct {
	Role  string  `json:"role"`
	Parts []gPart `json:"parts"`
}

// block is the app's content block; only the fields used here.
type block struct {
	Type      string          `json:"type"`
	Text      string          `json:"text"`
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Input     map[string]any  `json:"input"`
	ToolUseID string          `json:"tool_use_id"`
	Content   json.RawMessage `json:"content"`
	IsError   bool            `json:"is_error"`
	Signature string          `json:"signature"`
}

type appMessage struct {
	Role    string          `json:"role"`
	Content json.RawMessage `json:"content"`
}

func toGemini(raw json.RawMessage) ([]gContent, error) {
	var msgs []appMessage
	if err := json.Unmarshal(raw, &msgs); err != nil {
		return nil, err
	}
	names := map[string]string{} // tool_use id -> tool name
	var out []gContent
	for _, m := range msgs {
		var blocks []block
		var s string
		if json.Unmarshal(m.Content, &s) == nil {
			blocks = []block{{Type: "text", Text: s}}
		} else if err := json.Unmarshal(m.Content, &blocks); err != nil {
			return nil, err
		}
		c := gContent{Role: "user"}
		if m.Role == "assistant" {
			c.Role = "model"
		}
		for _, b := range blocks {
			switch b.Type {
			case "text":
				if b.Text != "" || b.Signature != "" {
					c.Parts = append(c.Parts, gPart{Text: b.Text, ThoughtSignature: b.Signature})
				}
			case "tool_use":
				names[b.ID] = b.Name
				args := b.Input
				if args == nil {
					args = map[string]any{}
				}
				c.Parts = append(c.Parts, gPart{FunctionCall: &gFuncCall{ID: geminiCallID(b.ID), Name: b.Name, Args: args}, ThoughtSignature: b.Signature})
			case "tool_result":
				result := toolResultText(b.Content)
				resp := map[string]any{"result": result}
				if b.IsError {
					resp = map[string]any{"error": result}
				}
				c.Parts = append(c.Parts, gPart{FunctionResponse: &gFuncResponse{ID: geminiCallID(b.ToolUseID), Name: names[b.ToolUseID], Response: resp}})
			}
		}
		if len(c.Parts) > 0 {
			out = append(out, c)
		}
	}
	return out, nil
}

// Ids we invent ("gm_N") were not Gemini's, so they are not sent back.
func geminiCallID(id string) string {
	if strings.HasPrefix(id, "gm_") {
		return ""
	}
	return id
}

func toolResultText(raw json.RawMessage) string {
	var s string
	if json.Unmarshal(raw, &s) == nil {
		return s
	}
	var blocks []block
	if json.Unmarshal(raw, &blocks) == nil {
		var sb strings.Builder
		for _, b := range blocks {
			sb.WriteString(b.Text)
		}
		return sb.String()
	}
	return string(raw)
}

func geminiTools() []map[string]any {
	var decls []map[string]any
	for _, t := range agentTools {
		d := map[string]any{"name": t.OfTool.Name, "description": t.OfTool.Description.Value}
		if props, _ := t.OfTool.InputSchema.Properties.(map[string]any); len(props) > 0 {
			schema := map[string]any{"type": "object", "properties": props}
			if len(t.OfTool.InputSchema.Required) > 0 {
				schema["required"] = t.OfTool.InputSchema.Required
			}
			d["parametersJsonSchema"] = schema
		}
		decls = append(decls, d)
	}
	return []map[string]any{{"functionDeclarations": decls}}
}

// ---- call + response side ----

func (a *geminiAgent) Step(ctx context.Context, messages json.RawMessage) (json.RawMessage, error) {
	contents, err := toGemini(messages)
	if err != nil {
		return nil, &providerError{Status: 400, Msg: "bad history: " + err.Error()}
	}
	body, _ := json.Marshal(map[string]any{
		"systemInstruction": map[string]any{"parts": []map[string]any{{"text": agentSystem}}},
		"contents":          contents,
		"tools":             geminiTools(),
		"generationConfig":  map[string]any{"maxOutputTokens": 8192},
	})
	// Gemini answers 503 when a model is overloaded. Try the chosen model
	// twice, then the fallback models, before giving up.
	tries := []string{a.model, a.model}
	for _, m := range a.fallbacks {
		if m != a.model {
			tries = append(tries, m)
		}
	}
	var lastErr error
	for i, model := range tries {
		if i > 0 {
			select {
			case <-ctx.Done():
				return nil, ctx.Err()
			case <-time.After(time.Duration(i) * 700 * time.Millisecond):
			}
		}
		out, err := a.call(ctx, model, body)
		var pe *providerError
		if err == nil || !errors.As(err, &pe) || !overloaded(pe.Status) {
			return out, err
		}
		log.Printf("agent: %s busy (%d), retrying", model, pe.Status)
		lastErr = err
	}
	return nil, lastErr
}

func overloaded(status int) bool { return status == 500 || status == 503 || status == 504 }

func (a *geminiAgent) call(ctx context.Context, model string, body []byte) (json.RawMessage, error) {
	// A stuck call counts as busy so the next model gets a turn.
	callCtx, cancel := context.WithTimeout(ctx, 60*time.Second)
	defer cancel()
	out, err := a.callOnce(callCtx, model, body)
	if err != nil && ctx.Err() == nil && errors.Is(err, context.DeadlineExceeded) {
		return nil, &providerError{Status: 504, Msg: model + " timed out"}
	}
	return out, err
}

func (a *geminiAgent) callOnce(ctx context.Context, model string, body []byte) (json.RawMessage, error) {
	endpoint := a.baseURL + "/v1beta/models/" + url.PathEscape(model) + ":generateContent"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", a.key) // header, never the URL
	resp, err := a.http.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusOK {
		var e struct {
			Error struct {
				Message string `json:"message"`
				Status  string `json:"status"`
			} `json:"error"`
		}
		json.Unmarshal(data, &e)
		status := resp.StatusCode
		// Gemini reports a bad key as 400 INVALID_ARGUMENT; treat it as auth.
		if strings.Contains(e.Error.Message, "API key") {
			status = http.StatusUnauthorized
		}
		return nil, &providerError{Status: status, Msg: e.Error.Status + " " + e.Error.Message}
	}
	return a.fromGemini(data)
}

func (a *geminiAgent) fromGemini(data []byte) (json.RawMessage, error) {
	var r struct {
		Candidates []struct {
			Content      gContent `json:"content"`
			FinishReason string   `json:"finishReason"`
		} `json:"candidates"`
		PromptFeedback struct {
			BlockReason string `json:"blockReason"`
		} `json:"promptFeedback"`
		Usage struct {
			Prompt   int64 `json:"promptTokenCount"`
			Answer   int64 `json:"candidatesTokenCount"`
			Thoughts int64 `json:"thoughtsTokenCount"` // billed as output
		} `json:"usageMetadata"`
	}
	if err := json.Unmarshal(data, &r); err != nil {
		return nil, err
	}
	usage := tokenUse{In: r.Usage.Prompt, Out: r.Usage.Answer + r.Usage.Thoughts}
	content := []map[string]any{}
	stop := "end_turn"
	if len(r.Candidates) == 0 {
		if r.PromptFeedback.BlockReason != "" {
			stop = "refusal"
		}
		return json.Marshal(map[string]any{"role": "assistant", "content": content, "stop_reason": stop, "usage": usage})
	}
	c := r.Candidates[0]
	hasCall := false
	for _, p := range c.Content.Parts {
		switch {
		case p.Thought:
			// thought summaries are not shown or sent back
		case p.FunctionCall != nil:
			hasCall = true
			id := p.FunctionCall.ID
			if id == "" {
				id = "gm_" + strconv.FormatInt(a.seq.Add(1), 10)
			}
			args := p.FunctionCall.Args
			if args == nil {
				args = map[string]any{}
			}
			b := map[string]any{"type": "tool_use", "id": id, "name": p.FunctionCall.Name, "input": args}
			if p.ThoughtSignature != "" {
				b["signature"] = p.ThoughtSignature
			}
			content = append(content, b)
		case p.Text != "" || p.ThoughtSignature != "":
			b := map[string]any{"type": "text", "text": p.Text}
			if p.ThoughtSignature != "" {
				b["signature"] = p.ThoughtSignature
			}
			content = append(content, b)
		}
	}
	switch {
	case hasCall:
		stop = "tool_use"
	case c.FinishReason == "MAX_TOKENS":
		stop = "max_tokens"
	case c.FinishReason == "SAFETY" || c.FinishReason == "PROHIBITED_CONTENT" || c.FinishReason == "BLOCKLIST" || c.FinishReason == "SPII" || c.FinishReason == "RECITATION":
		stop = "refusal"
	}
	return json.Marshal(map[string]any{"role": "assistant", "content": content, "stop_reason": stop, "usage": usage})
}
