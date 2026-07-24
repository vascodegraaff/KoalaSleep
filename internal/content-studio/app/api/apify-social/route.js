import {
  buildActorInput,
  dedupeSocialPosts,
  extractSocialItems,
  normalizeSocialPost,
  summarizeSocialPosts
} from "../../../lib/social-posts";

const REQUEST_TIMEOUT_MS = 150000;
const APIFY_ORIGIN = "https://api.apify.com/v2";

export async function POST(request) {
  try {
    const body = await request.json();
    const platform = normalizePlatform(body?.platform);
    const token = process.env.APIFY_TOKEN || process.env.APIFY_API_TOKEN || "";

    if (!token) {
      return Response.json(
        { ok: false, error: "Set APIFY_TOKEN or APIFY_API_TOKEN to enable Instagram and TikTok tracking." },
        { status: 400 }
      );
    }

    const actorId = normalizeActorId(
      body?.actorId ||
        (platform === "tiktok" ? process.env.APIFY_TIKTOK_ACTOR_ID : process.env.APIFY_INSTAGRAM_ACTOR_ID) ||
        ""
    );

    if (!actorId) {
      return Response.json(
        {
          ok: false,
          error: `Add an Apify ${platform === "tiktok" ? "TikTok" : "Instagram"} actor ID or set ${
            platform === "tiktok" ? "APIFY_TIKTOK_ACTOR_ID" : "APIFY_INSTAGRAM_ACTOR_ID"
          }.`
        },
        { status: 400 }
      );
    }

    const hasActorInput =
      String(body?.inputJson || "").trim() ||
      (body?.input && typeof body.input === "object") ||
      String(body?.profileUrl || body?.url || body?.handle || "").trim();
    if (!hasActorInput) {
      const platformLabel = platform === "tiktok" ? "TikTok" : "Instagram";
      const article = platform === "tiktok" ? "a" : "an";
      return Response.json(
        { ok: false, error: `Add ${article} ${platformLabel} profile URL, handle, or actor input JSON first.` },
        { status: 400 }
      );
    }

    const limit = clampInteger(body?.limit, 30, 1, 100);
    const actorInput = buildActorInput({ ...body, platform, limit });
    const timeout = clampInteger(body?.timeout, 120, 30, 300);
    const url = `${APIFY_ORIGIN}/acts/${encodeActorId(actorId)}/run-sync-get-dataset-items?timeout=${timeout}&clean=true&format=json`;
    const response = await fetchWithTimeout(url, {
      method: "POST",
      headers: {
        Accept: "application/json",
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json"
      },
      body: JSON.stringify(actorInput)
    });
    const data = await readJson(response);

    if (!response.ok) {
      return Response.json(
        {
          ok: false,
          error: data?.error?.message || data?.message || `Apify returned ${response.status}.`,
          details: data
        },
        { status: response.status }
      );
    }

    const rawItems = extractSocialItems(data);
    const posts = dedupeSocialPosts(rawItems.map(item => normalizeSocialPost(item, platform))).slice(0, limit);

    return Response.json({
      ok: true,
      source: "apify",
      platform,
      actorId,
      fetchedAt: new Date().toISOString(),
      count: posts.length,
      posts,
      summary: summarizeSocialPosts(posts),
      rawCount: rawItems.length
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Apify social fetch failed."
      },
      { status: 500 }
    );
  }
}

async function fetchWithTimeout(url, options = {}) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
  try {
    return await fetch(url, {
      ...options,
      cache: "no-store",
      signal: controller.signal
    });
  } finally {
    clearTimeout(timeout);
  }
}

async function readJson(response) {
  const text = await response.text();
  if (!text) return {};
  try {
    return JSON.parse(text);
  } catch {
    return { raw: text };
  }
}

function normalizePlatform(value) {
  return String(value || "instagram").toLowerCase().includes("tiktok") ? "tiktok" : "instagram";
}

function normalizeActorId(value) {
  return String(value || "").trim();
}

function encodeActorId(actorId) {
  return encodeURIComponent(actorId.replace(/\//g, "~"));
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}
