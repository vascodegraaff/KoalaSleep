import assert from "node:assert/strict";
import test from "node:test";

import { handleRequest, testing } from "../src/index.ts";
import { authTesting, handleAuthRequest } from "../src/auth.ts";

const installId = "52caa773-9c0c-4d92-89ed-b60d793dc15c";
const jpegBase64 = `/9j/${"A".repeat(128)}`;
const videoBase64 = `AAAA${"B".repeat(2_048)}`;

function rateLimiter(success = true) {
  return { limit: async () => ({ success }) };
}

function environment(overrides = {}) {
  return {
    GEMINI_API_KEY: "test-secret",
    INSTALLATION_RATE_LIMITER: rateLimiter(),
    SERVICE_RATE_LIMITER: rateLimiter(),
    ...overrides,
  };
}

function verificationRequest(body = {}) {
  return new Request("https://quests.example.test/v1/quests/object-hunt/verify", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Koala-Install-ID": installId,
    },
    body: JSON.stringify({
      target: "mug",
      image_base64: jpegBase64,
      ...body,
    }),
  });
}

function handstandVerificationRequest(body = {}) {
  return new Request("https://quests.example.test/v1/quests/handstand/verify", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Koala-Install-ID": installId,
    },
    body: JSON.stringify({
      hold_duration_seconds: 10,
      support_policy: "wall_supported",
      video_base64: videoBase64,
      ...body,
    }),
  });
}

class FakePreparedStatement {
  constructor(database, sql, args = []) {
    this.database = database;
    this.sql = sql;
    this.args = args;
  }

  bind(...args) {
    return new FakePreparedStatement(this.database, this.sql, args);
  }

  first() {
    return this.database.first(this.sql, this.args);
  }

  run() {
    return this.database.run(this.sql, this.args);
  }
}

class FakeAccountsDatabase {
  constructor() {
    this.users = new Map();
    this.identities = new Map();
    this.sessions = new Map();
  }

  prepare(sql) {
    return new FakePreparedStatement(this, sql);
  }

  async batch(statements) {
    const results = [];
    for (const statement of statements) {
      results.push(await statement.run());
    }
    return results;
  }

  async first(sql, args) {
    if (sql.includes("FROM auth_identities")) {
      const identity = this.identities.get(`${args[0]}:${args[1]}`);
      if (!identity) return null;
      const user = this.users.get(identity.user_id);
      return { identity_id: identity.id, ...user };
    }
    if (sql.includes("FROM users")) {
      return this.users.get(args[0]) ?? null;
    }
    return null;
  }

  async run(sql, args) {
    if (sql.includes("INSERT INTO users")) {
      const [id, email, displayName, createdAt, updatedAt, lastSignInAt] = args;
      this.users.set(id, {
        id,
        email,
        display_name: displayName,
        created_at: createdAt,
        updated_at: updatedAt,
        last_sign_in_at: lastSignInAt,
      });
      return changed(1);
    }
    if (sql.includes("INSERT INTO auth_identities")) {
      const [
        id,
        userId,
        provider,
        providerSubject,
        email,
        emailVerified,
        createdAt,
        updatedAt,
      ] = args;
      this.identities.set(`${provider}:${providerSubject}`, {
        id,
        user_id: userId,
        provider,
        provider_subject: providerSubject,
        email,
        email_verified: emailVerified,
        created_at: createdAt,
        updated_at: updatedAt,
      });
      return changed(1);
    }
    if (sql.includes("INSERT INTO refresh_sessions")) {
      const [
        id,
        userId,
        refreshTokenHash,
        installationId,
        createdAt,
        expiresAt,
        lastUsedAt,
      ] = args;
      this.sessions.set(id, {
        id,
        user_id: userId,
        refresh_token_hash: refreshTokenHash,
        installation_id: installationId,
        created_at: createdAt,
        expires_at: expiresAt,
        last_used_at: lastUsedAt,
        revoked_at: null,
      });
      return changed(1);
    }
    if (sql.includes("UPDATE auth_identities")) {
      const [email, emailVerified, updatedAt, id] = args;
      const identity = [...this.identities.values()].find((item) => item.id === id);
      identity.email = email;
      identity.email_verified = emailVerified;
      identity.updated_at = updatedAt;
      return changed(identity ? 1 : 0);
    }
    if (sql.includes("UPDATE users")) {
      const [email, displayName, updatedAt, lastSignInAt, id] = args;
      const user = this.users.get(id);
      if (!user) return changed(0);
      user.email ??= email;
      user.display_name ??= displayName;
      user.updated_at = updatedAt;
      user.last_sign_in_at = lastSignInAt;
      return changed(1);
    }
    return changed(0);
  }
}

