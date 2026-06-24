const REQUEST_TIMEOUT_MS = 16000;
const DEFAULT_GRAPH_VERSION = "v25.0";
const GRAPH_ORIGIN = "https://graph.facebook.com";
const DEFAULT_FIELDS = [
  "id",
  "page_id",
  "page_name",
  "ad_creation_time",
  "ad_delivery_start_time",
  "ad_delivery_stop_time",
  "ad_snapshot_url",
  "publisher_platforms",
  "ad_creative_bodies",
  "ad_creative_link_titles",
  "ad_creative_link_descriptions",
  "ad_creative_link_captions"
].join(",");

export async function POST(request) {
  try {
    const body = await request.json();
    const accessToken =
      process.env.META_ADS_ACCESS_TOKEN ||
      process.env.META_AD_LIBRARY_ACCESS_TOKEN ||
      process.env.META_ACCESS_TOKEN ||
      "";

    if (!accessToken) {
      return Response.json(
        {
          ok: false,
          error: "Set META_ADS_ACCESS_TOKEN or META_AD_LIBRARY_ACCESS_TOKEN to enable Meta Ad Library tracking."
        },
        { status: 400 }
      );
    }

    const searchTerm = String(body?.searchTerm || body?.query || "").trim();
    const pageIds = normalizePageIds(body?.pageIds || body?.searchPageIds);
    if (!searchTerm && pageIds.length === 0) {
      return Response.json(
        { ok: false, error: "Add a Meta search term or Facebook Page ID first." },
        { status: 400 }
      );
    }

    const country = normalizeCountry(body?.country || "US");
    const graphVersion = normalizeGraphVersion(process.env.META_GRAPH_VERSION || body?.graphVersion || DEFAULT_GRAPH_VERSION);
    const params = new URLSearchParams({
      access_token: accessToken,
      fields: String(body?.fields || DEFAULT_FIELDS),
      ad_reached_countries: JSON.stringify([country]),
      ad_active_status: normalizeEnum(body?.activeStatus, "ACTIVE", ["ACTIVE", "ALL", "INACTIVE"]),
      ad_type: normalizeEnum(body?.adType, "ALL", ["ALL", "POLITICAL_AND_ISSUE_ADS", "HOUSING_ADS", "EMPLOYMENT_ADS", "CREDIT_ADS"]),
      limit: String(clampInteger(body?.limit, 50, 1, 100))
    });

    if (searchTerm) params.set("search_terms", searchTerm);
    if (pageIds.length) params.set("search_page_ids", JSON.stringify(pageIds.slice(0, 10)));

    const publisherPlatforms = normalizeCsvList(body?.publisherPlatforms);
    if (publisherPlatforms.length) {
      params.set("publisher_platforms", JSON.stringify(publisherPlatforms.map(platform => platform.toLowerCase())));
    }

    const mediaType = normalizeEnum(body?.mediaType, "ALL", ["ALL", "IMAGE", "MEME", "VIDEO", "NONE"]);
    if (mediaType !== "ALL") params.set("media_type", mediaType);

    const response = await fetchWithTimeout(`${GRAPH_ORIGIN}/${graphVersion}/ads_archive?${params.toString()}`, {
      headers: { Accept: "application/json" }
    });
    const data = await readJson(response);

    if (!response.ok) {
      return Response.json(
        {
          ok: false,
          error: data?.error?.message || `Meta Ad Library returned ${response.status}.`,
          details: data?.error || data
        },
        { status: response.status }
      );
    }

    const ads = dedupeByKey((Array.isArray(data?.data) ? data.data : []).map(normalizeMetaAd));
    return Response.json({
      ok: true,
      source: "meta-ads-archive",
      graphVersion,
      country,
      fetchedAt: new Date().toISOString(),
      ads,
      summary: summarizeMetaAds(ads),
      paging: sanitizePaging(data?.paging)
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Meta Ad Library fetch failed."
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

function normalizeMetaAd(ad = {}) {
  const bodies = normalizeStringArray(ad.ad_creative_bodies);
  const titles = normalizeStringArray(ad.ad_creative_link_titles);
  const descriptions = normalizeStringArray(ad.ad_creative_link_descriptions);
  const captions = normalizeStringArray(ad.ad_creative_link_captions);

  return compactObject({
    id: String(ad.id || ad.ad_archive_id || ""),
    pageId: String(ad.page_id || ""),
    pageName: ad.page_name || "",
    snapshotUrl: sanitizeUrl(ad.ad_snapshot_url || ""),
    platforms: normalizeStringArray(ad.publisher_platforms).map(platform => platform.toLowerCase()),
    body: bodies[0] || "",
    bodies,
    title: titles[0] || "",
    titles,
    description: descriptions[0] || "",
    descriptions,
    caption: captions[0] || "",
    captions,
    hook: extractHook(bodies[0] || titles[0] || descriptions[0] || ""),
    createdAt: ad.ad_creation_time || "",
    startAt: ad.ad_delivery_start_time || "",
    stopAt: ad.ad_delivery_stop_time || ""
  });
}

function sanitizePaging(paging = {}) {
  if (!paging || typeof paging !== "object") return {};
  return compactObject({
    cursors: paging.cursors || {},
    next: sanitizeUrl(paging.next || ""),
    previous: sanitizeUrl(paging.previous || "")
  });
}

function sanitizeUrl(value) {
  const raw = String(value || "");
  if (!raw) return "";
  try {
    const url = new URL(raw);
    url.searchParams.delete("access_token");
    return url.toString();
  } catch {
    return raw.replace(/([?&]access_token=)[^&#]+/i, "$1REDACTED");
  }
}

function summarizeMetaAds(ads) {
  const platforms = unique(ads.flatMap(ad => ad.platforms || [])).sort();
  const pageNames = unique(ads.map(ad => ad.pageName).filter(Boolean)).sort();
  const starts = ads.map(ad => ad.startAt).filter(Boolean).sort();
  const hooks = unique(
    ads
      .map(ad => ad.hook || extractHook(ad.body || ad.title || ad.description || ""))
      .filter(Boolean)
  ).slice(0, 12);

  return compactObject({
    activeCount: ads.length,
    pageNames,
    platforms,
    hooks,
    oldestStartAt: starts[0] || "",
    newestStartAt: starts[starts.length - 1] || ""
  });
}

function normalizePageIds(value) {
  if (Array.isArray(value)) return value.map(item => String(item).trim()).filter(Boolean);
  return String(value || "")
    .split(/[\s,]+/)
    .map(item => item.trim())
    .filter(Boolean);
}

function normalizeCsvList(value) {
  if (Array.isArray(value)) return value.map(item => String(item).trim()).filter(Boolean);
  return String(value || "")
    .split(",")
    .map(item => item.trim())
    .filter(Boolean);
}

function normalizeStringArray(value) {
  if (Array.isArray(value)) return value.map(item => String(item || "").trim()).filter(Boolean);
  if (value === null || value === undefined || value === "") return [];
  return [String(value).trim()].filter(Boolean);
}

function normalizeCountry(value) {
  return (
    String(value || "US")
      .trim()
      .slice(0, 2)
      .toUpperCase()
      .replace(/[^A-Z]/g, "") || "US"
  );
}

function normalizeGraphVersion(value) {
  const raw = String(value || DEFAULT_GRAPH_VERSION).trim().replace(/^\/+/, "");
  return raw.startsWith("v") ? raw : `v${raw}`;
}

function normalizeEnum(value, fallback, allowed) {
  const raw = String(value || fallback).trim().toUpperCase();
  return allowed.includes(raw) ? raw : fallback;
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}

function extractHook(text) {
  return String(text || "")
    .replace(/\s+/g, " ")
    .trim()
    .split(/(?<=[.!?])\s+/)[0]
    ?.slice(0, 180) || "";
}

function dedupeByKey(items) {
  const seen = new Set();
  return items.filter(item => {
    const key = item.id || item.snapshotUrl || `${item.pageName}-${item.body}`;
    if (!key || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function unique(values) {
  return [...new Set(values.filter(Boolean))];
}

function compactObject(object) {
  return Object.fromEntries(
    Object.entries(object).filter(([, value]) => {
      if (Array.isArray(value)) return value.length > 0;
      if (value && typeof value === "object") return Object.keys(value).length > 0;
      return value !== undefined && value !== null && value !== "";
    })
  );
}
