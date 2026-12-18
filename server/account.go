package main

import (
	"errors"
	"log"
	"net/http"
)

// Account deletion and blocking.
//
// Deleting an account removes everything the server holds about the user:
// profile, sessions, public keys, queued (encrypted) messages to and from
// them, receipts, blocks and the profile photo. Chats already on other
// people's phones stay there; the server never had them.
//
// Blocking is enforced by the server: messages from a blocked person are
// accepted (they see one tick, like WhatsApp) but never delivered, and they
// stop seeing your online status.

func (s *Server) deleteMe(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		Confirm string `json:"confirm"`
	}
	if err := decode(r, &req); err != nil || req.Confirm != "DELETE" {
		writeErr(w, http.StatusBadRequest, `send {"confirm":"DELETE"} to delete the account`)
		return
	}
	backup, err := s.store.Backup(u.ID) // its file must go too
	if err != nil && !errors.Is(err, ErrNotFound) {
		log.Printf("delete account %s: %v", u.ID, err)
		writeErr(w, http.StatusInternalServerError, "account delete nahi ho saka, dobara koshish karein")
		return
	}
	photo, err := s.store.DeleteUser(u.ID)
	if err != nil {
		log.Printf("delete account %s: %v", u.ID, err)
		writeErr(w, http.StatusInternalServerError, "account delete nahi ho saka, dobara koshish karein")
		return
	}
	s.dropBlob(photo)
	if backup != nil {
		s.dropBlob(backup.BlobID)
	}
	s.hub.disconnect(u.ID)
	log.Printf("account %s deleted", u.ID)
	writeJSON(w, http.StatusOK, map[string]bool{"deleted": true})
}

func (s *Server) listBlocks(w http.ResponseWriter, r *http.Request, u *User) {
	ids, err := s.store.BlockedBy(u.ID)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	if ids == nil {
		ids = []string{}
	}
	writeJSON(w, http.StatusOK, map[string][]string{"blocked": ids})
}

func (s *Server) putBlock(w http.ResponseWriter, r *http.Request, u *User) {
	other := r.PathValue("id")
	if other == u.ID {
		writeErr(w, http.StatusBadRequest, "khud ko block nahi kar sakte")
		return
	}
	if _, err := s.store.UserByID(other); errors.Is(err, ErrNotFound) {
		writeErr(w, http.StatusNotFound, "user not found")
		return
	}
	if err := s.store.SetBlocked(u.ID, other, true); err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	s.hub.forgetWatch(other, u.ID) // they stop seeing your presence right away
	writeJSON(w, http.StatusOK, map[string]bool{"blocked": true})
}

func (s *Server) deleteBlock(w http.ResponseWriter, r *http.Request, u *User) {
	if err := s.store.SetBlocked(u.ID, r.PathValue("id"), false); err != nil {
		writeErr(w, http.StatusInternalServerError, "error")
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"blocked": false})
}

// ---- hub helpers ----

// disconnect closes every live connection of a user (account deleted).
func (h *Hub) disconnect(userID string) {
	h.mu.Lock()
	var cs []*client
	for c := range h.conns[userID] {
		cs = append(cs, c)
	}
	h.mu.Unlock()
	for _, c := range cs {
		c.close()
		c.conn.CloseNow()
	}
}

// forgetWatch stops watcher from getting presence updates about userID.
func (h *Hub) forgetWatch(watcher, userID string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if w := h.subs[userID]; w != nil {
		delete(w, watcher)
	}
}