function changed(changes) {
  return { success: true, meta: { changes } };
}

function authEnvironment(database) {
  return {
    ACCOUNTS_DB: database,
    AUTH_RATE_LIMITER: rateLimiter(),
    APPLE_CLIENT_ID: "com.vascodegraaff.koala.sleeptracker",
    GOOGLE_CLIENT_ID: "google-server-client.apps.googleusercontent.com",
    AUTH_ISSUER: "https://accounts.example.test",
    AUTH_JWT_SECRET: "test-secret-that-is-at-least-thirty-two-bytes-long",
  };
}

function providerAuthRequest(provider = "apple") {
  return new Request("https://accounts.example.test/v1/auth/provider", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Koala-Install-ID": installId,
    },
    body: JSON.stringify({
      provider,
      id_token: "provider-token-with-more-than-thirty-two-characters",
      display_name: "Ada Koala",
    }),
  });
}

test("health endpoint does not reveal configuration", async () => {
  const response = await handleRequest(
    new Request("https://quests.example.test/health"),
    environment(),
  );

  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    ok: true,
    service: "koala-quest-api",
  });
  assert.equal(response.headers.get("Cache-Control"), "no-store");
});

test("provider sign-in creates one durable account and stores only a refresh-token hash", async () => {
  const database = new FakeAccountsDatabase();
  const environment = authEnvironment(database);
  const dependencies = {
    now: () => 1_800_000_000,
    verifyProviderIdentity: async (provider) => ({
      provider,
      subject: "provider-user-123",
      email: "ada@example.test",
      emailVerified: true,
      displayName: "Ada Koala",
    }),
  };

  const created = await handleAuthRequest(
    providerAuthRequest(),
    environment,
    "request-1",
    performance.now(),
    dependencies,
  );
  assert.equal(created.status, 201);
  const createdBody = await created.json();
  assert.equal(createdBody.user.email, "ada@example.test");
  assert.equal(createdBody.user.display_name, "Ada Koala");
  assert.equal(database.users.size, 1);
  assert.equal(database.identities.size, 1);
  assert.equal(database.sessions.size, 1);

  const storedSession = [...database.sessions.values()][0];
  assert.notEqual(storedSession.refresh_token_hash, createdBody.tokens.refresh_token);
  assert.equal(storedSession.refresh_token_hash.length, 43);
  assert.equal(
    JSON.stringify([...database.identities.values()]).includes("provider-token-with"),
    false,
  );

  const returned = await handleAuthRequest(
    providerAuthRequest(),
    environment,
    "request-2",
    performance.now(),
    dependencies,
  );
  assert.equal(returned.status, 200);
  assert.equal((await returned.json()).user.id, createdBody.user.id);
  assert.equal(database.users.size, 1);
});

test("auth request parsing rejects unknown providers and invalid refresh tokens", () => {
  assert.throws(
    () => authTesting.parseProviderAuthRequest(JSON.stringify({
      provider: "password",
      id_token: "provider-token-with-more-than-thirty-two-characters",
    })),
    /invalid/i,
  );
  assert.throws(
    () => authTesting.parseRefreshRequest(JSON.stringify({
      refresh_token: "short",
    })),
    /invalid/i,
  );
});

