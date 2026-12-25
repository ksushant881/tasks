package auth

import (
	"container/list"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"fmt"
	"net"
	"net/http"
	"regexp"
	"strings"
	"sync"
	"time"
)

type ctxKey int

const identityCtxKey ctxKey = 1

// DefaultUser owns the data from before users existed, and tokens configured without a user.
const DefaultUser = "u1"

// Roles decide what a token may do.
const (
	RolePhone = "phone"
	RoleVault = "vault"
	RoleSheet = "sheet"
)

// Identity is who a token belongs to.
type Identity struct {
	User string
	Role string
	// Label tells apart several tokens of one user and role, e.g. two phones.
	Label string
}

func (id Identity) String() string {
	if id.User == "" {
		return ""
	}
	name := id.User + "/" + id.Role
	if id.Label != "" {
		name += "-" + id.Label
	}
	return name
}

// "user/role-label"; user and label are optional.
var identityPattern = regexp.MustCompile(`^(?:([a-z0-9]{1,16})/)?(phone|vault|sheet)(?:-([a-z0-9-]{1,32}))?$`)

func parseIdentity(name string) (Identity, error) {
	m := identityPattern.FindStringSubmatch(name)
	if m == nil {
		return Identity{}, fmt.Errorf("invalid device %q: want user/role or user/role-label, user [a-z0-9]{1,16}, role phone, vault or sheet, label [a-z0-9-]{1,32}", name)
	}
	id := Identity{User: m[1], Role: m[2], Label: m[3]}
	if id.User == "" {
		id.User = DefaultUser
	}
	return id, nil
}

type tokenEntry struct {
	identity Identity
	hash     [32]byte
}

type failureEntry struct {
	ip    string
	times []time.Time
	elem  *list.Element
}

// Verifier authenticates bearer tokens and tracks per-IP auth failures.
type Verifier struct {
	entries []tokenEntry

	mu        sync.Mutex
	failures  map[string]*failureEntry
	order     *list.List
	lastSweep time.Time
	nowFunc   func() time.Time
}

// ParseTokenHashes parses "user/role-label:sha256hex,..." into a Verifier.
//
// Entries without a user ("phone:...", "vault:...") belong to DefaultUser.
func ParseTokenHashes(raw string) (*Verifier, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil, fmt.Errorf("TOKEN_HASHES is empty")
	}

	parts := strings.Split(raw, ",")
	seen := make(map[Identity]bool, len(parts))
	seenHash := make(map[[32]byte]Identity, len(parts))
	entries := make([]tokenEntry, 0, len(parts))

	for _, part := range parts {
		part = strings.TrimSpace(part)
		if part == "" {
			return nil, fmt.Errorf("empty entry in TOKEN_HASHES")
		}
		kv := strings.SplitN(part, ":", 2)
		if len(kv) != 2 {
			return nil, fmt.Errorf("malformed TOKEN_HASHES entry, want device:sha256hex")
		}
		hexHash := strings.TrimSpace(kv[1])
		id, err := parseIdentity(strings.TrimSpace(kv[0]))
		if err != nil {
			return nil, fmt.Errorf("TOKEN_HASHES: %w", err)
		}
		if seen[id] {
			return nil, fmt.Errorf("duplicate device %q in TOKEN_HASHES", id)
		}
		seen[id] = true

		decoded, err := hex.DecodeString(hexHash)
		if err != nil || len(decoded) != 32 {
			return nil, fmt.Errorf("invalid sha256 hex hash for device %q", id)
		}
		var hash [32]byte
		copy(hash[:], decoded)
		if other, ok := seenHash[hash]; ok {
			return nil, fmt.Errorf("devices %q and %q in TOKEN_HASHES have the same token", other, id)
		}
		seenHash[hash] = id
		entries = append(entries, tokenEntry{identity: id, hash: hash})
	}

	return &Verifier{
		entries:  entries,
		failures: make(map[string]*failureEntry),
		order:    list.New(),
		nowFunc:  time.Now,
	}, nil
}

