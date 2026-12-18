//go:build ignore

package main

import (
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"time"
)

func main() {
	url := flag.String("url", "http://localhost:8080/api/v1/sync", "sync endpoint URL")
	token := flag.String("token", "", "bearer token")
	rows := flag.Int("rows", 1000, "number of reminder rows to send")
	flag.Parse()

	if *token == "" {
		fmt.Fprintln(os.Stderr, "token is required")
		os.Exit(2)
	}

	type reminder struct {
		ID        string  `json:"id"`
		Title     string  `json:"title"`
		Notes     string  `json:"notes"`
		DueDate   *string `json:"due_date"`
		UpdatedAt int64   `json:"updated_at"`
	}
	type payload struct {
		Since     int64      `json:"since"`
		Device    string     `json:"device"`
		Reminders []reminder `json:"reminders"`
	}

	nowMs := time.Now().UnixMilli()
	due := "2026-12-20"
	rems := make([]reminder, *rows)
	for i := 0; i < *rows; i++ {
		rems[i] = reminder{
			ID:        fmt.Sprintf("00000000-0000-4000-8000-%012d", i+1),
			Title:     fmt.Sprintf("Load test reminder %d", i+1),
			Notes:     "Generated for sync load measurement",
			DueDate:   &due,
			UpdatedAt: nowMs + int64(i),
		}
	}

	body, err := json.Marshal(payload{Since: 0, Device: "phone", Reminders: rems})
	if err != nil {
		fmt.Fprintf(os.Stderr, "marshal: %v\n", err)
		os.Exit(1)
	}

	req, err := http.NewRequest(http.MethodPost, *url, bytes.NewReader(body))
	if err != nil {
		fmt.Fprintf(os.Stderr, "request: %v\n", err)
		os.Exit(1)
	}
	req.Header.Set("Authorization", "Bearer "+*token)
	req.Header.Set("Content-Type", "application/json")

	start := time.Now()
	resp, err := (&http.Client{Timeout: 30 * time.Second}).Do(req)
	if err != nil {
		fmt.Fprintf(os.Stderr, "do: %v\n", err)
		os.Exit(1)
	}
	defer func() { _ = resp.Body.Close() }()
	respBytes, _ := io.ReadAll(resp.Body)
	fmt.Printf("status=%d bytes=%d elapsed=%s\n", resp.StatusCode, len(respBytes), time.Since(start).Round(time.Millisecond))
	if resp.StatusCode != http.StatusOK {
		fmt.Fprintf(os.Stderr, "unexpected response: %s\n", string(respBytes))
		os.Exit(1)
	}
}