test("valid Quest request uses Gemini image input and structured output", async () => {
  let upstreamRequest;
  const fakeFetch = async (input, init) => {
    upstreamRequest = { input, init };
    return Response.json({
      candidates: [{
        content: {
          parts: [{
            text: JSON.stringify({
            is_match: true,
            detected_object: "ceramic coffee mug",
            confidence: 0.96,
            reason: "A mug is clearly visible.",
            }),
          }],
        },
      }],
    });
  };

  const response = await handleRequest(
    verificationRequest(),
    environment(),
    fakeFetch,
  );

  assert.equal(response.status, 200);
  const responseBody = await response.json();
  assert.equal(responseBody.status, "matched");
  assert.equal(responseBody.description, "ceramic coffee mug");
  assert.ok(responseBody.request_id);

  assert.equal(
    upstreamRequest.input,
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-lite:generateContent",
  );
  assert.equal(upstreamRequest.init.headers["x-goog-api-key"], "test-secret");
  assert.equal(upstreamRequest.init.headers.Authorization, undefined);
  const upstreamBody = JSON.parse(upstreamRequest.init.body);
  assert.match(upstreamBody.contents[0].parts[0].text, /requested target is: Coffee Mug/);
  assert.deepEqual(upstreamBody.contents[0].parts[1].inlineData, {
    mimeType: "image/jpeg",
    data: jpegBase64,
  });
  assert.equal(upstreamBody.generationConfig.responseMimeType, "application/json");
  assert.equal(upstreamBody.generationConfig.responseSchema.type, "OBJECT");
  assert.equal(upstreamBody.generationConfig.thinkingConfig.thinkingLevel, "minimal");
  assert.equal(upstreamBody.model, undefined);
  assert.equal(upstreamBody.provider, undefined);
});

test("model rejection remains a retryable Quest failure", async () => {
  const fakeFetch = async () => Response.json({
    candidates: [{
      content: {
        parts: [{
          text: "```json\n{\"is_match\":false,\"detected_object\":\"bowl\",\"confidence\":0.91,\"reason\":\"No mug is visible.\"}\n```",
        }],
      },
    }],
  });

  const response = await handleRequest(
    verificationRequest(),
    environment(),
    fakeFetch,
  );

  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.status, "not_matched");
  assert.equal(body.reason, "No mug is visible.");
});

test("unsupported targets are rejected before calling Gemini", async () => {
  let fetchCalled = false;
  const response = await handleRequest(
    verificationRequest({ target: "car" }),
    environment(),
    async () => {
      fetchCalled = true;
      return new Response();
    },
  );

  assert.equal(response.status, 400);
  assert.equal(fetchCalled, false);
});

test("the expanded household object catalog is accepted", async () => {
  let upstreamPrompt = "";
  const response = await handleRequest(
    verificationRequest({ target: "toothbrush" }),
    environment(),
    async (_input, init) => {
      const body = JSON.parse(init.body);
      upstreamPrompt = body.contents[0].parts[0].text;
      return Response.json({
        candidates: [{
          content: {
            parts: [{
              text: JSON.stringify({
                is_match: true,
                detected_object: "manual toothbrush",
                confidence: 0.97,
                reason: "A toothbrush is visible.",
              }),
            }],
          },
        }],
      });
    },
  );

  assert.equal(response.status, 200);
  assert.match(upstreamPrompt, /requested target is: Toothbrush/);
});

test("made bed uses task-specific verification guidance", async () => {
  const requestBody = testing.buildGeminiRequest({
    target: "made_bed",
    image_base64: jpegBase64,
  });
  const prompt = requestBody.contents[0].parts[0].text;

  assert.match(prompt, /requested target is: Made Bed/);
  assert.match(prompt, /sheet, blanket, or duvet is pulled into place/);
  assert.match(prompt, /Reject a merely visible bed/);
  assert.match(prompt, /partial\/unclear view that cannot prove the task was completed/);
});

test("made bed rejects an uncertain positive instead of passing open", async () => {
  const response = await handleRequest(
    verificationRequest({ target: "made_bed" }),
    environment(),
    async () => Response.json({
      candidates: [{
        content: {
          parts: [{
            text: JSON.stringify({
              is_match: true,
              detected_object: "part of a bed",
              confidence: 0.61,
              reason: "Only part of the bedding is visible.",
            }),
          }],
        },
      }],
    }),
  );

  assert.equal(response.status, 200);
  assert.equal((await response.json()).status, "not_matched");
});

