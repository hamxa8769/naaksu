package main

import (
	"fmt"
	"net/http"
	"strings"
	"testing"
)

func TestAdminDashboard(t *testing.T) {
	ts, srv := newTestServerFull(t)
	alice := login(t, ts.URL, "+923005550041", "Alice")
	bob := login(t, ts.URL, "+923005550042", "Bob")

	// Off without a password.
	if code := postJSON(t, ts.URL+"/v1/admin/login", map[string]string{"password": "x"}, nil); code != 404 {
		t.Fatalf("off: %d", code)
	}
	srv.admin = newAdminAuth("correct horse battery")
	if code := postJSON(t, ts.URL+"/v1/admin/login", map[string]string{"password": "wrong password"}, nil); code != 401 {
		t.Fatalf("wrong password: %d", code)
	}
	var lr struct{ Token string }
	if code := postJSON(t, ts.URL+"/v1/admin/login", map[string]string{"password": "correct horse battery"}, &lr); code != 200 || lr.Token == "" {
		t.Fatalf("login: %d", code)
	}
	adm := lr.Token
	// A user's token is not an admin token.
	if code := doJSON(t, "GET", ts.URL+"/v1/admin/users", alice.Token, nil, nil); code != 401 {
		t.Fatalf("user as admin: %d", code)
	}

	var list struct {
		Users []AdminUser
		Total int
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/admin/users?q=Bob", adm, nil, &list); code != 200 || list.Total != 1 || list.Users[0].ID != bob.User.ID {
		t.Fatalf("search: %d %+v", code, list)
	}

	// Alice sends a chat to support; the admin sees it under her account.
	msgs := []map[string]any{{"from": "Alice", "me": true, "kind": "text", "text": "app crash ho rahi hai", "ts": 1}}
	if code := doJSON(t, "POST", ts.URL+"/v1/support", alice.Token, map[string]any{"note": "help", "messages": msgs}, nil); code != 200 {
		t.Fatalf("support: %d", code)
	}
	var detail struct {
		Support []SupportRow
		Banned  bool
	}
	doJSON(t, "GET", ts.URL+"/v1/admin/users/"+alice.User.ID, adm, nil, &detail)
	if len(detail.Support) != 1 || !strings.Contains(string(detail.Support[0].Messages), "crash") {
		t.Fatalf("support in detail: %+v", detail)
	}

	// Ban Bob: his token stops working at once; unban brings it back.
	if code := doJSON(t, "POST", ts.URL+"/v1/admin/users/"+bob.User.ID+"/ban", adm, map[string]any{"on": true, "reason": "spam"}, nil); code != 200 {
		t.Fatalf("ban: %d", code)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", bob.Token, nil, nil); code != http.StatusForbidden {
		t.Fatalf("banned still in: %d", code)
	}
	doJSON(t, "POST", ts.URL+"/v1/admin/users/"+bob.User.ID+"/ban", adm, map[string]any{"on": false}, nil)
	if code := doJSON(t, "GET", ts.URL+"/v1/me", bob.Token, nil, nil); code != 200 {
		t.Fatalf("unbanned: %d", code)
	}

	// Reports list and status.
	doJSON(t, "POST", ts.URL+"/v1/reports", alice.Token, map[string]any{"userId": bob.User.ID, "reason": "spam"}, nil)
	var reps struct{ Reports []ReportRow }
	doJSON(t, "GET", ts.URL+"/v1/admin/reports", adm, nil, &reps)
	if len(reps.Reports) != 1 || reps.Reports[0].Status != "open" {
		t.Fatalf("reports: %+v", reps)
	}
	if code := doJSON(t, "POST", fmt.Sprintf("%s/v1/admin/reports/%d", ts.URL, reps.Reports[0].ID), adm, map[string]string{"status": "actioned"}, nil); code != 200 {
		t.Fatalf("report status: %d", code)
	}
	var st struct{ Stats AdminStats }
	doJSON(t, "GET", ts.URL+"/v1/admin/stats", adm, nil, &st)
	if st.Stats.Users != 2 || st.Stats.Reports != 1 || st.Stats.OpenReports != 0 || st.Stats.Support != 1 {
		t.Fatalf("stats: %+v", st.Stats)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/admin/settings", adm, nil, nil); code != 200 {
		t.Fatalf("settings: %d", code)
	}

	// Delete Bob's account.
	if code := doJSON(t, "DELETE", ts.URL+"/v1/admin/users/"+bob.User.ID, adm, nil, nil); code != 200 {
		t.Fatalf("delete: %d", code)
	}
	if code := doJSON(t, "GET", ts.URL+"/v1/me", bob.Token, nil, nil); code != 401 {
		t.Fatalf("deleted still in: %d", code)
	}

	// Five wrong passwords lock the login for that address.
	for i := 0; i < 5; i++ {
		postJSON(t, ts.URL+"/v1/admin/login", map[string]string{"password": "nope nope nope"}, nil)
	}
	if code := postJSON(t, ts.URL+"/v1/admin/login", map[string]string{"password": "correct horse battery"}, nil); code != 401 {
		t.Fatalf("not locked after 5 wrong tries: %d", code)
	}
	// The page itself.
	resp, err := http.Get(ts.URL + "/admin")
	if err != nil || resp.StatusCode != 200 || resp.Header.Get("X-Frame-Options") != "DENY" {
		t.Fatalf("page: %v %v", err, resp)
	}
	resp.Body.Close()
}
