package main

import (
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// Abuse limits. Without them anyone could make the server send thousands of
// sign-in emails/SMS (cost, and the sender gets marked as spam), guess codes,
// or try phone numbers one by one to learn who uses Naaksu.
//
// Counters live in memory: the server runs as one process (see DEPLOY.md).

type window struct {
	n   int
	per time.Duration
}

// limiter allows a key at most n events in each of its windows.
type limiter struct {
	mu      sync.Mutex
	windows []window
	hits    map[string][]time.Time
	lastGC  time.Time
}

func newLimiter(ws ...window) *limiter {
	return &limiter{windows: ws, hits: map[string][]time.Time{}}
}

func (l *limiter) longest() time.Duration {
	var d time.Duration
	for _, w := range l.windows {
		d = max(d, w.per)
	}
	return d
}

// allow records an event for key and reports whether it is within limits.
// A refused event is not recorded, so waiting always helps.
func (l *limiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	keep := l.longest()
	if now.Sub(l.lastGC) > 10*time.Minute {
		for k, ts := range l.hits {
			if len(ts) == 0 || now.Sub(ts[len(ts)-1]) > keep {
				delete(l.hits, k)
			}
		}
		l.lastGC = now
	}
	ts := l.hits[key]
	i := 0
	for i < len(ts) && now.Sub(ts[i]) > keep {
		i++
	}
	ts = ts[i:]
	for _, w := range l.windows {
		c := 0
		for _, t := range ts {
			if now.Sub(t) <= w.per {
				c++
			}
		}
		if c >= w.n {
			l.hits[key] = ts
			return false
		}
	}
	l.hits[key] = append(ts, now)
	return true
}

// limits used by the handlers.
type abuseLimits struct {
	otpPerIP      *limiter // sign-in code requests from one address
	otpPerHandle  *limiter // codes sent to one phone/email
	verifyPerIP   *limiter // code guesses from one address
	lookupPerUsr  *limiter // "is this number on Naaksu?" checks by one account
	reportsPerUsr *limiter // abuse reports filed by one account
	backupsPerUsr *limiter // backup uploads by one account
}

func newAbuseLimits() *abuseLimits {
	return &abuseLimits{
		otpPerIP:      newLimiter(window{20, 10 * time.Minute}, window{200, 24 * time.Hour}),
		otpPerHandle:  newLimiter(window{5, time.Hour}, window{10, 24 * time.Hour}),
		verifyPerIP:   newLimiter(window{60, 10 * time.Minute}, window{600, 24 * time.Hour}),
		lookupPerUsr:  newLimiter(window{30, time.Hour}, window{150, 24 * time.Hour}),
		reportsPerUsr: newLimiter(window{20, 24 * time.Hour}),
		backupsPerUsr: newLimiter(window{20, 24 * time.Hour}),
	}
}

// clientIP is the caller's address. Behind a reverse proxy on the same
// machine (Caddy), the real address is the last entry of X-Forwarded-For;
// it is trusted only when the connection itself comes from loopback.
func clientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}
	if ip := net.ParseIP(host); ip != nil && ip.IsLoopback() {
		if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
			parts := strings.Split(xff, ",")
			if fwd := strings.TrimSpace(parts[len(parts)-1]); net.ParseIP(fwd) != nil {
				return fwd
			}
		}
	}
	return host
}

func tooMany(w http.ResponseWriter) {
	w.Header().Set("Retry-After", "600")
	writeErr(w, http.StatusTooManyRequests, "Bohat zyada koshishein. Thori der baad dobara try karein.")
}

// looseLimits are for local test runs only (dev mode and NAAKSU_TEST_LIMITS=1).
func looseLimits() *abuseLimits {
	l := newAbuseLimits()
	l.otpPerIP = newLimiter(window{5000, 10 * time.Minute})
	l.verifyPerIP = newLimiter(window{5000, 10 * time.Minute})
	return l
}
