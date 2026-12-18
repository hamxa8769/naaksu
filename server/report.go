package main

import (
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"time"
)

// Reporting abuse. Messages are end-to-end encrypted, so the server cannot
// see what was said. When someone reports, the app can include the last few
// messages of that chat, decrypted on the reporter's phone and sent only if
// they agree (like WhatsApp). Reports are stored for review; if an admin
// email is configured, each report is also mailed there.

type ReportMessage struct {
	FromReported bool   `json:"fromReported"` // true: written by the reported person
	Text         string `json:"text"`
	Ts           int64  `json:"ts"`
}

type Report struct {
	Reporter string          `json:"reporter"`
	Reported string          `json:"reported"`
	Reason   string          `json:"reason"`
	Note     string          `json:"note"`
	Messages []ReportMessage `json:"messages"`
}

var reportReasons = map[string]bool{"spam": true, "scam": true, "harassment": true, "inappropriate": true, "other": true}

const maxReportMessages = 5

func (s *Server) postReport(w http.ResponseWriter, r *http.Request, u *User) {
	var req struct {
		UserID   string          `json:"userId"`
		Reason   string          `json:"reason"`
		Note     string          `json:"note"`
		Messages []ReportMessage `json:"messages"`
		Block    bool            `json:"block"`
	}
	r.Body = http.MaxBytesReader(w, r.Body, 64*1024)
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || !reportReasons[req.Reason] || req.UserID == "" || req.UserID == u.ID {
		writeErr(w, http.StatusBadRequest, "bad report")
		return
	}
	if _, err := s.store.UserByID(req.UserID); err != nil {
		writeErr(w, http.StatusNotFound, "user not found")
		return
	}
	if !s.limits.reportsPerUsr.allow(u.ID) {
		tooMany(w)
		return
	}
	if len(req.Messages) > maxReportMessages {
		req.Messages = req.Messages[len(req.Messages)-maxReportMessages:]
	}
	for i := range req.Messages {
		req.Messages[i].Text = clip(req.Messages[i].Text, 2000)
	}
	rep := &Report{Reporter: u.ID, Reported: req.UserID, Reason: req.Reason,
		Note: clip(strings.TrimSpace(req.Note), 500), Messages: req.Messages}
	if err := s.store.SaveReport(rep); err != nil {
		log.Printf("report: %v", err)
		writeErr(w, http.StatusInternalServerError, "report save nahi ho saka")
		return
	}
	if req.Block {
		if err := s.store.SetBlocked(u.ID, req.UserID, true); err == nil {
			s.hub.forgetWatch(req.UserID, u.ID)
		}
	}
	log.Printf("report: %s reported %s (%s)", u.ID, req.UserID, req.Reason)
	if s.adminEmail != "" && s.mail.configured() {
		go s.mailReport(rep)
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) mailReport(rep *Report) {
	var b strings.Builder
	b.WriteString("Naya report aaya hai.\r\n\r\n")
	b.WriteString("Reported user: " + rep.Reported + "\r\n")
	if u, err := s.store.UserByID(rep.Reported); err == nil {
		b.WriteString("  naam: " + u.Name + "  phone: " + u.Phone + "  email: " + u.Email + "\r\n")
	}
	b.WriteString("Reporter: " + rep.Reporter + "\r\nWajah: " + rep.Reason + "\r\n")
	if rep.Note != "" {
		b.WriteString("Note: " + rep.Note + "\r\n")
	}
	if len(rep.Messages) > 0 {
		b.WriteString("\r\nReporter ke bheje hue aakhri messages:\r\n")
		for _, m := range rep.Messages {
			who := "reporter"
			if m.FromReported {
				who = "reported"
			}
			b.WriteString("  [" + time.UnixMilli(m.Ts).UTC().Format(time.RFC3339) + "] " + who + ": " + m.Text + "\r\n")
		}
	}
	b.WriteString("\r\nSupabase table naaksu.reports mein bhi save hai.\r\n")
	if err := s.mail.Send(s.adminEmail, "Naaksu report: "+rep.Reason, b.String()); err != nil {
		log.Printf("report mail: %v", err)
	}
}
