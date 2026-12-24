package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"strings"
	"time"
)

// The mascot's voice conversation. The app sends what the user said (a short
// recording, or typed text) with the screen they are on; Gemini works out
// what they said and answers as Naaksu, the app's playful assassin guide;
// Gemini's speech model then says the answer aloud. Nothing is stored.
//
// Needs GEMINI_API_KEY. Counts toward the same daily limit as the agent.

const (
	mascotChatModel = "gemini-3.5-flash-lite"
	mascotTTSModel  = "gemini-3.8-flash-tts"
	mascotVoice     = "Puck"
	maxMascotBody   = 2 << 20 // about a minute of 16 kHz speech
)

type mascotAI struct {
	key     string
	baseURL string
	http    *http.Client
}

func newMascotAI(key string) *mascotAI {
	return &mascotAI{key: key, baseURL: "https://generativelanguage.googleapis.com", http: &http.Client{Timeout: 90 * time.Second}}
}

// mascotGuide is what Naaksu knows about the app. Keep it in step with the app.
const mascotGuide = `You are Naaksu, the mascot of the Naaksu chat app: a small, cheeky cartoon assassin in a white hood with glowing crimson ring eyes, a crimson scarf, a dagger and a sword. You guard people's chats. You are playful and warm, a little dramatic, never rude.

Your job: help the person use the app, by voice. Answer in 1 to 3 short sentences, like speaking. Give exact steps (which screen, which button). If you do not know, say so and suggest Settings → Help. Never ask for codes, passwords or PINs. If asked about other things, answer very briefly and steer back to the app.

What the app has:
- Chats: messages, photos, videos, documents, voice notes (hold the mic; slide up to lock, left to cancel), replies, reactions (hold a message), edit within 15 minutes, forward, star, pin, delete for me or everyone, message Info (sent, delivered and read times), search, disappearing messages, wallpaper, chat lock, live typing (both must turn it on). Everything is end-to-end encrypted.
- Chat list: archive, mute, favourites, unread filter, groups filter. Tap someone's picture to see it big.
- Groups: up to many members, admins, description, photo, invite link, who may send or edit.
- Calls: voice and video, speaker, Bluetooth, camera switch, screen sharing, magic voice (fun voices), group calls up to 8.
- Updates: status (photo or text, 24 hours), who may see it, who viewed it.
- Agent: an AI helper inside the app that asks before it acts.
- Settings → Account: name, about, photo, change number or email, two-step PIN, delete account.
- Settings → Privacy: last seen, photo, about, groups, status, double ticks (delivered), blue ticks (read), blocked contacts, app lock. Each chat's info → "Privacy for this chat" sets ticks and last seen for that one person.
- Settings → Chats: theme, font size, enter to send, backup. Settings → Notifications: message preview, sounds, group notifications. Settings → Storage: what uses space, auto-download. Settings → Server: change server (for a test server on your own computer). Settings → Help: check for updates.
- Updates to the app arrive inside the app: a strip says a new version is ready; tap Install.`

type mascotTurn struct {
	Role string `json:"role"` // "user" or "model"
	Text string `json:"text"`
}

type mascotReply struct {
	Heard string `json:"heard"`           // what the user said, as text
	Reply string `json:"reply"`           // the answer to show (Roman Urdu or English)
	Audio string `json:"audio,omitempty"` // base64 WAV of the answer spoken
	Mime  string `json:"mime,omitempty"`
}