test("Handstand request sends a silent MP4 to Gemini with timed guidance", async () => {
  let upstreamBody;
  const response = await handleRequest(
    handstandVerificationRequest(),
    environment(),
    async (_input, init) => {
      upstreamBody = JSON.parse(init.body);
      return Response.json({
        candidates: [{
          content: {
            parts: [{
              text: JSON.stringify({
                is_match: true,
                detected_object: "wall-supported handstand",
                confidence: 0.94,
                reason: "The complete hold is visible.",
              }),
            }],
          },
        }],
      });
    },
  );

  assert.equal(response.status, 200);
  assert.equal((await response.json()).status, "matched");
  assert.match(upstreamBody.contents[0].parts[0].text, /required hold is 10 seconds/);
  assert.match(upstreamBody.contents[0].parts[0].text, /one continuous, silent video/);
  assert.deepEqual(upstreamBody.contents[0].parts[1].inlineData, {
    mimeType: "video/mp4",
    data: videoBase64,
  });
});

test("Handstand rejects malformed video requests before Gemini", async () => {
  let fetchCalled = false;
  const response = await handleRequest(
    handstandVerificationRequest({ video_base64: "too-small" }),
    environment(),
    async () => {
      fetchCalled = true;
      return new Response();
    },
  );

  assert.equal(response.status, 400);
  assert.equal(fetchCalled, false);
});

test("installation limit returns unavailable without calling Gemini", async () => {
  let fetchCalled = false;
  const response = await handleRequest(
    verificationRequest(),
    environment({ INSTALLATION_RATE_LIMITER: rateLimiter(false) }),
    async () => {
      fetchCalled = true;
      return new Response();
    },
  );

  assert.equal(response.status, 429);
  assert.equal((await response.json()).status, "unavailable");
  assert.equal(fetchCalled, false);
});

test("an installation-limited request does not consume the service limit", async () => {
  let serviceLimitCalls = 0;
  const response = await handleRequest(
    verificationRequest(),
    environment({
      INSTALLATION_RATE_LIMITER: rateLimiter(false),
      SERVICE_RATE_LIMITER: {
        limit: async () => {
          serviceLimitCalls += 1;
          return { success: true };
        },
      },
    }),
  );

  assert.equal(response.status, 429);
  assert.equal(serviceLimitCalls, 0);
});

test("upstream failures become unavailable so the app can continue without XP", async () => {
  const response = await handleRequest(
    verificationRequest(),
    environment(),
    async () => new Response("provider error", { status: 502 }),
  );

  assert.equal(response.status, 503);
  assert.equal((await response.json()).status, "unavailable");
});

test("provider diagnostics retain only safe machine-readable error codes", () => {
  const diagnostic = testing.parseProviderErrorDiagnostic(JSON.stringify({
    error: {
      code: 403,
      message: "Sensitive provider detail that must not be logged",
      status: "PERMISSION_DENIED",
      details: [{
        reason: "API_KEY_SERVICE_BLOCKED",
        metadata: { consumer: "projects/123456789" },
      }],
    },
  }));

  assert.deepEqual(diagnostic, {
    status: "PERMISSION_DENIED",
    reason: "API_KEY_SERVICE_BLOCKED",
    category: undefined,
    quotaMetric: undefined,
    quotaId: undefined,
  });
  assert.equal(JSON.stringify(diagnostic).includes("Sensitive"), false);
  assert.equal(JSON.stringify(diagnostic).includes("123456789"), false);
});

test("provider diagnostics expose quota identifiers without retaining provider messages", () => {
  const diagnostic = testing.parseProviderErrorDiagnostic(JSON.stringify({
    error: {
      code: 429,
      message: "You exceeded your current quota; check your plan and billing details.",
      status: "RESOURCE_EXHAUSTED",
      details: [{
        violations: [{
          quotaMetric: "generativelanguage.googleapis.com/generate_content_paid_tier_requests",
          quotaId: "GenerateRequestsPerMinutePerProjectPerModel-PaidTier1",
          quotaDimensions: { model: "gemini-2.5-flash-lite", location: "global" },
        }],
      }],
    },
  }));

  assert.deepEqual(diagnostic, {
    status: "RESOURCE_EXHAUSTED",
    reason: undefined,
    category: "BILLING_OR_PLAN_LIMIT",
    quotaMetric: "generativelanguage.googleapis.com/generate_content_paid_tier_requests",
    quotaId: "GenerateRequestsPerMinutePerProjectPerModel-PaidTier1",
  });
  assert.equal(JSON.stringify(diagnostic).includes("gemini-2.5-flash-lite"), false);
  assert.equal(JSON.stringify(diagnostic).includes("global"), false);
});
