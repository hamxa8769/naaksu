package main

import (
	"context"
	"encoding/json"
	"errors"
	"log"
	"sync"
	"time"

	"github.com/coder/websocket"
)

// Frame is the single JSON shape used on the WebSocket in both directions.
// Unused fields are omitted.
type Frame struct {
	Type     string     `json:"type"`
	ID       string     `json:"id,omitempty"`
	IDs      []string   `json:"ids,omitempty"`
	From     string     `json:"from,omitempty"`
	To       string     `json:"to,omitempty"`
	Body     string     `json:"body,omitempty"`
	Kind     string     `json:"kind,omitempty"`
	Ts       int64      `json:"ts,omitempty"`
	ServerTs int64      `json:"serverTs,omitempty"`
	Status   string     `json:"status,omitempty"`
	Users    []string   `json:"users,omitempty"`
	User     string     `json:"user,omitempty"`
	Online   *bool      `json:"online,omitempty"`
	LastSeen int64      `json:"lastSeen,omitempty"`
	Error    string     `json:"error,omitempty"`
	Messages []Envelope `json:"messages,omitempty"`
	Receipts []Receipt  `json:"receipts,omitempty"`
	Push     string     `json:"push,omitempty"` // sender's notification hint, see calls.go
	Call     string     `json:"call,omitempty"` // call id, with a call hint
	// Silent, on a delivered receipt: the recipient hides delivery from the
	// sender, who keeps seeing one tick.
	Silent bool `json:"silent,omitempty"`
}

const (
	maxBodyBytes  = 64 * 1024
	sendQueueSize = 256
	writeTimeout  = 10 * time.Second
	pingInterval  = 25 * time.Second
)

// Only Signal ciphertext is accepted: "prekey" starts a session (X3DH),
// "whisper" continues it (Double Ratchet). The real message type (text,
// voice...) is inside the encrypted payload, hidden from the server.
var allowedKinds = map[string]bool{"prekey": true, "whisper": true}

type client struct {
	user  *User
	conn  *websocket.Conn
	send  chan Frame
	done  chan struct{}
	once  sync.Once
	quiet bool // not shown as online: the app is not on screen (guarded by Hub.mu)
}

func (c *client) close() { c.once.Do(func() { close(c.done) }) }

// push queues a frame without blocking; a client that cannot keep up is
// dropped (it will resync from the store on reconnect).
func (c *client) push(f Frame) {
	select {
	case c.send <- f:
	case <-c.done:
	default:
		log.Printf("client %s too slow, dropping connection", c.user.ID)
		c.close()
	}
}

type Hub struct {
	store  DB
	notify *notifier // wakes offline phones; nil = no push
	calls  *callBook // who is ringing whom
	mu     sync.Mutex
	conns  map[string]map[*client]struct{} // userID -> live connections (multi-device ready)
	subs   map[string]map[string]struct{}  // watched userID -> watcher userIDs
	mine   map[*client][]string            // what each connection watches, for cleanup
}

func NewHub(s DB) *Hub {
	return &Hub{
		store: s,
		calls: newCallBook(),
		conns: map[string]map[*client]struct{}{},
		subs:  map[string]map[string]struct{}{},
		mine:  map[*client][]string{},
	}
}

func (h *Hub) online(userID string) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.shown(h.conns[userID]) > 0
}

func (h *Hub) sendTo(userID string, f Frame) bool {
	h.mu.Lock()
	targets := make([]*client, 0, len(h.conns[userID]))
	for c := range h.conns[userID] {
		targets = append(targets, c)
	}
	h.mu.Unlock()
	for _, c := range targets {
		c.push(f)
	}
	return len(targets) > 0
}

func (h *Hub) register(c *client) (first bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	set := h.conns[c.user.ID]
	if set == nil {
		set = map[*client]struct{}{}
		h.conns[c.user.ID] = set
	}
	set[c] = struct{}{}
	return !c.quiet && h.shown(set) == 1
}

// setActive: whether c counts as "online". Watchers are told of a change.
func (h *Hub) setActive(c *client, on bool) {
	h.mu.Lock()
	set := h.conns[c.user.ID]
	if _, ok := set[c]; !ok || c.quiet == !on {
		h.mu.Unlock()
		return
	}
	before := h.shown(set) > 0
	c.quiet = !on
	after := h.shown(set) > 0
	h.mu.Unlock()
	if before == after {
		return
	}
	var last int64
	if !after {
		last = time.Now().UnixMilli()
		h.store.TouchLastSeen(c.user.ID, last)
	}
	h.broadcastPresence(c.user.ID, after, last)
}

// shown counts the connections that make a user "online" (not the quiet ones).
func (h *Hub) shown(set map[*client]struct{}) int {
	n := 0
	for o := range set {
		if !o.quiet {
			n++
		}
	}
	return n
}

