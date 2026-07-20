import { getApifyToken, runApifyActorItems } from "./apify";

const REQUEST_TIMEOUT_MS = 16000;
const DEFAULT_GRAPH_VERSION = "v25.0";
const GRAPH_ORIGIN = "https://graph.facebook.com";
const AD_LIBRARY_ORIGIN = "https://www.facebook.com/ads/library/";
const DEFAULT_APIFY_ACTOR_ID = "curious_coder/facebook-ads-library-scraper";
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

export function getMetaAdsActorId() {
  return process.env.APIFY_META_ADS_ACTOR_ID || DEFAULT_APIFY_ACTOR_ID;
}

export function resolveMetaAdsProvider(requested) {
  const clean = String(requested || "").trim().toLowerCase();
  if (["apify", "graph"].includes(clean)) return clean;
  if (getApifyToken()) return "apify";
  if (getGraphAccessToken()) return "graph";
  return "";
}

export async function fetchMetaAds(options = {}) {
  const searchTerm = String(options.searchTerm || options.query || "").trim();
  const pageIds = normalizePageIds(options.pageIds || options.searchPageIds);
  if (!searchTerm && pageIds.length === 0) {
    throw new Error("Add a Meta search term or Facebook Page ID first.");
  }

  const provider = resolveMetaAdsProvider(options.provider);
  if (!provider) {
    throw new Error("Set APIFY_TOKEN (preferred) or META_ADS_ACCESS_TOKEN to enable Meta Ad Library tracking.");
  }

  const normalized = {
    searchTerm,
    pageIds,
    country: normalizeCountry(options.country || "US"),
    activeStatus: normalizeEnum(options.activeStatus, "ACTIVE", ["ACTIVE", "ALL", "INACTIVE"]),
    mediaType: normalizeEnum(options.mediaType, "ALL", ["ALL", "IMAGE", "MEME", "VIDEO", "NONE"]),
    publisherPlatforms: normalizeCsvList(options.publisherPlatforms),
    limit: clampInteger(options.limit, 50, 1, 100),
    matchPageName: String(options.matchPageName || "").trim()
  };

  const result = await (provider === "apify" ? fetchViaApify(normalized, options) : fetchViaGraph(normalized, options));
  return applyPageNameFilter(result, normalized);
}

// Keyword search returns ads from ANY advertiser whose ad matches the term, so
// competitor snapshots must be narrowed to pages that look like the brand itself.
// Page-ID searches are already exact and skip this.
function applyPageNameFilter(result, { matchPageName, searchTerm, pageIds, limit }) {
  if (!matchPageName || pageIds.length) return result;

  const brands = uniqueStrings([brandToken(matchPageName), brandToken(searchTerm)]).filter(brand => brand.length >= 3);
  if (!brands.length) return result;

  const scanned = result.ads || [];
  const matched = scanned.filter(ad => pageMatchesBrand(ad.pageName, brands)).slice(0, limit);
  const warnings = [...(result.warnings || [])];
  if (!matched.length && scanned.length) {
    warnings.push(
      `Keyword "${searchTerm}" returned ${scanned.length} ads, but none from pages matching "${matchPageName}". Treat as no active ads for this brand.`
    );
  }

  return {
    ...result,
    ads: matched,
    summary: { ...summarizeMetaAds(matched), scannedCount: scanned.length },
    warnings
  };
}