// GenerateToken creates a 32-byte random base64url token and its "user/role:sha256hex" config line.
func GenerateToken(device string) (token string, hashLine string, err error) {
	id, err := parseIdentity(strings.TrimSpace(device))
	if err != nil {
		return "", "", err
	}
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", "", fmt.Errorf("read random bytes: %w", err)
	}
	token = base64.RawURLEncoding.EncodeToString(buf)
	sum := sha256.Sum256([]byte(token))
	hashLine = fmt.Sprintf("%s:%s", id, hex.EncodeToString(sum[:]))
	return token, hashLine, nil
}

// Authenticate checks a bearer token in constant time and returns who it belongs to.
func (v *Verifier) Authenticate(token string) (Identity, bool) {
	if token == "" {
		return Identity{}, false
	}
	sum := sha256.Sum256([]byte(token))
	var matched Identity
	found := false
	for _, e := range v.entries {
		if subtle.ConstantTimeCompare(sum[:], e.hash[:]) == 1 {
			matched = e.identity
			found = true
		}
	}
	return matched, found
}

// HasRole reports whether user has a token with role.
func (v *Verifier) HasRole(user, role string) bool {
	for _, e := range v.entries {
		if e.identity.User == user && e.identity.Role == role {
			return true
		}
	}
	return false
}

const (
	failureWindow = time.Minute
	maxFailures   = 10
	maxFailureIPs = 10000
	sweepInterval = time.Minute
)

// IsRateLimited reports whether ip has reached the failure threshold in the last minute.
func (v *Verifier) IsRateLimited(ip string) bool {
	v.mu.Lock()
	defer v.mu.Unlock()
	now := v.nowFunc()
	recent := v.pruneLocked(ip, now)
	return len(recent) >= maxFailures
}

// RecordFailure records a failed authentication attempt for ip.
func (v *Verifier) RecordFailure(ip string) {
	v.mu.Lock()
	defer v.mu.Unlock()
	now := v.nowFunc()

	if now.Sub(v.lastSweep) >= sweepInterval {
		v.sweepExpiredLocked(now)
	}

	recent := v.pruneLocked(ip, now)
	if entry, ok := v.failures[ip]; ok {
		entry.times = append(recent, now)
		v.order.MoveToBack(entry.elem)
		return
	}

	if len(v.failures) >= maxFailureIPs {
		v.evictOldestLocked()
	}

	entry := &failureEntry{ip: ip, times: append(recent, now)}
	entry.elem = v.order.PushBack(entry)
	v.failures[ip] = entry
}

func (v *Verifier) sweepExpiredLocked(now time.Time) {
	for k := range v.failures {
		v.pruneLocked(k, now)
	}
	v.lastSweep = now
}

func (v *Verifier) evictOldestLocked() {
	front := v.order.Front()
	if front == nil {
		return
	}
	entry := front.Value.(*failureEntry)
	v.order.Remove(front)
	delete(v.failures, entry.ip)
}

func (v *Verifier) pruneLocked(ip string, now time.Time) []time.Time {
	entry, ok := v.failures[ip]
	if !ok {
		return nil
	}
	cutoff := now.Add(-failureWindow)
	kept := entry.times[:0]
	for _, t := range entry.times {
		if t.After(cutoff) {
			kept = append(kept, t)
		}
	}
	if len(kept) == 0 {
		v.order.Remove(entry.elem)
		delete(v.failures, ip)
		return nil
	}
	entry.times = kept
	return kept
}

// ClientIP extracts the client IP from CF-Connecting-IP, falling back to RemoteAddr.
func ClientIP(r *http.Request) string {
	if cf := strings.TrimSpace(r.Header.Get("CF-Connecting-IP")); cf != "" {
		return cf
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err == nil && host != "" {
		return host
	}
	return r.RemoteAddr
}

// ContextWithIdentity stores the authenticated identity on ctx.
func ContextWithIdentity(ctx context.Context, id Identity) context.Context {
	return context.WithValue(ctx, identityCtxKey, id)
}

// IdentityFromContext retrieves the authenticated identity from ctx.
func IdentityFromContext(ctx context.Context) (Identity, bool) {
	id, ok := ctx.Value(identityCtxKey).(Identity)
	return id, ok
}
