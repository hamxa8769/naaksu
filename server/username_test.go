package main

import "testing"

func TestUsernameRules(t *testing.T) {
	for raw, want := range map[string]string{"@Ali.Khan": "ali.khan", " sara_92 ": "sara_92", "abc": "abc"} {
		if n, msg := usernameFrom(raw); n != want || msg != "" {
			t.Fatalf("%q: %q %q", raw, n, msg)
		}
	}
	for _, raw := range []string{"", "ab", "123", "a b", "ali!", ".ali", "ali.", "a..b", "www.ali", "admin", "naaksu_help", "علی", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"} {
		if n, msg := usernameFrom(raw); msg == "" {
			t.Fatalf("%q accepted as %q", raw, n)
		}
	}
}

func TestUsernames(t *testing.T) {
	ts, store := newTestServerStore(t)
	testUsernames(t, ts.URL, store)
}

func testUsernames(t *testing.T, url string, store DB) {
	alice := login(t, url, "+923005550031", "Alice")
	bob := login(t, url, "+923005550032", "Bob")
	var u User
	find := func(q string) int {
		u = User{}
		return doJSON(t, "GET", url+"/v1/users/lookup?"+q, bob.Token, nil, &u)
	}
	// Without a username nothing changes.
	if c := doJSON(t, "GET", url+"/v1/users/"+alice.User.ID, bob.Token, nil, &u); c != 200 || u.Phone != "+923005550031" || u.Username != "" {
		t.Fatalf("before: %d %+v", c, u)
	}
	if c := doJSON(t, "PUT", url+"/v1/username", alice.Token, Username{Name: "@Alice.K"}, nil); c != 200 {
		t.Fatalf("set: %d", c)
	}
	if c := find("username=ALICE.k"); c != 200 || u.ID != alice.User.ID || u.Phone != "" || u.Username != "alice.k" {
		t.Fatalf("by username: %d %+v", c, u)
	}
	if c := doJSON(t, "GET", url+"/v1/users/"+alice.User.ID, bob.Token, nil, &u); c != 200 || u.Phone != "" || u.Username != "alice.k" {
		t.Fatalf("the number still shows: %d %+v", c, u)
	}
	if c := find("phone=%2B923005550031"); c != 200 || u.Phone != "+923005550031" {
		t.Fatalf("by number: %d %+v", c, u)
	}
	if c := find("username=alice"); c != 404 { // exact only
		t.Fatalf("part of a username: %d", c)
	}
	if c := doJSON(t, "PUT", url+"/v1/username", bob.Token, Username{Name: "alice.k"}, nil); c != 409 {
		t.Fatalf("taken: %d", c)
	}
	// With a key.
	if c := doJSON(t, "PUT", url+"/v1/username", alice.Token, Username{Name: "alice.k", Key: "Ab12Cd"}, nil); c != 200 {
		t.Fatalf("key: %d", c)
	}
	for q, want := range map[string]int{"username=alice.k": 403, "username=alice.k&key=wrong1": 403, "username=alice.k&key=ab12cd": 200} {
		if c := find(q); c != want {
			t.Fatalf("%s: %d", q, c)
		}
	}
	var mine Username
	if doJSON(t, "GET", url+"/v1/username", alice.Token, nil, &mine); mine.Key != "Ab12Cd" {
		t.Fatalf("mine: %+v", mine)
	}
	// Removed: free for someone else; and an account takes its name with it.
	if c := doJSON(t, "PUT", url+"/v1/username", alice.Token, Username{}, nil); c != 200 {
		t.Fatalf("remove: %d", c)
	}
	if c := doJSON(t, "PUT", url+"/v1/username", bob.Token, Username{Name: "alice.k"}, nil); c != 200 {
		t.Fatalf("free again: %d", c)
	}
	if _, err := store.DeleteUser(bob.User.ID); err != nil {
		t.Fatal(err)
	}
	if c := doJSON(t, "PUT", url+"/v1/username", alice.Token, Username{Name: "alice.k"}, nil); c != 200 {
		t.Fatalf("after the account is gone: %d", c)
	}
}
