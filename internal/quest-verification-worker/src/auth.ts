import {
  SignJWT,
  createRemoteJWKSet,
  jwtVerify,
  type JWTPayload,
} from "jose";

const PROVIDER_AUTH_PATH = "/v1/auth/provider";
const REFRESH_PATH = "/v1/auth/refresh";
const LOGOUT_PATH = "/v1/auth/logout";
const ACCOUNT_PATH = "/v1/account";
const AUTH_AUDIENCE = "koala-ios";
const ACCESS_TOKEN_LIFETIME_SECONDS = 15 * 60;
const REFRESH_TOKEN_LIFETIME_SECONDS = 30 * 24 * 60 * 60;
const MAX_AUTH_REQUEST_BYTES = 32_000;
const MAX_ID_TOKEN_CHARACTERS = 20_000;
const MAX_REFRESH_TOKEN_CHARACTERS = 256;

const appleJWKS = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));
const googleJWKS = createRemoteJWKSet(new URL("https://www.googleapis.com/oauth2/v3/certs"));

type AuthProvider = "apple" | "google";

interface ProviderAuthRequest {
  provider: AuthProvider;
  idToken: string;
  displayName?: string;
}

interface RefreshRequest {
  refreshToken: string;
}

interface VerifiedProviderIdentity {
  provider: AuthProvider;
  subject: string;
  email?: string;
  emailVerified: boolean;
  displayName?: string;
}

interface UserRow {
  id: string;
  email: string | null;
  display_name: string | null;
  created_at: number;
  updated_at: number;
  last_sign_in_at: number;
}

interface IdentityUserRow extends UserRow {
  identity_id: string;
}

interface SessionUserRow extends UserRow {
  session_id: string;
  session_expires_at: number;
  revoked_at: number | null;
}

interface PublicUser {
  id: string;
  email: string | null;
  display_name: string | null;
  created_at: string;
}

export interface AuthDependencies {
  verifyProviderIdentity?: (
    provider: AuthProvider,
    idToken: string,
    env: Env,
  ) => Promise<VerifiedProviderIdentity>;
  now?: () => number;
  beforeDeleteAccount?: (userId: string, env: Env) => Promise<void>;
}

export class AuthRequestError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(
    status: number,
    code: string,
    message: string,
  ) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

class AuthConfigurationError extends AuthRequestError {
  constructor(message: string) {
    super(503, "auth_not_configured", message);
  }
}

class AuthBodyTooLargeError extends Error {}

export function isAuthRoute(pathname: string): boolean {
  return pathname === PROVIDER_AUTH_PATH
    || pathname === REFRESH_PATH
    || pathname === LOGOUT_PATH
    || pathname === ACCOUNT_PATH;
}

