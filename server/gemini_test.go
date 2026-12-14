package main

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestGeminiAgentRoundTrip(t *testing.T) {
	var got map[string]any
	var gotKey, gotPath string
	reply := `{"candidates":[{"content":{"role":"model","parts":[
		{"text":"thinking...","thought":true},
		{"text":"Dekhta hoon."},
		{"functionCall":{"name":"find_contact","args":{"query":"Bob"}},"thoughtSignature":"SIG1"}
	]},"finishReason":"STOP"}]}`
	up := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotKey, gotPath = r.Header.Get("x-goog-api-key"), r.URL.String()
		b, _ := io.ReadAll(r.Body)
		json.Unmarshal(b, &got)
		w.Write([]byte(reply))
	}))
	defer up.Close()

	a := newGeminiAgent("k-123", "gemini-test")
	a.baseURL = up.URL
	hist := `[{"role":"user","content":[{"type":"text","text":"Bob ko salam bhejo"}]}]`
	out, err := a.Step(context.Background(), json.RawMessage(hist))
	if err != nil {
		t.Fatal(err)
	}
	if gotKey != "k-123" || strings.Contains(gotPath, "k-123") || gotPath != "/v1beta/models/gemini-test:generateContent" {
		t.Fatalf("key/path: %q %q", gotKey, gotPath)
	}
	if got["systemInstruction"] == nil || got["tools"] == nil {
		t.Fatalf("missing system or tools: %v", got)
	}
	decls := got["tools"].([]any)[0].(map[string]any)["functionDeclarations"].([]any)
	if len(decls) != len(agentTools) {
		t.Fatalf("tools: %d", len(decls))
	}
	for _, d := range decls {
		d := d.(map[string]any)
		if d["name"] == "list_statuses" && d["parametersJsonSchema"] != nil {
			t.Fatal("empty schema should be omitted")
		}
	}

	var resp struct {
		Content    []map[string]any `json:"content"`
		StopReason string           `json:"stop_reason"`
	}
	json.Unmarshal(out, &resp)
	if resp.StopReason != "tool_use" || len(resp.Content) != 2 {
		t.Fatalf("reply: %s", out)
	}
	call := resp.Content[1]
	if call["type"] != "tool_use" || call["name"] != "find_contact" || call["signature"] != "SIG1" || call["id"] == "" {
		t.Fatalf("call: %v", call)
	}

	// Next step: the app sends the reply back plus a tool result.
	next, _ := json.Marshal([]any{
		json.RawMessage(hist),
		map[string]any{"role": "assistant", "content": resp.Content},
		map[string]any{"role": "user", "content": []any{map[string]any{"type": "tool_result", "tool_use_id": call["id"], "content": `[{"id":"b1","name":"Bob"}]`}}},
	})
	// flatten: hist is itself an array
	var flat []any
	var parts []json.RawMessage
	json.Unmarshal(next, &parts)
	var first []any
	json.Unmarshal(parts[0], &first)
	flat = append(flat, first...)
	for _, p := range parts[1:] {
		flat = append(flat, p)
	}
	nb, _ := json.Marshal(flat)
	reply = `{"candidates":[{"content":{"role":"model","parts":[{"text":"Bhej diya."}]},"finishReason":"STOP"}]}`
	out, err = a.Step(context.Background(), nb)
	if err != nil {
		t.Fatal(err)
	}
	contents := got["contents"].([]any)
	if len(contents) != 3 {
		t.Fatalf("contents: %v", contents)
	}
	model := contents[1].(map[string]any)
	mp := model["parts"].([]any)
	fc := mp[1].(map[string]any)
	if model["role"] != "model" || fc["thoughtSignature"] != "SIG1" || fc["functionCall"].(map[string]any)["id"] != nil {
		t.Fatalf("model turn: %v", model)
	}
	fr := contents[2].(map[string]any)["parts"].([]any)[0].(map[string]any)["functionResponse"].(map[string]any)
	if fr["name"] != "find_contact" || fr["response"].(map[string]any)["result"] == nil {
		t.Fatalf("function response: %v", fr)
	}
	json.Unmarshal(out, &resp)
	if resp.StopReason != "end_turn" || resp.Content[0]["text"] != "Bhej diya." {
		t.Fatalf("final: %s", out)
	}
}

func TestGeminiErrors(t *testing.T) {
	cases := []struct {
		code   int
		body   string
		status int
	}{
		{400, `{"error":{"message":"API key not valid. Please pass a valid API key.","status":"INVALID_ARGUMENT"}}`, 401},
		{429, `{"error":{"message":"Quota exceeded","status":"RESOURCE_EXHAUSTED"}}`, 429},
	}
	for _, c := range cases {
		up := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(c.code)
			w.Write([]byte(c.body))
		}))
		a := newGeminiAgent("k", "")
		a.baseURL = up.URL
		_, err := a.Step(context.Background(), json.RawMessage(`[{"role":"user","content":"hi"}]`))
		up.Close()
		var pe *providerError
		if !errors.As(err, &pe) || pe.Status != c.status {
			t.Fatalf("%d: got %v", c.code, err)
		}
	}
	// Safety block -> refusal
	a := newGeminiAgent("k", "")
	out, _ := a.fromGemini([]byte(`{"candidates":[{"content":{"parts":[]},"finishReason":"SAFETY"}]}`))
	if !strings.Contains(string(out), `"stop_reason":"refusal"`) {
		t.Fatal(string(out))
	}
}
func TestGeminiFallsBackWhenBusy(t *testing.T) {
	var seen []string
	up := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		seen = append(seen, r.URL.Path)
		if strings.Contains(r.URL.Path, "busy-model") {
			w.WriteHeader(503)
			w.Write([]byte(`{"error":{"message":"high demand","status":"UNAVAILABLE"}}`))
			return
		}
		w.Write([]byte(`{"candidates":[{"content":{"parts":[{"text":"ok"}]},"finishReason":"STOP"}]}`))
	}))
	defer up.Close()
	a := newGeminiAgent("k", "busy-model")
	a.fallbacks = []string{"spare-model"}
	a.baseURL = up.URL
	out, err := a.Step(context.Background(), json.RawMessage(`[{"role":"user","content":"hi"}]`))
	if err != nil || !strings.Contains(string(out), `"text":"ok"`) {
		t.Fatalf("%s %v", out, err)
	}
	if len(seen) != 3 || !strings.Contains(seen[2], "spare-model") {
		t.Fatalf("calls: %v", seen)
	}
}
