package vault

import (
	"fmt"
	"strings"
)

// UnifiedDiff returns a unified diff between oldText and newText with `context` lines
// of surrounding context, or "" when they are identical.
func UnifiedDiff(path, oldText, newText string, context int) string {
	oldNorm := strings.ReplaceAll(oldText, "\r\n", "\n")
	newNorm := strings.ReplaceAll(newText, "\r\n", "\n")
	if oldNorm == newNorm {
		return ""
	}
	a := strings.Split(oldNorm, "\n")
	b := strings.Split(newNorm, "\n")

	type op struct {
		kind byte // ' ', '-', '+'
		text string
		oldN int
		newN int
	}

	// Myers-like DP LCS for small-to-medium markdown files.
	m, n := len(a), len(b)
	dp := make([][]int, m+1)
	for i := range dp {
		dp[i] = make([]int, n+1)
	}
	for i := m - 1; i >= 0; i-- {
		for j := n - 1; j >= 0; j-- {
			if a[i] == b[j] {
				dp[i][j] = dp[i+1][j+1] + 1
			} else if dp[i+1][j] >= dp[i][j+1] {
				dp[i][j] = dp[i+1][j]
			} else {
				dp[i][j] = dp[i][j+1]
			}
		}
	}

	var ops []op
	i, j := 0, 0
	for i < m && j < n {
		if a[i] == b[j] {
			ops = append(ops, op{' ', a[i], i + 1, j + 1})
			i++
			j++
		} else if dp[i+1][j] >= dp[i][j+1] {
			ops = append(ops, op{'-', a[i], i + 1, j + 1})
			i++
		} else {
			ops = append(ops, op{'+', b[j], i + 1, j + 1})
			j++
		}
	}
	for i < m {
		ops = append(ops, op{'-', a[i], i + 1, j + 1})
		i++
	}
	for j < n {
		ops = append(ops, op{'+', b[j], i + 1, j + 1})
		j++
	}

	var out strings.Builder
	fmt.Fprintf(&out, "--- a/%s\n+++ b/%s\n", path, path)

	idx := 0
	for idx < len(ops) {
		if ops[idx].kind == ' ' {
			idx++
			continue
		}
		hunkStart := idx - context
		if hunkStart < 0 {
			hunkStart = 0
		}
		end := idx
		for end < len(ops) {
			if ops[end].kind != ' ' {
				end++
				continue
			}
			// Look ahead up to 2*context for another change.
			nextChange := -1
			limit := end + 2*context
			if limit >= len(ops) {
				limit = len(ops) - 1
			}
			for k := end; k <= limit; k++ {
				if ops[k].kind != ' ' {
					nextChange = k
					break
				}
			}
			if nextChange != -1 {
				end = nextChange + 1
			} else {
				break
			}
		}
		hunkEnd := end + context
		if hunkEnd > len(ops) {
			hunkEnd = len(ops)
		}

		oldStart := ops[hunkStart].oldN
		newStart := ops[hunkStart].newN
		oldCount, newCount := 0, 0
		for k := hunkStart; k < hunkEnd; k++ {
			switch ops[k].kind {
			case ' ':
				oldCount++
				newCount++
			case '-':
				oldCount++
			case '+':
				newCount++
			}
		}
		fmt.Fprintf(&out, "@@ -%d,%d +%d,%d @@\n", oldStart, oldCount, newStart, newCount)
		for k := hunkStart; k < hunkEnd; k++ {
			fmt.Fprintf(&out, "%c%s\n", ops[k].kind, ops[k].text)
		}
		idx = hunkEnd
	}
	return out.String()
}
