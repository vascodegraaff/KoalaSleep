import {
  createVideoInboxIdea,
  listVideoInboxIdeas
} from "../../../lib/ideas-db.js";

const MAX_LINKS_PER_DROP = 50;
const MAX_URL_LENGTH = 4096;
const MAX_NOTES_LENGTH = 2000;

export async function GET(request) {
  try {
    const search = new URL(request.url).searchParams.get("search") || "";
    const ideas = await listVideoInboxIdeas({ search });
    return Response.json({ ok: true, ideas, total: ideas.length });
  } catch (error) {
    return serverError(error, "Video inbox could not be loaded.");
  }
}

export async function POST(request) {
  try {
    const body = await request.json();
    const notes = cleanText(body?.notes).slice(0, MAX_NOTES_LENGTH);
    const candidates = collectCandidates(body).slice(0, MAX_LINKS_PER_DROP);
    const valid = [];
    const invalid = [];
    const seen = new Set();

    for (const candidate of candidates) {
      const normalized = normalizeHttpUrl(candidate);
      if (!normalized) {
        invalid.push(candidate);
        continue;
      }
      if (seen.has(normalized)) continue;
      seen.add(normalized);
      valid.push(normalized);
    }

    if (!valid.length) {
      return Response.json(
        { ok: false, error: "Paste at least one valid http or https link." },
        { status: 400 }
      );
    }

    const results = [];
    for (const sourceUrl of valid) {
      const result = await createVideoInboxIdea({
        sourceUrl,
        platform: detectPlatform(sourceUrl),
        notes
      });
      results.push(result);
    }

    const saved = results.filter(result => !result.existing).map(result => result.idea);
    const existing = results.filter(result => result.existing).map(result => result.idea);

    return Response.json(
      {
        ok: true,
        saved,
        existing,
        invalid,
        accepted: results.length
      },
      { status: saved.length ? 201 : 200 }
    );
  } catch (error) {
    return serverError(error, "Video links could not be saved.");
  }
}

function collectCandidates(body) {
  const values = [];
  if (Array.isArray(body?.urls)) values.push(...body.urls);
  if (body?.url) values.push(body.url);

  const text = cleanText(body?.text);
  if (text) {
    const matches = text.match(/(?:https?:\/\/|www\.)[^\s<>"']+/gi);
    if (matches) values.push(...matches);
    else values.push(...text.split(/\s+/));
  }

  return values
    .map(value => cleanText(value).replace(/[\]),.;!?}]+$/g, ""))
    .filter(Boolean);
}

function normalizeHttpUrl(value) {
  const raw = cleanText(value);
  if (!raw || raw.length > MAX_URL_LENGTH) return "";

  try {
    const url = new URL(/^www\./i.test(raw) ? `https://${raw}` : raw);
    if (!["http:", "https:"].includes(url.protocol)) return "";
    if (!url.hostname) return "";
    url.hash = "";
    return url.toString();
  } catch {
    return "";
  }
}

function detectPlatform(value) {
  const host = new URL(value).hostname.replace(/^www\./, "").toLowerCase();
  if (host === "youtu.be" || isHost(host, "youtube.com")) return "YouTube";
  if (isHost(host, "tiktok.com")) return "TikTok";
  if (isHost(host, "instagram.com")) return "Instagram Reel";
  if (isHost(host, "vimeo.com")) return "Vimeo";
  if (isHost(host, "loom.com")) return "Loom";
  if (host === "x.com" || isHost(host, "twitter.com")) return "X";
  if (isHost(host, "facebook.com") || host === "fb.watch") return "Facebook";
  if (isHost(host, "twitch.tv")) return "Twitch";
  return hostnameLabel(host);
}

function isHost(host, domain) {
  return host === domain || host.endsWith(`.${domain}`);
}

function hostnameLabel(host) {
  const name = host.split(".").slice(-2, -1)[0] || host;
  return name ? `${name.charAt(0).toUpperCase()}${name.slice(1)}` : "Web";
}

function cleanText(value) {
  return value === null || value === undefined ? "" : String(value).trim();
}

function serverError(error, fallback) {
  return Response.json(
    { ok: false, error: error instanceof Error ? error.message : fallback },
    { status: 500 }
  );
}
