# Koala Cloudflare API

This Worker keeps the Google Gemini credential out of the iOS app, verifies
Apple/Google account identities, stores account records and rotating sessions in
D1, and runs a daily full-database export into private R2 storage.

## Endpoints

- `GET /health`
- `POST /v1/auth/provider`
- `POST /v1/auth/refresh`
- `POST /v1/auth/logout`
- `GET /v1/account`
- `DELETE /v1/account`
- `POST /v1/leaderboard/join`
- `POST /v1/leaderboard/xp-events`
- `GET /v1/leaderboard/snapshot`
- `GET /v1/leaderboard/live`
- `DELETE /v1/leaderboard/membership`
- `POST /v1/quests/object-hunt/verify`
- `POST /v1/quests/handstand/verify`

The provider endpoint accepts an Apple or Google ID token. The Worker verifies
the token signature, issuer, audience, and expiry against the provider's public
keys before creating or returning a D1 user. Provider tokens are never stored or
logged. Refresh tokens are random, rotated on every use, and stored only as
SHA-256 hashes.

The photo verification endpoint accepts a supported target and a base64 JPEG.
The Handstand endpoint accepts the configured hold, support policy, and a base64
silent MP4. Both require the app's persistent installation UUID in
`X-Koala-Install-ID`; it is used for rate limiting only, is not authentication,
and is not logged.

## Local checks

```sh
npm install
npm run check
```

For local development, create an ignored `.dev.vars` with the secret names from
`wrangler.jsonc`, apply the D1 migration locally, then run `npm run dev`.

## Cloudflare provisioning

Wrangler authentication and real resource IDs are intentionally not committed.
Follow `docs/account-auth-cloudflare.md` from the repository root before the
first deployment. At minimum, create the `koala-accounts` D1 database, the
private `koala-accounts-backups` R2 bucket, apply migrations, configure the six
required secrets, and add a 90-day R2 lifecycle rule.

Cloudflare D1 Time Travel is also always on. The R2 Workflow is a longer-lived,
independent daily SQL export rather than a replacement for Time Travel.

The Worker never stores quest photos or videos and never includes request bodies
in its structured logs. Use a paid Google Cloud project, and do not claim zero
data retention in the app unless Google has approved ZDR for that project.
