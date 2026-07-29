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

    // App-flow boards can be well over 100 MB. Serve them straight from R2 so
    // OpenNext never has to process or buffer the response body.
    const appFlowAsset = await serveAppFlowAsset(request, env.MEDIA);
    if (appFlowAsset) return withSessionCookie(appFlowAsset, auth);

    return withSessionCookie(await handler.fetch(request, env, ctx), auth);
  }
};

export { AdGenerationWorkflow } from "./lib/ad-workflow";

const SESSION_COOKIE = "__Host-koala_session";
const SESSION_MAX_AGE_SECONDS = 60 * 60 * 24 * 365;
const APP_FLOW_ASSETS = {
  board: {
    filename: "flow.html",
    contentType: "text/html; charset=utf-8"
  },
  preview: {
    filename: "preview.png",
    contentType: "image/png"
  },
  manifest: {
    filename: "manifest.json",
    contentType: "application/json; charset=utf-8"
  }
};

async function serveAppFlowAsset(request, media) {
  if (request.method !== "GET" && request.method !== "HEAD") return null;

  const match = new URL(request.url).pathname.match(
    /^\/api\/app-flows\/([a-z0-9][a-z0-9-]*)\/(board|preview|manifest)$/
  );
  if (!match) return null;

  const [, slug, assetName] = match;
  const asset = APP_FLOW_ASSETS[assetName];
  const key = `app-flows/${slug}/${asset.filename}`;
  const object = request.method === "HEAD"
    ? await media.head(key)
    : await media.get(key, { range: request.headers });

  if (!object) {
    return Response.json(
      { ok: false, error: "App flow asset not found." },
      { status: 404, headers: { "Cache-Control": "no-store" } }
    );
  }

  const headers = new Headers();
  object.writeHttpMetadata(headers);
  headers.set("ETag", object.httpEtag);
  headers.set("Accept-Ranges", "bytes");
  headers.set("Cache-Control", "private, max-age=3600");
  headers.set("Content-Disposition", `inline; filename="${asset.filename}"`);
  headers.set("Content-Type", asset.contentType);
  if (assetName === "board") headers.set("X-Frame-Options", "SAMEORIGIN");

  const returnedRange = normalizeR2Range(object.range, object.size);
  if (returnedRange) {
    const { offset, length } = returnedRange;
    headers.set("Content-Range", `bytes ${offset}-${offset + length - 1}/${object.size}`);
    headers.set("Content-Length", String(length));
  } else {
    headers.set("Content-Length", String(object.size));
  }

  return new Response(request.method === "HEAD" ? null : object.body, {
    status: returnedRange ? 206 : 200,
    headers
  });
}

function normalizeR2Range(range, size) {
  if (!range) return null;
  if (typeof range.suffix === "number") {
    const length = Math.min(range.suffix, size);
    return { offset: size - length, length };
  }

  const offset = typeof range.offset === "number" ? range.offset : 0;
  const length = typeof range.length === "number" ? range.length : size - offset;
  return { offset, length };
}

function withSessionCookie(response, auth) {
  if (!auth.refreshCookie) return response;

  const headers = new Headers(response.headers);
  headers.append("Set-Cookie", sessionCookie(auth.sessionToken));
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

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