function brandToken(value) {
  return normalizeBrandName(String(value || "").split(/[:\-–—|(]/)[0]);
}

function normalizeBrandName(value) {
  return String(value || "").toLowerCase().replace(/[^a-z0-9]+/g, "");
}

function pageMatchesBrand(pageName, brands) {
  const page = normalizeBrandName(pageName);
  if (page.length < 3) return false;
  return brands.some(brand => page.includes(brand) || brand.includes(page));
}

async function fetchViaApify({ searchTerm, pageIds, country, activeStatus, mediaType, limit, matchPageName }, options = {}) {
  const actorId = String(options.actorId || getMetaAdsActorId()).trim();
  const urls = pageIds.length
    ? pageIds.slice(0, 10).map(pageId => buildAdLibraryUrl({ pageId, country, activeStatus, mediaType }))
    : [buildAdLibraryUrl({ searchTerm, country, activeStatus, mediaType })];

  // Over-fetch keyword searches so brand-page filtering still has enough candidates.
  const fetchCount = matchPageName && !pageIds.length ? Math.min(limit * 3, 100) : limit;
  const items = await runApifyActorItems({
    actorId,
    input: {
      urls: urls.map(url => ({ url, method: "GET" })),
      count: fetchCount,
      "scrapePageAds.activeStatus": activeStatus.toLowerCase(),
      "scrapePageAds.countryCode": country
    },
    timeoutSecs: options.timeout
  });

  const ads = dedupeByKey(items.map(item => normalizeApifyAdItem(item)).filter(ad => ad.id || ad.body || ad.title)).slice(0, fetchCount);
  return {
    ok: true,
    source: "apify-facebook-ads-library",
    provider: "apify",
    actorId,
    country,
    searchUrls: urls,
    fetchedAt: new Date().toISOString(),
    ads,
    summary: summarizeMetaAds(ads),
    rawCount: items.length
  };
}

async function fetchViaGraph({ searchTerm, pageIds, country, activeStatus, mediaType, publisherPlatforms, limit }, options = {}) {
  const accessToken = getGraphAccessToken();
  if (!accessToken) {
    throw new Error("Set META_ADS_ACCESS_TOKEN or META_AD_LIBRARY_ACCESS_TOKEN to use the Meta Graph provider.");
  }

  const graphVersion = normalizeGraphVersion(process.env.META_GRAPH_VERSION || options.graphVersion || DEFAULT_GRAPH_VERSION);
  const params = new URLSearchParams({
    access_token: accessToken,
    fields: String(options.fields || DEFAULT_FIELDS),
    ad_reached_countries: JSON.stringify([country]),
    ad_active_status: activeStatus,
    ad_type: normalizeEnum(options.adType, "ALL", ["ALL", "POLITICAL_AND_ISSUE_ADS", "HOUSING_ADS", "EMPLOYMENT_ADS", "CREDIT_ADS"]),
    limit: String(limit)
  });

  if (searchTerm) params.set("search_terms", searchTerm);
  if (pageIds.length) params.set("search_page_ids", JSON.stringify(pageIds.slice(0, 10)));
  if (publisherPlatforms.length) {
    params.set("publisher_platforms", JSON.stringify(publisherPlatforms.map(platform => platform.toLowerCase())));
  }
  if (mediaType !== "ALL") params.set("media_type", mediaType);

  const response = await fetchWithTimeout(`${GRAPH_ORIGIN}/${graphVersion}/ads_archive?${params.toString()}`, {
    headers: { Accept: "application/json" }
  });
  const data = await readJson(response);

  if (!response.ok) {
    const error = new Error(data?.error?.message || `Meta Ad Library returned ${response.status}.`);
    error.status = response.status;
    error.details = data?.error || data;
    throw error;
  }

  const ads = dedupeByKey((Array.isArray(data?.data) ? data.data : []).map(normalizeMetaAd));
  return {
    ok: true,
    source: "meta-ads-archive",
    provider: "graph",
    graphVersion,
    country,
    fetchedAt: new Date().toISOString(),
    ads,
    summary: summarizeMetaAds(ads),
    paging: sanitizePaging(data?.paging)
  };
}

function buildAdLibraryUrl({ searchTerm = "", pageId = "", country, activeStatus, mediaType }) {
  const params = new URLSearchParams({
    active_status: String(activeStatus || "ACTIVE").toLowerCase(),
    ad_type: "all",
    country: country || "US",
    media_type: String(mediaType || "ALL").toLowerCase()
  });
  if (pageId) {
    params.set("view_all_page_id", pageId);
    params.set("search_type", "page");
  } else {
    params.set("q", searchTerm);
    params.set("search_type", "keyword_unordered");
  }
  return `${AD_LIBRARY_ORIGIN}?${params.toString()}`;
}

function normalizeApifyAdItem(item = {}) {
  const snapshot = item.snapshot && typeof item.snapshot === "object" ? item.snapshot : {};
  const cards = Array.isArray(snapshot.cards) ? snapshot.cards : [];
  const bodies = uniqueStrings([
    deepPickString(snapshot, ["body.text", "body.markup.__html", "body"]),
    deepPickString(item, ["ad_creative_bodies.0", "body.text", "body"]),
    ...cards.map(card => deepPickString(card, ["body", "text"]))
  ]);
  const titles = uniqueStrings([
    deepPickString(snapshot, ["title", "link_title"]),
    deepPickString(item, ["ad_creative_link_titles.0", "title"]),
    ...cards.map(card => deepPickString(card, ["title", "link_title"]))
  ]);
  const descriptions = uniqueStrings([
    deepPickString(snapshot, ["link_description", "description"]),
    deepPickString(item, ["ad_creative_link_descriptions.0"]),
    ...cards.map(card => deepPickString(card, ["link_description", "description"]))
  ]);
  const captions = uniqueStrings([
    deepPickString(snapshot, ["caption", "link_url"]),
    deepPickString(item, ["ad_creative_link_captions.0"])
  ]);
  const id = deepPickString(item, ["ad_archive_id", "adArchiveID", "adArchiveId", "id", "archive_id"]);
  const videos = Array.isArray(snapshot.videos) ? snapshot.videos : [];
  const images = Array.isArray(snapshot.images) ? snapshot.images : [];
  const videoUrl =
    firstString(
      deepPickString(videos[0] || {}, ["video_hd_url", "video_sd_url", "videoHdUrl", "videoSdUrl", "url"]),
      deepPickString(cards[0] || {}, ["video_hd_url", "video_sd_url", "videoHdUrl", "videoSdUrl", "video_url"]),
      ...collectUrlStrings(item, key => /video/i.test(key) && !/preview|thumb|image/i.test(key))
    );
  const imageUrl =
    firstString(
      deepPickString(images[0] || {}, [
        "original_image_url",
        "resized_image_url",
        "originalImageUrl",
        "resizedImageUrl",
        "url"
      ]),
      deepPickString(cards[0] || {}, [
        "original_image_url",
        "resized_image_url",
        "originalImageUrl",
        "resizedImageUrl",
        "image_url"
      ]),
      deepPickString(videos[0] || {}, [
        "video_preview_image_url",
        "videoPreviewImageUrl",
        "preview_image_url",
        "thumbnail_url"
      ]),
      ...collectUrlStrings(item, key => /image|thumbnail|thumb|picture|preview/i.test(key) && !/profile|avatar|icon/i.test(key))
    );

  return compactObject({
    id,
    pageId: deepPickString(item, ["page_id", "pageID", "pageId"]),
    pageName: deepPickString(item, ["page_name", "pageName"]) || deepPickString(snapshot, ["page_name"]),
    snapshotUrl: id ? `${AD_LIBRARY_ORIGIN}?id=${id}` : sanitizeUrl(deepPickString(item, ["url", "ad_library_url"])),
    platforms: normalizeStringArray(item.publisher_platform ?? item.publisher_platforms ?? item.publisherPlatform).map(platform =>
      String(platform).toLowerCase()
    ),
    body: bodies[0] || "",
    bodies,
    title: titles[0] || "",
    titles,
    description: descriptions[0] || "",
    descriptions,
    caption: captions[0] || "",
    captions,
    hook: extractHook(bodies[0] || titles[0] || descriptions[0] || ""),
    mediaType: inferMediaType({ snapshot, videoUrl, imageUrl, cards }),
    videoUrl,
    imageUrl,
    isActive: item.is_active === true || String(item.is_active).toLowerCase() === "true",
    createdAt: normalizeAdDate(item.ad_creation_time ?? snapshot.creation_time),
    startAt: normalizeAdDate(item.start_date ?? item.start_date_formatted ?? item.ad_delivery_start_time),
    stopAt: normalizeAdDate(item.end_date ?? item.end_date_formatted ?? item.ad_delivery_stop_time)
  });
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
    mediaType: "",
    videoUrl: "",
    imageUrl: "",
    createdAt: ad.ad_creation_time || "",
    startAt: ad.ad_delivery_start_time || "",
    stopAt: ad.ad_delivery_stop_time || ""
  });
}