func (h *Hub) unregister(c *client) (last bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, watched := range h.mine[c] {
		if w := h.subs[watched]; w != nil {
			delete(w, c.user.ID)
		}
	}
	delete(h.mine, c)
	set := h.conns[c.user.ID]
	delete(set, c)
	if len(set) == 0 {
		delete(h.conns, c.user.ID)
	}
	return !c.quiet && h.shown(set) == 0
}

func (h *Hub) watchers(userID string) []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	out := make([]string, 0, len(h.subs[userID]))
	for w := range h.subs[userID] {
		out = append(out, w)
	}
	return out
}

func (h *Hub) broadcastPresence(userID string, online bool, lastSeen int64) {
	f := Frame{Type: "presence", User: userID, Online: &online, LastSeen: lastSeen}
	for _, w := range h.watchers(userID) {
		if !lastSeenVisible(h.store, userID, w) {
			continue // their privacy setting: this watcher is not told
		}
		h.sendTo(w, f)
	}
}

// presenceFor tells viewer, if connected, what they may now see of owner.
func (h *Hub) presenceFor(owner, viewer string) {
	if !h.online(viewer) {
		return
	}
	if !lastSeenVisible(h.store, owner, viewer) {
		off := false
		h.sendTo(viewer, Frame{Type: "presence", User: owner, Online: &off})
		return
	}
	on := h.online(owner)
	var last int64
	if !on {
		if u, err := h.store.UserByID(owner); err == nil {
			last = u.LastSeen
		}
	}
	h.sendTo(viewer, Frame{Type: "presence", User: owner, Online: &on, LastSeen: last})
}

// Serve runs one connection until it closes.
func (h *Hub) Serve(ctx context.Context, conn *websocket.Conn, u *User, quiet bool) {
	conn.SetReadLimit(maxBodyBytes + 16*1024)
	c := &client{user: u, conn: conn, send: make(chan Frame, sendQueueSize), done: make(chan struct{}), quiet: quiet}

	if h.register(c) {
		h.broadcastPresence(u.ID, true, 0)
	}
	defer func() {
		if h.unregister(c) {
			ts := nowMs()
			if err := h.store.TouchLastSeen(u.ID, ts); err != nil {
				log.Printf("last seen: %v", err)
			}
			h.broadcastPresence(u.ID, false, ts)
		}
		conn.CloseNow()
	}()

	go h.writer(ctx, c)

	// Hello, then flush whatever was queued while this user was offline.
	c.push(Frame{Type: "hello", User: u.ID, ServerTs: nowMs()})
	h.flush(c)
	// Everything waiting has been sent: a phone fetching in the background
	// may go back to sleep once it has handled these.
	c.push(Frame{Type: "synced"})

	for {
		var f Frame
		_, data, err := conn.Read(ctx)
		if err != nil {
			c.close()
			return
		}
		if err := json.Unmarshal(data, &f); err != nil {
			c.push(Frame{Type: "error", Error: "bad json"})
			continue
		}
		if err := h.handle(c, &f); err != nil {
			c.push(Frame{Type: "error", ID: f.ID, Error: err.Error()})
		}
	}
}

func (h *Hub) flush(c *client) {
	msgs, err := h.store.PendingFor(c.user.ID)
	if err != nil {
		log.Printf("pending: %v", err)
	} else if len(msgs) > 0 {
		c.push(Frame{Type: "messages", Messages: msgs})
	}
	recs, err := h.store.PendingReceipts(c.user.ID)
	if err != nil {
		log.Printf("receipts: %v", err)
		return
	}
	if len(recs) > 0 {
		c.push(Frame{Type: "receipts", Receipts: recs})
		if err := h.store.DeleteReceiptsUpTo(c.user.ID, recs[len(recs)-1].Seq); err != nil {
			log.Printf("delete receipts: %v", err)
		}
	}
}

func (h *Hub) writer(ctx context.Context, c *client) {
	ticker := time.NewTicker(pingInterval)
	defer ticker.Stop()
	for {
		select {
		case <-c.done:
			c.conn.Close(websocket.StatusNormalClosure, "")
			return
		case <-ctx.Done():
			return
		case f := <-c.send:
			data, _ := json.Marshal(f)
			wctx, cancel := context.WithTimeout(ctx, writeTimeout)
			err := c.conn.Write(wctx, websocket.MessageText, data)
			cancel()
			if err != nil {
				c.close()
				return
			}
		case <-ticker.C:
			pctx, cancel := context.WithTimeout(ctx, writeTimeout)
			err := c.conn.Ping(pctx)
			cancel()
			if err != nil {
				c.close()
				return
			}
		}
	}
}

var errBadFrame = errors.New("invalid frame")