export async function handleAuthRequest(
  request: Request,
  env: Env,
  requestId: string,
  requestStarted: number,
  dependencies: AuthDependencies = {},
): Promise<Response> {
  const pathname = new URL(request.url).pathname;
  const now = dependencies.now?.() ?? Math.floor(Date.now() / 1_000);

  try {
    if (pathname === PROVIDER_AUTH_PATH && request.method === "POST") {
      await enforceAuthRateLimit(request, env);
      const body = parseProviderAuthRequest(
        await readJSONRequest(request, MAX_AUTH_REQUEST_BYTES),
      );
      const verifyIdentity = dependencies.verifyProviderIdentity ?? verifyProviderIdentity;
      const identity = await verifyIdentity(body.provider, body.idToken, env);
      const displayName = cleanDisplayName(body.displayName) ?? identity.displayName;
      const account = await findOrCreateAccount(
        env.ACCOUNTS_DB,
        { ...identity, displayName },
        now,
      );
      const tokens = await createSession(env, account.user, request, now);

      logAuthResult(
        request,
        requestId,
        account.created ? "account_created" : "signed_in",
        account.created ? 201 : 200,
      );
      return authJSONResponse(
        {
          user: publicUser(account.user),
          tokens,
        },
        account.created ? 201 : 200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === REFRESH_PATH && request.method === "POST") {
      await enforceAuthRateLimit(request, env);
      const body = parseRefreshRequest(
        await readJSONRequest(request, MAX_AUTH_REQUEST_BYTES),
      );
      const session = await rotateSession(env, body.refreshToken, request, now);
      logAuthResult(request, requestId, "session_refreshed");
      return authJSONResponse(
        {
          user: publicUser(session.user),
          tokens: session.tokens,
        },
        200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === ACCOUNT_PATH && request.method === "GET") {
      const claims = await verifyAccessToken(request, env);
      const user = await getUser(env.ACCOUNTS_DB, claims.subject);
      if (!user) {
        throw new AuthRequestError(401, "invalid_session", "The account session is no longer valid.");
      }
      return authJSONResponse(
        { user: publicUser(user) },
        200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === LOGOUT_PATH && request.method === "POST") {
      await enforceAuthRateLimit(request, env);
      const claims = await verifyAccessToken(request, env);
      const body = parseRefreshRequest(
        await readJSONRequest(request, MAX_AUTH_REQUEST_BYTES),
      );
      const refreshHash = await sha256Base64URL(body.refreshToken);
      await env.ACCOUNTS_DB.prepare(
        `UPDATE refresh_sessions
         SET revoked_at = ?, last_used_at = ?
         WHERE user_id = ? AND refresh_token_hash = ? AND revoked_at IS NULL`,
      ).bind(now, now, claims.subject, refreshHash).run();
      logAuthResult(request, requestId, "signed_out");
      return new Response(null, {
        status: 204,
        headers: securityHeaders(requestId),
      });
    }

    if (pathname === ACCOUNT_PATH && request.method === "DELETE") {
      const claims = await verifyAccessToken(request, env);
      await dependencies.beforeDeleteAccount?.(claims.subject, env);
      await env.ACCOUNTS_DB.batch([
        env.ACCOUNTS_DB.prepare("DELETE FROM refresh_sessions WHERE user_id = ?")
          .bind(claims.subject),
        env.ACCOUNTS_DB.prepare("DELETE FROM auth_identities WHERE user_id = ?")
          .bind(claims.subject),
        env.ACCOUNTS_DB.prepare("DELETE FROM users WHERE id = ?")
          .bind(claims.subject),
      ]);
      logAuthResult(request, requestId, "account_deleted");
      return new Response(null, {
        status: 204,
        headers: securityHeaders(requestId),
      });
    }

    return authJSONResponse(
      { error: "Not found", code: "not_found", request_id: requestId },
      404,
      requestId,
      requestStarted,
    );
  } catch (error) {
    if (error instanceof AuthRequestError) {
      logAuthResult(request, requestId, error.code, error.status);
      return authJSONResponse(
        {
          error: error.message,
          code: error.code,
          request_id: requestId,
        },
        error.status,
        requestId,
        requestStarted,
      );
    }

    if (error instanceof AuthBodyTooLargeError) {
      logAuthResult(request, requestId, "request_too_large", 413);
      return authJSONResponse(
        {
          error: "The authentication request is too large.",
          code: "request_too_large",
          request_id: requestId,
        },
        413,
        requestId,
        requestStarted,
      );
    }

    console.error(JSON.stringify({
      event: "account_auth_error",
      request_id: requestId,
      result: "internal_error",
      path: pathname,
      error_name: error instanceof Error ? error.name : "UnknownError",
    }));
    return authJSONResponse(
      {
        error: "Account service is temporarily unavailable.",
        code: "internal_error",
        request_id: requestId,
      },
      503,
      requestId,
      requestStarted,
    );
  }
}

async function enforceAuthRateLimit(request: Request, env: Env): Promise<void> {
  const installationId = request.headers.get("X-Koala-Install-ID")?.trim();
  if (!installationId || !isUUID(installationId)) {
    throw new AuthRequestError(
      400,
      "invalid_installation",
      "A valid installation identifier is required.",
    );
  }

  const result = await env.AUTH_RATE_LIMITER.limit({
    key: installationId.toLowerCase(),
  });
  if (!result.success) {
    throw new AuthRequestError(
      429,
      "rate_limited",
      "Too many account requests. Please wait and try again.",
    );
  }
}

async function verifyProviderIdentity(
  provider: AuthProvider,
  idToken: string,
  env: Env,
): Promise<VerifiedProviderIdentity> {
  try {
    if (provider === "apple") {
      const audience = configuredValue(env.APPLE_CLIENT_ID, "APPLE_CLIENT_ID");
      const { payload } = await jwtVerify(idToken, appleJWKS, {
        algorithms: ["RS256"],
        issuer: "https://appleid.apple.com",
        audience,
        clockTolerance: 5,
      });
      return identityFromClaims(provider, payload);
    }

    const audience = configuredValue(env.GOOGLE_CLIENT_ID, "GOOGLE_CLIENT_ID");
    const { payload } = await jwtVerify(idToken, googleJWKS, {
      algorithms: ["RS256"],
      issuer: ["accounts.google.com", "https://accounts.google.com"],
      audience,
      clockTolerance: 5,
    });
    return identityFromClaims(provider, payload);
  } catch (error) {
    if (error instanceof AuthConfigurationError) {
      throw error;
    }
    throw new AuthRequestError(
      401,
      "invalid_provider_token",
      "The identity provider could not verify this sign-in.",
    );
  }
}

function identityFromClaims(
  provider: AuthProvider,
  payload: JWTPayload,
): VerifiedProviderIdentity {
  const subject = typeof payload.sub === "string" ? payload.sub.trim() : "";
  if (!subject || subject.length > 255) {
    throw new AuthRequestError(
      401,
      "invalid_provider_token",
      "The identity provider could not verify this sign-in.",
    );
  }

  const email = cleanEmail(payload.email);
  const emailVerified = claimIsTrue(payload.email_verified);
  const displayName = cleanDisplayName(payload.name);
  return {
    provider,
    subject,
    email: emailVerified ? email : undefined,
    emailVerified,
    displayName,
  };
}

async function findOrCreateAccount(
  database: D1Database,
  identity: VerifiedProviderIdentity,
  now: number,
): Promise<{ user: UserRow; created: boolean }> {
  const existing = await database.prepare(
    `SELECT
       i.id AS identity_id,
       u.id,
       u.email,
       u.display_name,
       u.created_at,
       u.updated_at,
       u.last_sign_in_at
     FROM auth_identities i
     JOIN users u ON u.id = i.user_id
     WHERE i.provider = ? AND i.provider_subject = ?
     LIMIT 1`,
  ).bind(identity.provider, identity.subject).first<IdentityUserRow>();

  if (existing) {
    await database.batch([
      database.prepare(
        `UPDATE auth_identities
         SET email = ?, email_verified = ?, updated_at = ?
         WHERE id = ?`,
      ).bind(
        identity.email ?? null,
        identity.emailVerified ? 1 : 0,
        now,
        existing.identity_id,
      ),
      database.prepare(
        `UPDATE users
         SET email = COALESCE(email, ?),
             display_name = COALESCE(display_name, ?),
             updated_at = ?,
             last_sign_in_at = ?
         WHERE id = ?`,
      ).bind(
        identity.email ?? null,
        identity.displayName ?? null,
        now,
        now,
        existing.id,
      ),
    ]);
    return {
      user: {
        ...existing,
        email: existing.email ?? identity.email ?? null,
        display_name: existing.display_name ?? identity.displayName ?? null,
        updated_at: now,
        last_sign_in_at: now,
      },
      created: false,
    };
  }

  const userId = crypto.randomUUID();
  const identityId = crypto.randomUUID();
  const user: UserRow = {
    id: userId,
    email: identity.email ?? null,
    display_name: identity.displayName ?? null,
    created_at: now,
    updated_at: now,
    last_sign_in_at: now,
  };

  try {
    await database.batch([
      database.prepare(
        `INSERT INTO users
         (id, email, display_name, created_at, updated_at, last_sign_in_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      ).bind(
        user.id,
        user.email,
        user.display_name,
        user.created_at,
        user.updated_at,
        user.last_sign_in_at,
      ),
      database.prepare(
        `INSERT INTO auth_identities
         (id, user_id, provider, provider_subject, email, email_verified, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      ).bind(
        identityId,
        user.id,
        identity.provider,
        identity.subject,
        identity.email ?? null,
        identity.emailVerified ? 1 : 0,
        now,
        now,
      ),
    ]);
    return { user, created: true };
  } catch {
    // A simultaneous first sign-in can win the unique provider/subject insert.
    // Resolve that benign race by loading the winner rather than creating a duplicate.
    const winner = await database.prepare(
      `SELECT
         i.id AS identity_id,
         u.id,
         u.email,
         u.display_name,
         u.created_at,
         u.updated_at,
         u.last_sign_in_at
       FROM auth_identities i
       JOIN users u ON u.id = i.user_id
       WHERE i.provider = ? AND i.provider_subject = ?
       LIMIT 1`,
    ).bind(identity.provider, identity.subject).first<IdentityUserRow>();
    if (winner) {
      return { user: winner, created: false };
    }
    throw new Error("Account creation failed");
  }
}

async function createSession(
  env: Env,
  user: UserRow,
  request: Request,
  now: number,
): Promise<{
  access_token: string;
  refresh_token: string;
  token_type: "Bearer";
  expires_in: number;
}> {
  validateAuthConfiguration(env);
  const refreshToken = randomBase64URL(32);
  const refreshHash = await sha256Base64URL(refreshToken);
  const sessionId = crypto.randomUUID();
  const installationId = request.headers.get("X-Koala-Install-ID")!.toLowerCase();

  await env.ACCOUNTS_DB.batch([
    env.ACCOUNTS_DB.prepare(
      `INSERT INTO refresh_sessions
       (id, user_id, refresh_token_hash, installation_id, created_at, expires_at, last_used_at)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
    ).bind(
      sessionId,
      user.id,
      refreshHash,
      installationId,
      now,
      now + REFRESH_TOKEN_LIFETIME_SECONDS,
      now,
    ),
    env.ACCOUNTS_DB.prepare(
      `DELETE FROM refresh_sessions
       WHERE expires_at < ? OR (revoked_at IS NOT NULL AND revoked_at < ?)`,
    ).bind(now, now - (7 * 24 * 60 * 60)),
  ]);

  return {
    access_token: await signAccessToken(user.id, sessionId, env, now),
    refresh_token: refreshToken,
    token_type: "Bearer",
    expires_in: ACCESS_TOKEN_LIFETIME_SECONDS,
  };
}

async function rotateSession(
  env: Env,
  refreshToken: string,
  request: Request,
  now: number,
): Promise<{
  user: UserRow;
  tokens: {
    access_token: string;
    refresh_token: string;
    token_type: "Bearer";
    expires_in: number;
  };
}> {
  validateAuthConfiguration(env);
  const currentHash = await sha256Base64URL(refreshToken);
  const row = await env.ACCOUNTS_DB.prepare(
    `SELECT
       s.id AS session_id,
       s.expires_at AS session_expires_at,
       s.revoked_at,
       u.id,
       u.email,
       u.display_name,
       u.created_at,
       u.updated_at,
       u.last_sign_in_at
     FROM refresh_sessions s
     JOIN users u ON u.id = s.user_id
     WHERE s.refresh_token_hash = ?
     LIMIT 1`,
  ).bind(currentHash).first<SessionUserRow>();

  if (!row || row.revoked_at !== null || row.session_expires_at <= now) {
    throw new AuthRequestError(
      401,
      "invalid_refresh_token",
      "Please sign in again to continue.",
    );
  }

  const nextRefreshToken = randomBase64URL(32);
  const nextHash = await sha256Base64URL(nextRefreshToken);
  const installationId = request.headers.get("X-Koala-Install-ID")!.toLowerCase();
  const update = await env.ACCOUNTS_DB.prepare(
    `UPDATE refresh_sessions
     SET refresh_token_hash = ?,
         installation_id = ?,
         expires_at = ?,
         last_used_at = ?
     WHERE id = ? AND refresh_token_hash = ? AND revoked_at IS NULL`,
  ).bind(
    nextHash,
    installationId,
    now + REFRESH_TOKEN_LIFETIME_SECONDS,
    now,
    row.session_id,
    currentHash,
  ).run();

  if (update.meta.changes !== 1) {
    throw new AuthRequestError(
      401,
      "invalid_refresh_token",
      "Please sign in again to continue.",
    );
  }

  return {
    user: row,
    tokens: {
      access_token: await signAccessToken(row.id, row.session_id, env, now),
      refresh_token: nextRefreshToken,
      token_type: "Bearer",
      expires_in: ACCESS_TOKEN_LIFETIME_SECONDS,
    },
  };
}

async function signAccessToken(
  userId: string,
  sessionId: string,
  env: Env,
  now: number,
): Promise<string> {
  const secret = configuredSecret(env.AUTH_JWT_SECRET, "AUTH_JWT_SECRET");
  const issuer = configuredValue(env.AUTH_ISSUER, "AUTH_ISSUER");
  return new SignJWT({ sid: sessionId })
    .setProtectedHeader({ alg: "HS256", typ: "JWT" })
    .setSubject(userId)
    .setIssuer(issuer)
    .setAudience(AUTH_AUDIENCE)
    .setJti(crypto.randomUUID())
    .setIssuedAt(now)
    .setExpirationTime(now + ACCESS_TOKEN_LIFETIME_SECONDS)
    .sign(new TextEncoder().encode(secret));
}

export async function verifyAccessToken(
  request: Request,
  env: Env,
): Promise<{ subject: string }> {
  validateAuthConfiguration(env);
  const authorization = request.headers.get("Authorization") ?? "";
  const match = /^Bearer ([A-Za-z0-9._~-]+)$/.exec(authorization);
  if (!match) {
    throw new AuthRequestError(401, "missing_access_token", "Sign in is required.");
  }

  try {
    const result = await jwtVerify(
      match[1],
      new TextEncoder().encode(env.AUTH_JWT_SECRET),
      {
        algorithms: ["HS256"],
        issuer: env.AUTH_ISSUER,
        audience: AUTH_AUDIENCE,
        clockTolerance: 5,
      },
    );
    const subject = result.payload.sub;
    if (typeof subject !== "string" || !isUUID(subject)) {
      throw new Error("Invalid subject");
    }
    return { subject };
  } catch {
    throw new AuthRequestError(
      401,
      "invalid_access_token",
      "Please sign in again to continue.",
    );
  }
}

async function getUser(database: D1Database, userId: string): Promise<UserRow | null> {
  return database.prepare(
    `SELECT id, email, display_name, created_at, updated_at, last_sign_in_at
     FROM users
     WHERE id = ?
     LIMIT 1`,
  ).bind(userId).first<UserRow>();
}

function publicUser(user: UserRow): PublicUser {
  return {
    id: user.id,
    email: user.email,
    display_name: user.display_name,
    created_at: new Date(user.created_at * 1_000).toISOString(),
  };
}

async function readJSONRequest(
  request: Request,
  maximumBytes: number,
): Promise<string> {
  const contentType = request.headers.get("Content-Type")?.toLowerCase() ?? "";
  if (!contentType.startsWith("application/json")) {
    throw new AuthRequestError(
      415,
      "unsupported_content_type",
      "Content-Type must be application/json.",
    );
  }

  const contentLength = Number(request.headers.get("Content-Length") ?? "0");
  if (Number.isFinite(contentLength) && contentLength > maximumBytes) {
    throw new AuthBodyTooLargeError();
  }
  if (!request.body) return "";

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > maximumBytes) {
        await reader.cancel("Body too large");
        throw new AuthBodyTooLargeError();
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const combined = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(combined);
}

function parseProviderAuthRequest(rawBody: string): ProviderAuthRequest {
  const value = parseJSONObject(rawBody);
  const provider = value.provider;
  const idToken = value.id_token;
  const displayName = value.display_name;
  if (
    (provider !== "apple" && provider !== "google")
    || typeof idToken !== "string"
    || idToken.length < 32
    || idToken.length > MAX_ID_TOKEN_CHARACTERS
    || (displayName !== undefined && typeof displayName !== "string")
  ) {
    throw new AuthRequestError(
      400,
      "invalid_request",
      "The provider sign-in request is invalid.",
    );
  }

  return {
    provider,
    idToken,
    displayName: cleanDisplayName(displayName),
  };
}

function parseRefreshRequest(rawBody: string): RefreshRequest {
  const value = parseJSONObject(rawBody);
  const refreshToken = value.refresh_token;
  if (
    typeof refreshToken !== "string"
    || refreshToken.length < 32
    || refreshToken.length > MAX_REFRESH_TOKEN_CHARACTERS
    || !/^[A-Za-z0-9_-]+$/.test(refreshToken)
  ) {
    throw new AuthRequestError(
      400,
      "invalid_request",
      "The session request is invalid.",
    );
  }
  return { refreshToken };
}

function parseJSONObject(rawBody: string): Record<string, unknown> {
  let value: unknown;
  try {
    value = JSON.parse(rawBody);
  } catch {
    throw new AuthRequestError(400, "invalid_json", "The request body is not valid JSON.");
  }
  if (!isRecord(value)) {
    throw new AuthRequestError(400, "invalid_request", "The request body must be an object.");
  }
  return value;
}

function validateAuthConfiguration(env: Env): void {
  configuredSecret(env.AUTH_JWT_SECRET, "AUTH_JWT_SECRET");
  configuredValue(env.AUTH_ISSUER, "AUTH_ISSUER");
}

function configuredSecret(value: string, name: string): string {
  const configured = configuredValue(value, name);
  if (new TextEncoder().encode(configured).byteLength < 32) {
    throw new AuthConfigurationError(`${name} is not configured securely.`);
  }
  return configured;
}

function configuredValue(value: string, name: string): string {
  const trimmed = value?.trim();
  if (!trimmed || trimmed.includes("REPLACE")) {
    throw new AuthConfigurationError(`${name} is not configured.`);
  }
  return trimmed;
}

function cleanEmail(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const normalized = value.trim().toLowerCase();
  if (
    normalized.length < 3
    || normalized.length > 254
    || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalized)
  ) {
    return undefined;
  }
  return normalized;
}

function cleanDisplayName(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const cleaned = value.replace(/\s+/g, " ").trim();
  if (!cleaned) return undefined;
  return cleaned.slice(0, 80);
}

function claimIsTrue(value: unknown): boolean {
  return value === true || value === "true";
}

function randomBase64URL(byteCount: number): string {
  const bytes = new Uint8Array(byteCount);
  crypto.getRandomValues(bytes);
  return base64URL(bytes);
}

async function sha256Base64URL(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(value),
  );
  return base64URL(new Uint8Array(digest));
}

function base64URL(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function authJSONResponse(
  body: unknown,
  status: number,
  requestId: string,
  requestStarted: number,
): Response {
  return Response.json(body, {
    status,
    headers: {
      ...securityHeaders(requestId),
      "Content-Type": "application/json; charset=utf-8",
      "Server-Timing": `worker;dur=${(performance.now() - requestStarted).toFixed(1)}`,
    },
  });
}

function securityHeaders(requestId: string): Record<string, string> {
  return {
    "Cache-Control": "no-store",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Request-ID": requestId,
  };
}

function logAuthResult(
  request: Request,
  requestId: string,
  result: string,
  status = 200,
): void {
  console.log(JSON.stringify({
    event: "account_auth",
    request_id: requestId,
    result,
    status,
    path: new URL(request.url).pathname,
    colo: request.cf?.colo,
    country: request.cf?.country,
  }));
}

function isUUID(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export const authTesting = {
  claimIsTrue,
  cleanDisplayName,
  cleanEmail,
  identityFromClaims,
  parseProviderAuthRequest,
  parseRefreshRequest,
  sha256Base64URL,
};
