package auth

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestParseTokenHashes(t *testing.T) {
	badInputs := []string{
		"",
		"   ",
		"phone",
		":abcd",
		"phone:nothex",
		"phone:abcd", // too short
	}
	for _, in := range badInputs {
		if _, err := ParseTokenHashes(in); err == nil {
			t.Errorf("expected error for %q, got nil", in)
		}
	}

	tok, hashLine, err := GenerateToken("phone")
	if err != nil {
		t.Fatalf("GenerateToken: %v", err)
	}
	if tok == "" || !strings.HasPrefix(hashLine, "phone:") {
		t.Fatalf("unexpected GenerateToken output: %q / %q", tok, hashLine)
	}

	v, err := ParseTokenHashes(hashLine)
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}
	dev, ok := v.Authenticate(tok)
	if !ok || dev != "phone" {
		t.Fatalf("expected phone, got %q (%v)", dev, ok)
	}
	if _, ok := v.Authenticate("wrong-token"); ok {
		t.Fatalf("expected wrong token to fail")
	}
}

func TestRateLimitBackoff(t *testing.T) {
	sum := sha256.Sum256([]byte("secret-test-token"))
	v, err := ParseTokenHashes(fmt.Sprintf("phone:%s", hex.EncodeToString(sum[:])))
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}

	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	v.nowFunc = func() time.Time { return now }

	ip := "203.0.113.10"
	for i := 0; i < 9; i++ {
		v.RecordFailure(ip)
		if v.IsRateLimited(ip) {
			t.Fatalf("rate limited too early at %d failures", i+1)
		}
	}
	v.RecordFailure(ip)
	if !v.IsRateLimited(ip) {
		t.Fatalf("expected rate limit after 10 failures")
	}

	// After 61 seconds, window expires.
	now = now.Add(61 * time.Second)
	if v.IsRateLimited(ip) {
		t.Fatalf("expected rate limit to clear after 1 minute")
	}
}

func TestClientIP(t *testing.T) {
	req := httptest.NewRequest(http.MethodPost, "/api/v1/sync", nil)
	req.RemoteAddr = "10.0.0.1:12345"
	if got := ClientIP(req); got != "10.0.0.1" {
		t.Fatalf("expected 10.0.0.1, got %q", got)
	}
	req.Header.Set("CF-Connecting-IP", "198.51.100.7")
	if got := ClientIP(req); got != "198.51.100.7" {
		t.Fatalf("expected CF-Connecting-IP, got %q", got)
	}
}

func TestFailuresMapBounded(t *testing.T) {
	sum := sha256.Sum256([]byte("secret-test-token"))
	v, err := ParseTokenHashes(fmt.Sprintf("phone:%s", hex.EncodeToString(sum[:])))
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}

	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	v.nowFunc = func() time.Time { return now }

	for i := 0; i < 200000; i++ {
		ip := fmt.Sprintf("10.%d.%d.%d", (i>>16)&0xff, (i>>8)&0xff, i&0xff)
		v.RecordFailure(ip)
	}

	v.mu.Lock()
	mapSize := len(v.failures)
	v.mu.Unlock()
	if mapSize > maxFailureIPs {
		t.Fatalf("failures map grew to %d, exceeds cap %d", mapSize, maxFailureIPs)
	}

	realIP := "198.51.100.42"
	for i := 0; i < 10; i++ {
		v.RecordFailure(realIP)
	}
	if !v.IsRateLimited(realIP) {
		t.Fatalf("expected real IP to be rate limited after 10 failures")
	}
}