func (h *Hub) handle(c *client, f *Frame) error {
	me := c.user.ID
	switch f.Type {
	case "send":
		if f.ID == "" || len(f.ID) > 64 || f.To == "" || f.To == me || len(f.Call) > 64 {
			return errBadFrame
		}
		if len(f.Body) == 0 || len(f.Body) > maxBodyBytes {
			return errors.New("body size")
		}
		// Plaintext is refused: every message must be Signal ciphertext.
		kind := f.Kind
		if !allowedKinds[kind] {
			return errors.New("messages must be end-to-end encrypted")
		}
		if _, err := h.store.UserByID(f.To); err != nil {
			return errors.New("unknown recipient")
		}
		if h.store.IsBlocked(f.To, me) {
			// Blocked: looks sent (one tick) but is never stored or delivered.
			c.push(Frame{Type: "ack", ID: f.ID, ServerTs: nowMs()})
			return nil
		}
		e := &Envelope{ID: f.ID, From: me, To: f.To, Body: f.Body, Kind: kind, ClientTs: f.Ts, ServerTs: stampMs()}
		if _, err := h.store.QueueMessage(e); err != nil {
			return err
		}
		// Ack = single grey tick on the sender.
		c.push(Frame{Type: "ack", ID: e.ID, ServerTs: e.ServerTs})
		h.notifyFor(me, f, h.sendTo(e.To, Frame{Type: "message", Messages: []Envelope{*e}}))
		return nil

	case "receipt":
		if len(f.IDs) == 0 || len(f.IDs) > 500 {
			return errBadFrame
		}
		ts := nowMs()
		switch f.Status {
		case "delivered":
			// Recipient confirms it stored the messages: drop them from the
			// server and tell each sender (double grey tick).
			bySender, err := h.store.DeleteDelivered(me, f.IDs)
			if err != nil {
				return err
			}
			if f.Silent {
				return nil
			}
			for sender, ids := range bySender {
				h.routeReceipts(sender, me, ids, "delivered", ts)
			}
		case "read":
			if f.To == "" {
				return errBadFrame
			}
			h.routeReceipts(f.To, me, f.IDs, "read", ts)
		default:
			return errBadFrame
		}
		return nil

	case "typing":
		if f.To == "" {
			return errBadFrame
		}
		status := f.Status
		if status != "recording" && status != "stop" {
			status = "typing"
		}
		if !h.store.IsBlocked(f.To, me) {
			h.sendTo(f.To, Frame{Type: "typing", From: me, Status: status})
		}
		return nil

	case "live":
		// Live typing: encrypted on the phone with a key the server never sees;
		// passed to a phone that is online right now, and never stored.
		if f.To == "" || f.To == me || len(f.Body) == 0 || len(f.Body) > 4096 {
			return errBadFrame
		}
		if !h.store.IsBlocked(f.To, me) {
			h.sendTo(f.To, Frame{Type: "live", From: me, Body: f.Body})
		}
		return nil

	case "active":
		// The app came on screen, or left it: it stays connected for its
		// messages, but "online" means someone is looking.
		if f.Online == nil {
			return errBadFrame
		}
		h.setActive(c, *f.Online)
		return nil

	case "presence_sub":
		if len(f.Users) > 1000 {
			return errBadFrame
		}
		hidden := map[string]bool{} // people who blocked me don't share presence
		if ids, err := h.store.BlockersOf(me); err == nil {
			for _, id := range ids {
				hidden[id] = true
			}
		}
		h.mu.Lock()
		h.mine[c] = append(h.mine[c], f.Users...)
		for _, u := range f.Users {
			if hidden[u] {
				continue
			}
			w := h.subs[u]
			if w == nil {
				w = map[string]struct{}{}
				h.subs[u] = w
			}
			w[me] = struct{}{}
		}
		h.mu.Unlock()
		for _, uid := range f.Users {
			if hidden[uid] || !lastSeenVisible(h.store, uid, me) {
				off := false
				c.push(Frame{Type: "presence", User: uid, Online: &off})
				continue
			}
			on := h.online(uid)
			var last int64
			if !on {
				if u, err := h.store.UserByID(uid); err == nil {
					last = u.LastSeen
				}
			}
			c.push(Frame{Type: "presence", User: uid, Online: &on, LastSeen: last})
		}
		return nil

	case "ping":
		c.push(Frame{Type: "pong", ServerTs: nowMs()})
		return nil
	}
	return errors.New("unknown type")
}

func (h *Hub) routeReceipts(to, from string, ids []string, status string, ts int64) {
	recs := make([]Receipt, len(ids))
	for i, id := range ids {
		recs[i] = Receipt{From: from, ID: id, Status: status, Ts: ts}
	}
	if h.sendTo(to, Frame{Type: "receipts", Receipts: recs}) {
		return
	}
	for _, r := range recs {
		if err := h.store.QueueReceipt(to, from, r.ID, status, ts); err != nil {
			log.Printf("queue receipt: %v", err)
		}
	}
}
