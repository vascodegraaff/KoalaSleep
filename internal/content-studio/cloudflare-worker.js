// The OpenNext fetch handler is generated during the Cloudflare build.
// @ts-ignore generated module
import handler from "./.open-next/worker.js";

export default {
  async fetch(request, env, ctx) {
    const auth = await authorize(request, env.STUDIO_PASSWORD);
    if (!auth.valid) {
      return new Response("Koala Studio sign-in required.", {
        status: 401,
        headers: {
          "WWW-Authenticate": 'Basic realm="Koala Studio", charset="UTF-8"',
          "Cache-Control": "no-store"
        }
      });
    }

    const response = await handler.fetch(request, env, ctx);
    if (!auth.refreshCookie) return response;

    const headers = new Headers(response.headers);
    headers.append("Set-Cookie", sessionCookie(auth.sessionToken));
    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers
    });
  }
};

export { AdGenerationWorkflow } from "./lib/ad-workflow";

const SESSION_COOKIE = "__Host-koala_session";
const SESSION_MAX_AGE_SECONDS = 60 * 60 * 24 * 365;

async function authorize(request, password) {
  if (!password) return { valid: false, refreshCookie: false, sessionToken: "" };
  const sessionToken = await digestBase64Url(`koala-session-v1:${password}`);
  const cookieToken = readCookie(request.headers.get("cookie") || "", SESSION_COOKIE);
  if (cookieToken && await secureEqual(cookieToken, sessionToken)) {
    return { valid: true, refreshCookie: false, sessionToken };
  }

  const expected = `Basic ${btoa(`koala:${password}`)}`;
  const provided = request.headers.get("authorization") || "";
  const valid = await secureEqual(provided, expected);
  return { valid, refreshCookie: valid, sessionToken };
}

async function secureEqual(provided, expected) {
  const encoder = new TextEncoder();
  const [providedHash, expectedHash] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(provided)),
    crypto.subtle.digest("SHA-256", encoder.encode(expected))
  ]);
  return crypto.subtle.timingSafeEqual(providedHash, expectedHash);
}

async function digestBase64Url(value) {
  const bytes = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/g, "");
}

function readCookie(header, name) {
  for (const part of header.split(";")) {
    const separator = part.indexOf("=");
    if (separator < 0) continue;
    if (part.slice(0, separator).trim() === name) return part.slice(separator + 1).trim();
  }
  return "";
}

function sessionCookie(token) {
  return `${SESSION_COOKIE}=${token}; Path=/; Max-Age=${SESSION_MAX_AGE_SECONDS}; Secure; HttpOnly; SameSite=Strict`;
}