export function summarizeMetaAds(ads) {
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

function inferMediaType({ snapshot, videoUrl, imageUrl, cards }) {
  const displayFormat = String(snapshot.display_format || snapshot.displayFormat || "").toLowerCase();
  if (displayFormat) return displayFormat;
  if (cards.length > 1) return "carousel";
  if (videoUrl) return "video";
  if (imageUrl) return "image";
  return "";
}

function normalizeAdDate(value) {
  if (value === null || value === undefined || value === "") return "";
  const number = Number(value);
  if (Number.isFinite(number) && number > 1e9) {
    return new Date(number * 1000).toISOString().slice(0, 10);
  }
  const raw = String(value).trim();
  if (/^\d{4}-\d{2}-\d{2}/.test(raw)) return raw.slice(0, 10);
  const parsed = new Date(raw);
  return Number.isNaN(parsed.getTime()) ? "" : parsed.toISOString().slice(0, 10);
}

function getGraphAccessToken() {
  return (
    process.env.META_ADS_ACCESS_TOKEN ||
    process.env.META_AD_LIBRARY_ACCESS_TOKEN ||
    process.env.META_ACCESS_TOKEN ||
    ""
  );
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

function deepPickString(object, paths) {
  for (const path of paths) {
    const value = path
      .split(".")
      .reduce((current, part) => (current && typeof current === "object" ? current[part] : undefined), object);
    if (typeof value === "string" && value.trim()) return stripHtml(value.trim());
    if (typeof value === "number") return String(value);
  }
  return "";
}

function collectUrlStrings(value, keyPredicate, depth = 0, seen = new Set()) {
  if (!value || depth > 5) return [];
  if (typeof value === "string") return [];
  if (typeof value !== "object") return [];
  if (seen.has(value)) return [];
  seen.add(value);

  const urls = [];
  if (Array.isArray(value)) {
    for (const item of value.slice(0, 12)) {
      urls.push(...collectUrlStrings(item, keyPredicate, depth + 1, seen));
    }
    return uniqueStrings(urls);
  }

  for (const [key, item] of Object.entries(value)) {
    if (typeof item === "string") {
      const url = sanitizeUrl(item);
      if (keyPredicate(key) && /^https?:\/\//i.test(url)) urls.push(url);
    } else if (Array.isArray(item) || (item && typeof item === "object")) {
      urls.push(...collectUrlStrings(item, keyPredicate, depth + 1, seen));
    }
  }
  return uniqueStrings(urls);
}

function firstString(...values) {
  for (const value of values) {
    const text = String(value || "").trim();
    if (text) return text;
  }
  return "";
}

function stripHtml(value) {
  return String(value || "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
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

function uniqueStrings(values) {
  return unique((values || []).map(value => String(value || "").trim()).filter(Boolean));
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
