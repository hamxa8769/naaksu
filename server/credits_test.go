package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"
)

type stepFunc func(context.Context, json.RawMessage) (json.RawMessage, error)

func (f stepFunc) Step(c context.Context, m json.RawMessage) (json.RawMessage, error) { return f(c, m) }

func reply(in, out int) stepFunc {
	return func(context.Context, json.RawMessage) (json.RawMessage, error) {
		return json.Marshal(map[string]any{"role": "assistant", "content": []any{}, "stop_reason": "end_turn", "usage": map[string]int{"input_tokens": in, "output_tokens": out}})
	}
}

func TestPriceRoundsUp(t *testing.T) {
	m := AIModel{InPrice: 1_000_000, OutPrice: 5_000_000, Markup: 30}
	if cost, charge := m.price(tokenUse{In: 1000, Out: 200}); cost != 2000 || charge != 2600 {
		t.Fatalf("%d %d", cost, charge)
	}
	if cost, charge := (AIModel{InPrice: 100_000, OutPrice: 1, Markup: 0}).price(tokenUse{In: 1}); cost != 1 || charge != 1 {
		t.Fatalf("a tiny call must not be free: %d %d", cost, charge)
	}
}

func TestFreeQuestionsAndCredits(t *testing.T) {
	ts, srv := newTestServerFull(t)
	alice := login(t, ts.URL, "+923005550051", "Alice")
	srv.agent, srv.agentName = reply(10, 10), "Google Gemini"
	srv.paidAI = map[string]func(string) AgentModel{"grok": func(string) AgentModel { return reply(1000, 200) }}
	srv.admin = newAdminAuth("correct horse battery")
	adm, _ := srv.admin.login("test", "correct horse battery")

	question := []any{map[string]any{"role": "user", "content": []any{map[string]any{"type": "text", "text": "salam"}}}}
	followUp := append(append([]any{}, question...), map[string]any{"role": "assistant", "content": []any{}},
		map[string]any{"role": "user", "content": []any{map[string]any{"type": "tool_result", "tool_use_id": "x", "content": "{}"}}})
	ask := func(model string, msgs []any) int {
		return doJSON(t, "POST", ts.URL+"/v1/agent/step", alice.Token, map[string]any{"messages": msgs, "model": model}, nil)
	}
	put := func(cfg AIConfig) int { return doJSON(t, "PUT", ts.URL+"/v1/admin/ai", adm, cfg, nil) }

	// The admin cannot turn on a model without a price or without a key.
	grok := AIModel{ID: "grok", Label: "Grok", Model: "grok-x", InPrice: 1_000_000, OutPrice: 5_000_000, Markup: 30, Enabled: true}
	noPrice := grok
	noPrice.OutPrice = 0
	if put(AIConfig{Models: []AIModel{noPrice}}) != 400 || put(AIConfig{Models: []AIModel{{ID: "qwen", Label: "Q", Model: "q", InPrice: 1, OutPrice: 1, Enabled: true}}}) != 400 {
		t.Fatal("a model without a price or a key was turned on")
	}
	if ask("grok", question) != 402 {
		t.Fatal("a model that is off was used")
	}
	if code := put(AIConfig{FreePerDay: 2, Models: []AIModel{grok}}); code != 200 {
		t.Fatalf("save: %d", code)
	}

	// Two free questions; steps of the same question are not counted.
	for i, want := range []int{200, 200, 402} {
		if code := ask("", question); code != want {
			t.Fatalf("free question %d: %d", i, code)
		}
		if i < 2 && ask("", followUp) != 200 {
			t.Fatal("a follow-up step was refused")
		}
	}

	// Paid: nothing without credits, then the exact charge.
	if ask("grok", question) != 402 {
		t.Fatal("used a paid model with no credits")
	}
	if code := doJSON(t, "POST", ts.URL+"/v1/admin/users/"+alice.User.ID+"/credits", adm, map[string]any{"credits": 5, "note": "gift"}, nil); code != 200 {
		t.Fatalf("grant: %d", code)
	}
	if doJSON(t, "POST", ts.URL+"/v1/admin/users/"+alice.User.ID+"/credits", alice.Token, map[string]any{"credits": 5}, nil) != 401 {
		t.Fatal("a user gave themselves credits")
	}
	// 5 credits; each call is 2.6. Four at once: two fit (the second dips just below zero).
	var wg sync.WaitGroup
	var mu sync.Mutex
	codes := map[int]int{}
	for i := 0; i < 4; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			c := ask("grok", question)
			mu.Lock()
			codes[c]++
			mu.Unlock()
		}()
	}
	wg.Wait()
	if codes[200] != 2 || codes[402] != 2 {
		t.Fatalf("calls at once: %v", codes)
	}
	var acc struct {
		Credits  float64
		FreeLeft int
		Models   []map[string]any
		History  []map[string]any
	}
	doJSON(t, "GET", ts.URL+"/v1/ai/account", alice.Token, nil, &acc)
	if acc.Credits < -0.21 || acc.Credits > -0.19 || acc.FreeLeft != 0 || len(acc.Models) != 2 || len(acc.History) != 3 {
		t.Fatalf("account: %+v", acc)
	}
	if _, leaked := acc.History[0]["cost"]; leaked {
		t.Fatal("users see our cost")
	}
	tot, _ := srv.store.CreditTotals()
	if tot.Granted != 5000 || tot.Charged != 5200 || tot.Cost != 4000 {
		t.Fatalf("totals: %+v", tot)
	}
}

