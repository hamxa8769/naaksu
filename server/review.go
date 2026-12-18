package main

import (
	"crypto/subtle"
	"regexp"
	"strings"
)

// App Store and Play Store reviewers must be able to sign in, but they cannot
// receive our SMS or email codes. REVIEW_LOGIN="handle:code" (for example
// "+920000000001:246810" or "review@naaksu.app:246810") makes that one
// account accept a fixed code, and nothing is sent to it. Leave it unset
// except while a store review is pending, and use a long-unused handle.

type reviewLogin struct {
	handle, code string
}

var sixDigits = regexp.MustCompile(`^[0-9]{6}$`)

// parseReviewLogin reads "handle:code"; it returns nil when unset or invalid.
func parseReviewLogin(v string) *reviewLogin {
	i := strings.LastIndex(v, ":")
	if i <= 0 {
		return nil
	}
	id, msg := identityFrom(v[:i], "")
	if strings.Contains(v[:i], "@") {
		id, msg = identityFrom("", v[:i])
	}
	code := v[i+1:]
	if msg != "" || !sixDigits.MatchString(code) {
		return nil
	}
	return &reviewLogin{handle: id.Value, code: code}
}

func (r *reviewLogin) is(handle string) bool { return r != nil && handle == r.handle }

func (r *reviewLogin) accepts(handle, code string) bool {
	return r.is(handle) && subtle.ConstantTimeCompare([]byte(code), []byte(r.code)) == 1
}
