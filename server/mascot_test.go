package main

import (
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// A pretend Gemini: the chat model answers as JSON, the speech model with audio.
func fakeGemini(t *testing.T, seen *[]string) *httptest.Server {
	g := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("x-goog-api-key") != "k" || r.URL.Query().Get("key") != "" {
			t.Errorf("the key must go in the header only")
		}
		body, _ := io.ReadAll(r.Body)
		*seen = append(*seen, r.URL.Path+" "+string(body))
		if strings.Contains(r.URL.Path, "tts") {
			io.WriteString(w, `{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"audio/wav","data":"UklGRg=="}}]}}]}`)
			return
		}
		answer, _ := json.Marshal(map[string]string{"heard": "ticks kaise chhupaun", "reply": "Settings → Privacy → Double ticks band karein.", "speech": "سیٹنگز میں جائیں"})
		out, _ := json.Marshal(map[string]any{"candidates": []any{map[string]any{"content": map[string]any{"parts": []any{map[string]string{"text": string(answer)}}}}}})
		w.Write(out)
	}))
	t.Cleanup(g.Close)
	return g
}

func TestMascotTalk(t *testing.T) {
	ts, srv := newTestServerFull(t)
	var seen []string
	g := fakeGemini(t, &seen)
	srv.mascot = &mascotAI{key: "k", baseURL: g.URL, http: http.DefaultClient}
	alice := login(t, ts.URL, "+923005550031", "Alice")

	var out mascotReply
	audio := base64.StdEncoding.EncodeToString([]byte("RIFF....WAVE"))
	code := doJSON(t, "POST", ts.URL+"/v1/mascot/talk", alice.Token, map[string]any{
		"audio": audio, "mime": "audio/wav", "lang": "ur", "topic": "settings", "voice": true,
		"history": []map[string]string{{"role": "user", "text": "salam"}, {"role": "model", "text": "Walaikum salam!"}},
	}, &out)
	if code != 200 || out.Heard == "" || !strings.Contains(out.Reply, "Privacy") || out.Audio != "UklGRg==" || out.Mime != "audio/wav" {
		t.Fatalf("talk: %d %+v", code, out)
	}
	if len(seen) != 2 || !strings.Contains(seen[0], mascotChatModel) || !strings.Contains(seen[0], "settings") ||
		!strings.Contains(seen[0], "inlineData") || !strings.Contains(seen[1], mascotTTSModel) || !strings.Contains(seen[1], "سیٹنگز") || strings.Contains(seen[1], "Say this") {
		t.Fatalf("calls to Gemini: %v", seen)
	}

	// Typed text, no voice wanted: one call only.
	seen = nil
	out = mascotReply{}
	if code := doJSON(t, "POST", ts.URL+"/v1/mascot/talk", alice.Token, map[string]any{"text": "hello", "lang": "en"}, &out); code != 200 || len(seen) != 1 || out.Audio != "" {
		t.Fatalf("text turn: %d %d %+v", code, len(seen), out)
	}
	// Bad requests.
	for _, bad := range []map[string]any{
		{}, // nothing said
		{"text": "hi", "audio": audio, "mime": "audio/wav"}, // both
		{"audio": audio, "mime": "video/mp4"},               // not audio
		{"audio": "not base64!!", "mime": "audio/wav"},
	} {
		if code := doJSON(t, "POST", ts.URL+"/v1/mascot/talk", alice.Token, bad, nil); code != 400 {
			t.Fatalf("%v: got %d", bad, code)
		}
	}
	// Off without a key.
	srv.mascot = nil
	if code := doJSON(t, "POST", ts.URL+"/v1/mascot/talk", alice.Token, map[string]any{"text": "hi"}, nil); code != 503 {
		t.Fatalf("off: %d", code)
	}
}
