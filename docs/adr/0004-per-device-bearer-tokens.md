# 4. Per-device bearer tokens

Date: 2026-12-18

## Status

Accepted

## Context

The system has one user and two types of clients (the phone app and the laptop vault sync CLI). Clients run background sync jobs unattended, and a lost phone must be revocable without disrupting the laptop or requiring an interactive login flow.

## Decision

Authenticate every `POST /api/v1/sync` request with an `Authorization: Bearer <token>` header. Each device gets its own 32-byte random token (base64url-encoded), generated via `tasksd token <device>`. The server receives only `TOKEN_HASHES` (`<device>:<sha256hex>,...`) via environment variables, hashes incoming tokens with SHA-256, compares against all configured entries in constant time, and binds the matched device name to the request context. Only the `vault` device is permitted to write `habits` definitions.

## Consequences

- No user database, login UI, or OAuth session refresh logic is needed.
- A compromised or lost device is revoked immediately by removing its hash from `TOKEN_HASHES` and restarting `tasksd`.
- Tokens never appear in server config or logs; only SHA-256 hashes are stored on the server.

## Alternatives considered

- **Keycloak / OIDC**: Appropriate for multi-user applications, but excessive operational overhead for two personal devices.
- **Single shared API key**: Cannot distinguish `phone` from `vault` to enforce habit-ownership rules, and revoking one device forces reconfiguring all others.
