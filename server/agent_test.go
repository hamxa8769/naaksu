package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/anthropics/anthropic-sdk-go/v2"
	"github.com/anthropics/anthropic-sdk-go/v2/option"
)

// The real proxy against a fake Anthropic endpoint: checks what is sent.
func TestClaudeAgentRequestShape(t *testing.T) {
	var got map[string]any
	var beta string
	fake := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		json.Unmarshal(b, &got)
		beta = r.Header.Get("anthropic-beta")
		w.Header().Set("Content-Type", "application/json")
		io.WriteString(w, `{"id":"msg_1","type":"message","role":"assistant","model":"claude-opus-5-5",
			"content":[{"type":"thinking","thinking":"","signature":"sig"},{"type":"text","text":"Salam!"}],
			"stop_reason":"end_turn","usage":{"input_tokens":10,"output_tokens":2}}`)
	}))
	defer fake.Close()

	a := &claudeAgent{client: anthropic.NewClient(option.WithBaseURL(fake.URL), option.WithAPIKey("test"))}
	msgs := json.RawMessage(`[{"role":"user","content":[{"type":"text","text":"Ali ko salam bhejo"}]}]`)
	out, err := a.Step(context.Background(), msgs)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(out), `"signature":"sig"`) || !strings.Contains(string(out), "Salam!") {
		t.Fatalf("response not passed through: %s", out)
	}
	if got["model"] != agentModel {
		t.Fatalf("model %v", got["model"])
	}
	m, _ := json.Marshal(got["messages"])
	if string(m) != `[{"content":[{"text":"Ali ko salam bhejo","type":"text"}],"role":"user"}]` {
		t.Fatalf("messages changed: %s", m)
	}
	if tools, _ := got["tools"].([]any); len(tools) != len(agentTools) {
		t.Fatalf("tools: %v", got["tools"])
	}
	if got["fallbacks"] != "default" || !strings.Contains(beta, "server-side-fallback-2026-07-01") {
		t.Fatalf("fallbacks %v beta %q", got["fallbacks"], beta)
	}
	if _, ok := got["thinking"]; ok {
		t.Fatal("thinking must be left unset on this model")
	}
}

type fakeAgent struct{ calls int }

func (f *fakeAgent) Step(ctx context.Context, m json.RawMessage) (json.RawMessage, error) {
	f.calls++
	return json.RawMessage(`{"role":"assistant","content":[{"type":"text","text":"ok"}],"stop_reason":"end_turn"}`), nil
}

func TestAgentEndpoint(t *testing.T) {
	store := testDB(t)
	fa := &fakeAgent{}
	s := &Server{store: store, hub: NewHub(store), dev: true, agent: fa}
	srv := httptest.NewServer(s.routes())
	defer srv.Close()
	alice := login(t, srv.URL, "+923001111111", "Alice")

	body := map[string]any{"messages": []any{map[string]any{"role": "user", "content": "hi"}}}
	if code := doJSON(t, "POST", srv.URL+"/v1/agent/step", "", body, nil); code != 401 {
		t.Fatalf("no token: %d", code)
	}
	if code := doJSON(t, "POST", srv.URL+"/v1/agent/step", alice.Token, map[string]any{"messages": "x"}, nil); code != 400 {
		t.Fatalf("bad body: %d", code)
	}
	var out map[string]any
	if code := doJSON(t, "POST", srv.URL+"/v1/agent/step", alice.Token, body, &out); code != 200 || out["stop_reason"] != "end_turn" {
		t.Fatalf("step: %d %v", code, out)
	}
	for i := 1; i < agentPerMinute; i++ {
		doJSON(t, "POST", srv.URL+"/v1/agent/step", alice.Token, body, nil)
	}
	if code := doJSON(t, "POST", srv.URL+"/v1/agent/step", alice.Token, body, nil); code != 429 {
		t.Fatalf("rate limit: %d", code)
	}
	if fa.calls != agentPerMinute {
		t.Fatalf("calls %d", fa.calls)
	}
}