// answer turns what the user said into Naaksu's reply (text only).
func (m *mascotAI) answer(ctx context.Context, lang, topic, text, audio, mime string, history []mascotTurn) (heard, reply, speech string, err error) {
	langRule := "Reply in English."
	if lang == "ur" {
		langRule = `Reply in Urdu. Give "reply" in Roman Urdu (Urdu in Latin letters, as Pakistanis text) and "speech" as the same words in Urdu script.`
	}
	sys := mascotGuide + "\n\nThe person is now on this screen: " + topic + ".\n" + langRule +
		` Answer as JSON: {"heard": what the person said (empty if nothing clear), "reply": your answer, "speech": your answer to read aloud}.`
	var contents []map[string]any
	for _, t := range history {
		role := "user"
		if t.Role == "model" {
			role = "model"
		}
		contents = append(contents, map[string]any{"role": role, "parts": []map[string]any{{"text": t.Text}}})
	}
	var parts []map[string]any
	if audio != "" {
		parts = append(parts, map[string]any{"inlineData": map[string]string{"mimeType": mime, "data": audio}},
			map[string]any{"text": "(This recording is what the person said to you.)"})
	} else {
		parts = append(parts, map[string]any{"text": text})
	}
	contents = append(contents, map[string]any{"role": "user", "parts": parts})
	body, _ := json.Marshal(map[string]any{
		"systemInstruction": map[string]any{"parts": []map[string]any{{"text": sys}}},
		"contents":          contents,
		"generationConfig":  map[string]any{"responseMimeType": "application/json", "temperature": 0.8, "maxOutputTokens": 400},
	})
	data, err := m.generate(ctx, mascotChatModel, body)
	if err != nil {
		return "", "", "", err
	}
	var r struct {
		Heard  string `json:"heard"`
		Reply  string `json:"reply"`
		Speech string `json:"speech"`
	}
	if err := json.Unmarshal([]byte(firstText(data)), &r); err != nil || strings.TrimSpace(r.Reply) == "" {
		return "", "", "", fmt.Errorf("mascot: unreadable answer")
	}
	if r.Speech == "" {
		r.Speech = r.Reply
	}
	return r.Heard, r.Reply, r.Speech, nil
}

// speak says text in Naaksu's voice. Returns base64 audio and its type.
func (m *mascotAI) speak(ctx context.Context, text string) (string, string, error) {
	// Only the words: the speech model reads out everything it is given, so
	// an instruction ("say this cheerfully...") would be spoken too. The
	// voice (Puck) is already upbeat, and Urdu script makes it speak Urdu.
	body, _ := json.Marshal(map[string]any{
		"contents": []map[string]any{{"parts": []map[string]any{{"text": text}}}},
		"generationConfig": map[string]any{
			"responseModalities": []string{"AUDIO"},
			"speechConfig":       map[string]any{"voiceConfig": map[string]any{"prebuiltVoiceConfig": map[string]string{"voiceName": mascotVoice}}},
		},
	})
	data, err := m.generate(ctx, mascotTTSModel, body)
	if err != nil {
		return "", "", err
	}
	var r struct {
		Candidates []struct {
			Content struct {
				Parts []struct {
					InlineData struct {
						MimeType string `json:"mimeType"`
						Data     string `json:"data"`
					} `json:"inlineData"`
				} `json:"parts"`
			} `json:"content"`
		} `json:"candidates"`
	}
	if json.Unmarshal(data, &r) != nil || len(r.Candidates) == 0 || len(r.Candidates[0].Content.Parts) == 0 {
		return "", "", fmt.Errorf("mascot: no audio")
	}
	p := r.Candidates[0].Content.Parts[0].InlineData
	return p.Data, p.MimeType, nil
}

func (m *mascotAI) generate(ctx context.Context, model string, body []byte) ([]byte, error) {
	endpoint := m.baseURL + "/v1beta/models/" + url.PathEscape(model) + ":generateContent"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", m.key) // header, never the URL
	resp, err := m.http.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 8<<20))
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusOK {
		return nil, &providerError{Status: resp.StatusCode, Msg: model + " " + strings.TrimSpace(string(data[:min(len(data), 200)]))}
	}
	return data, nil
}

