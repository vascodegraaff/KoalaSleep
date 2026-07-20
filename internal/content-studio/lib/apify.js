const APIFY_ORIGIN = "https://api.apify.com/v2";
const DEFAULT_TIMEOUT_SECS = 150;

export function getApifyToken() {
  return process.env.APIFY_TOKEN || process.env.APIFY_API_TOKEN || "";
}

export function encodeApifyActorId(actorId) {
  return encodeURIComponent(String(actorId || "").trim().replace(/\//g, "~"));
}

export async function runApifyActorItems({ actorId, input = {}, timeoutSecs = DEFAULT_TIMEOUT_SECS, token = getApifyToken() }) {
  if (!token) {
    throw new Error("Set APIFY_TOKEN or APIFY_API_TOKEN to run Apify actors.");
  }
  if (!actorId) {
    throw new Error("An Apify actor ID is required.");
  }

  const timeout = clampInteger(timeoutSecs, DEFAULT_TIMEOUT_SECS, 30, 300);
  const url = `${APIFY_ORIGIN}/acts/${encodeApifyActorId(actorId)}/run-sync-get-dataset-items?timeout=${timeout}&clean=true&format=json`;
  const response = await fetchWithTimeout(url, {
    method: "POST",
    headers: {
      Accept: "application/json",
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify(input)
  }, (timeout + 15) * 1000);

  const data = await readJson(response);
  if (!response.ok) {
    throw new Error(data?.error?.message || data?.message || `Apify actor ${actorId} returned ${response.status}.`);
  }

  return extractItems(data);
}

function extractItems(data) {
  if (Array.isArray(data)) return data;
  if (data && typeof data === "object") {
    for (const key of ["items", "data", "results"]) {
      if (Array.isArray(data[key])) return data[key];
    }
    return [data];
  }
  return [];
}

async function fetchWithTimeout(url, options = {}, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, {
      ...options,
      cache: "no-store",
      signal: controller.signal
    });
  } finally {
    clearTimeout(timer);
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

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}
