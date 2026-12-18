package auth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"fmt"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

type ctxKey int

const deviceCtxKey ctxKey = 1

// DeviceEntry maps a device name to its SHA-256 token hash.
type DeviceEntry struct {
	Device string
	Hash   [32]byte
}

// Verifier authenticates bearer tokens and tracks per-IP auth failures.
type Verifier struct {
	entries []DeviceEntry

	mu       sync.Mutex
	failures map[string][]time.Time
	nowFunc  func() time.Time
}

// ParseTokenHashes parses "device:sha256hex,..." into a Verifier.
func ParseTokenHashes(raw string) (*Verifier, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil, fmt.Errorf("TOKEN_HASHES is empty")
	}

	parts := strings.Split(raw, ",")
	seen := make(map[string]bool, len(parts))
	entries := make([]DeviceEntry, 0, len(parts))

	for _, part := range parts {
		part = strings.TrimSpace(part)
		if part == "" {
			return nil, fmt.Errorf("empty entry in TOKEN_HASHES")
		}
		kv := strings.SplitN(part, ":", 2)
		if len(kv) != 2 {
			return nil, fmt.Errorf("malformed TOKEN_HASHES entry %q", part)
		}
		device := strings.TrimSpace(kv[0])
		hexHash := strings.TrimSpace(kv[1])
		if device == "" {
			return nil, fmt.Errorf("empty device name in TOKEN_HASHES")
		}
		if seen[device] {
			return nil, fmt.Errorf("duplicate device %q in TOKEN_HASHES", device)
		}
		seen[device] = true

		decoded, err := hex.DecodeString(hexHash)
		if err != nil || len(decoded) != 32 {
			return nil, fmt.Errorf("invalid sha256 hex hash for device %q", device)
		}
		var hash [32]byte
		copy(hash[:], decoded)
		entries = append(entries, DeviceEntry{Device: device, Hash: hash})
	}

	return &Verifier{
		entries:  entries,
		failures: make(map[string][]time.Time),
		nowFunc:  time.Now,
	}, nil
}

// GenerateToken creates a 32-byte random base64url token and its "device:sha256hex" config line.
func GenerateToken(device string) (token string, hashLine string, err error) {
	device = strings.TrimSpace(device)
	if device == "" || strings.ContainsAny(device, ":,") {
		return "", "", fmt.Errorf("invalid device name %q", device)
	}
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", "", fmt.Errorf("read random bytes: %w", err)
	}
	token = base64.RawURLEncoding.EncodeToString(buf)
	sum := sha256.Sum256([]byte(token))
	hashLine = fmt.Sprintf("%s:%s", device, hex.EncodeToString(sum[:]))
	return token, hashLine, nil
}

// Authenticate checks a bearer token in constant time and returns the matched device name.
func (v *Verifier) Authenticate(token string) (string, bool) {
	if token == "" {
		return "", false
	}
	sum := sha256.Sum256([]byte(token))
	var matched string
	found := false
	for _, e := range v.entries {
		if subtle.ConstantTimeCompare(sum[:], e.Hash[:]) == 1 {
			matched = e.Device
			found = true
		}
	}
	return matched, found
}

const (
	failureWindow = time.Minute
	maxFailures   = 10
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
	recent := v.pruneLocked(ip, now)
	v.failures[ip] = append(recent, now)
}

func (v *Verifier) pruneLocked(ip string, now time.Time) []time.Time {
	cutoff := now.Add(-failureWindow)
	times := v.failures[ip]
	kept := times[:0]
	for _, t := range times {
		if t.After(cutoff) {
			kept = append(kept, t)
		}
	}
	if len(kept) == 0 {
		delete(v.failures, ip)
		return nil
	}
	v.failures[ip] = kept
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

// ContextWithDevice stores the authenticated device name on ctx.
func ContextWithDevice(ctx context.Context, device string) context.Context {
	return context.WithValue(ctx, deviceCtxKey, device)
}

// DeviceFromContext retrieves the authenticated device name from ctx.
func DeviceFromContext(ctx context.Context) (string, bool) {
	d, ok := ctx.Value(deviceCtxKey).(string)
	return d, ok
}
