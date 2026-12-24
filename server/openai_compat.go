package main

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"time"
)

// Grok (xAI) and Qwen (Alibaba Cloud Model Studio) both speak the "chat
// completions" format. This turns the app's conversation into it and the
// answer back, like gemini.go does for Gemini.

const (
	xaiBaseURL  = "https://api.x.ai/v1"
	qwenBaseURL = "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
)

type chatAgent struct {
	key, model, baseURL string
	http                *http.Client
}

func newChatAgent(baseURL, key, model string) *chatAgent {
	return &chatAgent{key: key, model: model, baseURL: baseURL, http: &http.Client{Timeout: 2 * time.Minute}}
}

type chatCall struct {
	ID       string `json:"id"`
	Type     string `json:"type"`
	Function struct {
		Name      string `json:"name"`
		Arguments string `json:"arguments"` // JSON as text
	} `json:"function"`
}

type chatMessage struct {
	Role       string     `json:"role"`
	Content    string     `json:"content"`
	ToolCalls  []chatCall `json:"tool_calls,omitempty"`
	ToolCallID string     `json:"tool_call_id,omitempty"`
}

func toChat(raw json.RawMessage) ([]chatMessage, error) {
	var msgs []appMessage
	if err := json.Unmarshal(raw, &msgs); err != nil {
		return nil, err
	}
	out := []chatMessage{{Role: "system", Content: agentSystem}}
	for _, m := range msgs {
		var blocks []block
		var s string
		if json.Unmarshal(m.Content, &s) == nil {
			blocks = []block{{Type: "text", Text: s}}
		} else if err := json.Unmarshal(m.Content, &blocks); err != nil {
			return nil, err
		}
		c := chatMessage{Role: "user"}
		if m.Role == "assistant" {
			c.Role = "assistant"
		}
		for _, b := range blocks {
			switch b.Type {
			case "text":
				c.Content += b.Text
			case "tool_use":
				args := b.Input
				if args == nil {
					args = map[string]any{}
				}
				j, _ := json.Marshal(args)
				call := chatCall{ID: b.ID, Type: "function"}
				call.Function.Name, call.Function.Arguments = b.Name, string(j)
				c.ToolCalls = append(c.ToolCalls, call)
			case "tool_result":
				text := toolResultText(b.Content)
				if b.IsError {
					text = "ERROR: " + text
				}
				out = append(out, chatMessage{Role: "tool", ToolCallID: b.ToolUseID, Content: text})
			}
		}
		if c.Content != "" || len(c.ToolCalls) > 0 {
			out = append(out, c)
		}
	}
	return out, nil
}

func chatTools() []map[string]any {
	var out []map[string]any
	for _, t := range agentTools {
		props, _ := t.OfTool.InputSchema.Properties.(map[string]any)
		if props == nil {
			props = map[string]any{}
		}
		schema := map[string]any{"type": "object", "properties": props}
		if len(t.OfTool.InputSchema.Required) > 0 {
			schema["required"] = t.OfTool.InputSchema.Required
		}
		out = append(out, map[string]any{"type": "function", "function": map[string]any{
			"name": t.OfTool.Name, "description": t.OfTool.Description.Value, "parameters": schema}})
	}
	return out
}

func (a *chatAgent) Step(ctx context.Context, messages json.RawMessage) (json.RawMessage, error) {
	msgs, err := toChat(messages)
	if err != nil {
		return nil, &providerError{Status: 400, Msg: "bad history: " + err.Error()}
	}
	body, _ := json.Marshal(map[string]any{"model": a.model, "messages": msgs, "tools": chatTools(), "max_tokens": 8192})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, a.baseURL+"/chat/completions", bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+a.key)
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
		return nil, &providerError{Status: resp.StatusCode, Msg: a.model + " " + strings.TrimSpace(string(data[:min(len(data), 300)]))}
	}
	return fromChat(data)
}

func fromChat(data []byte) (json.RawMessage, error) {
	var r struct {
		Choices []struct {
			Message struct {
				Content   string     `json:"content"`
				ToolCalls []chatCall `json:"tool_calls"`
			} `json:"message"`
			FinishReason string `json:"finish_reason"`
		} `json:"choices"`
		Usage struct {
			Prompt     int64 `json:"prompt_tokens"`
			Completion int64 `json:"completion_tokens"`
			Total      int64 `json:"total_tokens"`
		} `json:"usage"`
	}
	if err := json.Unmarshal(data, &r); err != nil {
		return nil, err
	}
	if len(r.Choices) == 0 {
		return nil, &providerError{Status: 502, Msg: "no answer"}
	}
	c := r.Choices[0]
	content := []map[string]any{}
	if c.Message.Content != "" {
		content = append(content, map[string]any{"type": "text", "text": c.Message.Content})
	}
	stop := "end_turn"
	for _, t := range c.Message.ToolCalls {
		args := map[string]any{}
		json.Unmarshal([]byte(t.Function.Arguments), &args)
		content = append(content, map[string]any{"type": "tool_use", "id": t.ID, "name": t.Function.Name, "input": args})
		stop = "tool_use"
	}
	switch c.FinishReason {
	case "length":
		stop = "max_tokens"
	case "content_filter":
		stop = "refusal"
	}
	// Some providers leave thinking tokens out of completion_tokens but
	// bill them as output; the total has them.
	return json.Marshal(map[string]any{"role": "assistant", "content": content, "stop_reason": stop,
		"usage": tokenUse{In: r.Usage.Prompt, Out: max(r.Usage.Completion, r.Usage.Total-r.Usage.Prompt)}})
}
