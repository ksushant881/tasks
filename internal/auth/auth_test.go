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

var (
	hashA = strings.Repeat("aa", 32)
	hashB = strings.Repeat("bb", 32)
)

func TestIdentities(t *testing.T) {
	sum := sha256.Sum256([]byte("secret-test-token"))
	hash := hex.EncodeToString(sum[:])
	for name, want := range map[string]Identity{
		"phone":           {User: "u1", Role: RolePhone},
		"vault":           {User: "u1", Role: RoleVault},
		"u2/sheet":        {User: "u2", Role: RoleSheet},
		"u1/phone-iphone": {User: "u1", Role: RolePhone, Label: "iphone"},
	} {
		// A second phone of the same user is fine when its label differs.
		v, err := ParseTokenHashes(name + ":" + hash + ",u1/phone-other:" + hashB)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		got, ok := v.Authenticate("secret-test-token")
		if !ok || got != want {
			t.Errorf("%s: got %+v (%v), want %+v", name, got, ok, want)
		}
	}

	v, err := ParseTokenHashes("u1/vault:" + hashA + ",u2/phone:" + hashB)
	if err != nil {
		t.Fatal(err)
	}
	if !v.HasRole("u1", RoleVault) || v.HasRole("u2", RoleVault) || v.HasRole("u1", RolePhone) {
		t.Error("HasRole must match the user and the role together")
	}
}

func TestParseTokenHashes(t *testing.T) {
	badInputs := []string{
		"",
		"   ",
		"phone",
		":abcd",
		"phone:nothex",
		"phone:abcd", // too short
		"laptop:" + hashA,
		"U1/phone:" + hashA,
		"u1/:" + hashA,
		"u1/phone-:" + hashA,
		"abcdefghijklmnopq/phone:" + hashA, // user longer than 16
		"phone:" + hashA + ",u1/phone:" + hashB,
		"u1/phone:" + hashA + ",u2/phone:" + hashA, // same token twice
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
	if tok == "" || !strings.HasPrefix(hashLine, "u1/phone:") {
		t.Fatalf("unexpected GenerateToken output: %q / %q", tok, hashLine)
	}

	v, err := ParseTokenHashes(hashLine)
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}
	dev, ok := v.Authenticate(tok)
	if !ok || dev != (Identity{User: "u1", Role: RolePhone}) {
		t.Fatalf("expected u1/phone, got %q (%v)", dev, ok)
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
