# Koala accounts: Cloudflare and provider setup

The repository now contains the account implementation. Deployment still needs
values and capabilities owned by the Cloudflare, Google, and Apple developer
accounts.

## What is implemented

- Apple and Google ID-token verification in the Worker.
- First successful provider sign-in creates a D1 user and identity.
- Existing identities return the same user; accounts are never linked merely
  because two providers report the same email address.
- Fifteen-minute signed access tokens and rotating 30-day refresh sessions.
- Refresh tokens stored in the iOS Keychain and only SHA-256 hashes stored in D1.
- Account read, sign-out, and in-app account deletion endpoints.
- RevenueCat is identified with the Cloudflare user UUID after sign-in.
- D1 Time Travel plus a daily Workflow that exports the full SQL database to a
  private R2 bucket.

Sleep history, recordings, habits, alarms, and onboarding answers remain local
to the device. Account creation and subscription identity are supported, but
cross-device sleep-data sync is not implemented yet.

## One-time Cloudflare setup

Run these commands from `internal/quest-verification-worker`.

1. Authenticate and create the resources:

   ```sh
   npx wrangler login
   npx wrangler d1 create koala-accounts
   npx wrangler r2 bucket create koala-accounts-backups
   ```

2. Copy the D1 UUID printed by Wrangler into the `database_id` field of the
   `ACCOUNTS_DB` binding in `wrangler.jsonc`.

3. Create a Cloudflare API token scoped to this account with `D1 Write`. The
   scheduled export API requires write permission even though the result is a
   backup. Keep the token limited to the Koala Cloudflare account.

4. Configure Worker secrets:

   ```sh
   npx wrangler secret put GEMINI_API_KEY
   npx wrangler secret put GOOGLE_CLIENT_ID
   npx wrangler secret put AUTH_JWT_SECRET
   npx wrangler secret put CLOUDFLARE_ACCOUNT_ID
   npx wrangler secret put ACCOUNTS_DATABASE_ID
   npx wrangler secret put D1_REST_API_TOKEN
   ```

   `GOOGLE_CLIENT_ID` must be the Google **Web application** OAuth client ID,
   matching `GIDServerClientID` in the app. Generate `AUTH_JWT_SECRET` with at
   least 32 random bytes; do not reuse another credential. The Cloudflare
   account ID is the 32-character account identifier, while
   `ACCOUNTS_DATABASE_ID` is the D1 UUID.

5. Apply the schema and deploy:

   ```sh
   npx wrangler d1 migrations apply koala-accounts --remote
   npm run check
   npm run deploy
   ```

6. Add a 90-day lifecycle rule to the backup bucket:

   ```sh
   npx wrangler r2 bucket lifecycle add koala-accounts-backups --expire-days 90
   npx wrangler r2 bucket lifecycle list koala-accounts-backups
   ```

   Keep the bucket private (do not enable an `r2.dev` URL or public custom
   domain). Consider a short bucket-lock rule if you want protection against an
   accidental early deletion; never make the lock longer than the disclosed
   privacy retention period.

7. Verify recovery before launch:

   ```sh
   npx wrangler d1 info koala-accounts
   npx wrangler d1 time-travel info koala-accounts
   npx wrangler workflows list
   npx wrangler workflows instances list koala-accounts-d1-backup
   ```

   Confirm the D1 reports `version: production`, a backup Workflow instance
   completes, and an SQL object appears below `d1/koala-accounts/` in R2.
   Practice importing an export into a separate non-production D1 database.
   Time Travel restores overwrite the active database and should only be run
   during a deliberate recovery.

## Google Sign-In setup you must do

1. In Google Cloud Console, configure the OAuth consent screen and create:

   - an **iOS** OAuth client for bundle ID
     `com.vascodegraaff.koala.sleeptracker`;
   - a **Web application** OAuth client used as the backend/server client ID.

2. In `Config/Koala.xcconfig`, replace:

   - `GOOGLE_IOS_CLIENT_ID` with the iOS client ID;
   - `GOOGLE_SERVER_CLIENT_ID` with the Web client ID;
   - `GOOGLE_REVERSED_CLIENT_ID` with the reversed iOS client ID shown by
     Google.

3. Put the same Web client ID into the Worker secret `GOOGLE_CLIENT_ID`.
   No Google client secret is needed for this ID-token verification flow.

4. Add the test Google accounts while the consent screen is in testing mode,
   then test the redirect on a signed physical device and submit the consent
   screen for production when ready.

## Sign in with Apple setup you must do

1. In Apple Developer, open the App ID
   `com.vascodegraaff.koala.sleeptracker` and enable **Sign in with Apple** as
   the primary App ID (or deliberately group it with an existing primary).
2. Regenerate affected provisioning profiles, or let Xcode automatic signing
   regenerate them. The Xcode project and entitlement are already present.
3. For this native iOS flow, the Worker validates the Apple identity token
   against the bundle ID, so a Services ID, return URL, and Apple private key are
   not required. Those are needed later for web/Android sign-in or Apple token
   exchange flows.
4. Before production, add an Apple server-to-server notification endpoint for
   account revocation/deletion events. That endpoint is not implemented in this
   change.

## Launch checklist

- Update App Store privacy answers for user ID and optional email collection.
- Confirm the published privacy policy matches the 90-day backup lifecycle.
- Test Apple’s Hide My Email path and Google consent cancellation.
- Verify account deletion removes the D1 user, identities, and sessions.
- Decide whether account creation is optional long-term; it is currently
  optional, and local sleep data does not sync.