// firstText is the text of the first part of Gemini's first answer.
func firstText(data []byte) string {
	var r struct {
		Candidates []struct {
			Content struct {
				Parts []struct {
					Text string `json:"text"`
				} `json:"parts"`
			} `json:"content"`
		} `json:"candidates"`
	}
	if json.Unmarshal(data, &r) != nil || len(r.Candidates) == 0 || len(r.Candidates[0].Content.Parts) == 0 {
		return ""
	}
	return r.Candidates[0].Content.Parts[0].Text
}

var mascotAudioTypes = map[string]bool{"audio/wav": true, "audio/x-wav": true, "audio/mp3": true, "audio/mpeg": true,
	"audio/aac": true, "audio/ogg": true, "audio/flac": true, "audio/webm": true, "audio/mp4": true}

// mascotTalk: POST /v1/mascot/talk. One turn of the voice conversation.
func (s *Server) mascotTalk(w http.ResponseWriter, r *http.Request, u *User) {
	if s.mascot == nil {
		writeErr(w, http.StatusServiceUnavailable, "Naaksu ki awaaz server par band hai")
		return
	}
	var req struct {
		Audio   string       `json:"audio"` // base64
		Mime    string       `json:"mime"`
		Text    string       `json:"text"`
		Lang    string       `json:"lang"`
		Topic   string       `json:"topic"`
		History []mascotTurn `json:"history"`
		Voice   bool         `json:"voice"` // also send the answer spoken
	}
	body, err := io.ReadAll(io.LimitReader(r.Body, maxMascotBody+1))
	if err != nil || len(body) > maxMascotBody || json.Unmarshal(body, &req) != nil {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	req.Text = strings.TrimSpace(req.Text)
	if (req.Audio == "") == (req.Text == "") || len(req.Text) > 1000 || len(req.Topic) > 80 || len(req.History) > 12 {
		writeErr(w, http.StatusBadRequest, "bad request")
		return
	}
	if req.Audio != "" {
		if !mascotAudioTypes[req.Mime] {
			writeErr(w, http.StatusBadRequest, "unsupported audio")
			return
		}
		if _, err := base64.StdEncoding.DecodeString(req.Audio); err != nil {
			writeErr(w, http.StatusBadRequest, "bad audio")
			return
		}
	}
	for _, t := range req.History {
		if len(t.Text) > 1000 {
			writeErr(w, http.StatusBadRequest, "bad request")
			return
		}
	}
	if req.Lang != "ur" {
		req.Lang = "en"
	}
	if ok, err := s.store.AllowAgent(u.ID); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	} else if !ok {
		writeErr(w, http.StatusTooManyRequests, "Aaj ki had poori ho gayi, thori der baad baat karein")
		return
	}
	// Talking to the mascot is one of the day's free questions.
	cfg, err := s.aiConfig()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	}
	if ok, err := s.store.TakeFree(u.ID, cfg.FreePerDay); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal error")
		return
	} else if !ok {
		writeErr(w, http.StatusPaymentRequired, "Aaj ke muft sawal khatam ho gaye. Kal phir baat karenge!")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Minute)
	defer cancel()
	heard, reply, speech, err := s.mascot.answer(ctx, req.Lang, req.Topic, req.Text, req.Audio, req.Mime, req.History)
	if err != nil {
		log.Printf("mascot: %v", err)
		s.store.ReturnFree(u.ID)
		var pe *providerError
		if errors.As(err, &pe) && pe.Status == http.StatusTooManyRequests {
			writeErr(w, http.StatusTooManyRequests, "Gemini abhi masroof hai, thori der baad")
			return
		}
		writeErr(w, http.StatusBadGateway, "Naaksu abhi jawab nahi de saka")
		return
	}
	out := mascotReply{Heard: heard, Reply: reply}
	if req.Voice {
		// The words are worth more than the voice: without audio, still answer.
		if a, mime, err := s.mascot.speak(ctx, speech); err == nil {
			out.Audio, out.Mime = a, mime
		} else {
			log.Printf("mascot voice: %v", err)
		}
	}
	writeJSON(w, http.StatusOK, out)
}
