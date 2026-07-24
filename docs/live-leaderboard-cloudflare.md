# Live leaderboard on Cloudflare

## What is implemented

Koala’s existing authenticated Worker now exposes:

- `POST /v1/leaderboard/join`
- `POST /v1/leaderboard/xp-events`
- `GET /v1/leaderboard/snapshot`
- `GET /v1/leaderboard/live` (WebSocket)
- `DELETE /v1/leaderboard/membership`

The iOS app joins the signed-in account to its current weekly tier, uploads its
local exact-once XP events, caches the latest public snapshot, and listens for
new snapshots over WebSocket. It falls back to the preview rows when signed out
and to the last account-scoped cache while reconnecting.

The join request also publishes the account’s unlocked, recognized badge IDs.
Each room stores those IDs beside the public member record and includes them in
REST and WebSocket snapshots, so tapping any leaderboard profile can render the
same badge case on every connected device. Older cached snapshots decode with
an empty badge list.

## Cloudflare resources

The existing `koala-quest-api` Worker keeps its current auth, D1, R2, Workflow,
and rate-limit bindings. This feature adds:

- `LEAGUE_ROOMS`: a SQLite-backed Durable Object namespace.
- `LEADERBOARD_RATE_LIMITER`: a per-account request limiter.
- Two D1 migrations for weekly membership and the chosen public display name.

One Durable Object is addressed deterministically as:

`<ISO Monday week ID>:<league tier>`

That object owns the strongly consistent rank table, idempotent XP event table,
and hibernatable WebSockets for that week and tier. This is intentionally one
coordination unit per global tier. If the product later needs fixed groups of 21,
add a small assignment/coordinator object and include the cohort ID in the room
name.

## XP trust boundary

The app never uploads an XP total. It uploads:

- a source event ID,
- the local calendar day ID,
- the known reward kind.

The Durable Object derives the reward value, rejects events outside the active
week, deduplicates `(user, source event ID)`, and enforces the existing 80-XP
daily maximum before updating the stored total. This prevents a modified client
from directly choosing a total, although a future higher-trust anti-cheat phase
should issue server receipts for verified quests and sleep events.

Public snapshots contain a random member ID, display name, rank, XP, recognized
badge IDs, and ephemeral online state. They do not expose the account UUID,
email, auth identity, sleep score, or sleep duration. Badge IDs are validated
against Koala’s artwork allowlist, but they are still client-reported; a future
higher-trust badge system should use server-issued achievement receipts.
Account deletion removes the Durable Object member before deleting the D1
account.

## Production deployment

From `internal/quest-verification-worker`:

```sh
npm ci
npm run check
npx wrangler d1 migrations apply ACCOUNTS_DB --remote
npm run deploy
```

Apply D1 migrations before deploying the Worker because authenticated account
deletion and leaderboard requests expect the membership table to exist.
Wrangler’s declarative `exports` configuration creates and binds the
SQLite-backed `LeagueRoom` namespace during deployment.

Do not copy local `.wrangler` state to production. No new secrets are required.
The app already points at the existing account API endpoint.

## Verification after deployment

1. Sign in on two devices or simulators with different accounts.
2. Join the same tier during the same ISO week.
3. Earn XP on one device.
4. Confirm the other device reorders without manual refresh.
5. Tap both profiles and confirm their badge cases match the badges earned on
   each account.
6. Background and reopen the leaderboard; confirm the cached standings appear
   first and the status returns to **Live**.
7. Submit the same event again and confirm XP does not change.
8. Delete a test account and confirm its public row disappears.

Useful structured log events are `leaderboard_request` and
`leaderboard_error`. Monitor Worker errors, Durable Object request counts,
WebSocket connection counts, and D1 migration state after rollout.