func TestFreeQuestionComesBackOnFailure(t *testing.T) {
	_, srv := newTestServerFull(t)
	srv.agent = stepFunc(func(context.Context, json.RawMessage) (json.RawMessage, error) {
		return nil, &providerError{Status: 503}
	})
	msgs := json.RawMessage(`[{"role":"user","content":"hi"}]`)
	srv.runAgent(context.Background(), "u1", "", msgs)
	if n, _ := srv.store.FreeUsed("u1"); n != 0 {
		t.Fatalf("a failed question was counted: %d", n)
	}
}

func TestChatCompletionsAdapter(t *testing.T) {
	var sent map[string]any
	up := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/chat/completions" || r.Header.Get("Authorization") != "Bearer k" {
			t.Errorf("request: %s", r.URL.Path)
		}
		json.NewDecoder(r.Body).Decode(&sent)
		io.WriteString(w, `{"choices":[{"message":{"content":null,"tool_calls":[{"id":"c2","type":"function","function":{"name":"find_contact","arguments":"{\"query\":\"Ali\"}"}}]},"finish_reason":"tool_calls"}],"usage":{"prompt_tokens":100,"completion_tokens":20,"total_tokens":150}}`)
	}))
	defer up.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	out, err := newChatAgent(up.URL, "k", "m1").Step(ctx, json.RawMessage(`[
		{"role":"user","content":[{"type":"text","text":"hi"}]},
		{"role":"assistant","content":[{"type":"tool_use","id":"c1","name":"list_chats","input":{}}]},
		{"role":"user","content":[{"type":"tool_result","tool_use_id":"c1","content":"[]"}]}]`))
	if err != nil {
		t.Fatal(err)
	}
	msgs := sent["messages"].([]any)
	last := msgs[len(msgs)-1].(map[string]any)
	if len(msgs) != 4 || last["role"] != "tool" || last["tool_call_id"] != "c1" || sent["model"] != "m1" {
		t.Fatalf("sent: %v", msgs)
	}
	// Thinking tokens missing from completion_tokens are still counted (150-100).
	if s := string(out); !strings.Contains(s, `"stop_reason":"tool_use"`) || !strings.Contains(s, `"query":"Ali"`) || !strings.Contains(s, `"output_tokens":50`) {
		t.Fatalf("reply: %s", s)
	}
}
