import { listCompetitors, upsertCompetitor } from "../../../lib/competitor-db";
import {
  indexTrendingPosts,
  isMediaLibraryIndexed,
  listDiscoveredContent,
  reindexAllCompetitors
} from "../../../lib/media-library";
import { fetchMetaAds } from "../../../lib/meta-ads";
import { runApifyActorItems } from "../../../lib/apify";
import {
  buildActorInput,
  dedupeSocialPosts,
  meetsMinViews,
  normalizeSocialPost,
  summarizeSocialPosts
} from "../../../lib/social-posts";

const DEFAULT_INSTAGRAM_ACTOR = "apify/instagram-scraper";
const DEFAULT_TIKTOK_ACTOR = "clockworks/tiktok-scraper";
const TRENDING_INSTAGRAM_ACTOR = "apify/instagram-hashtag-scraper";
const MAX_SYNC_TARGETS = 20;
const MAX_ITEMS_PER_CHANNEL = 100;
const SYNC_TARGET_CONCURRENCY = 3;
const MAX_TREND_QUERIES = 3;
const SYNC_JOBS_KEY = "__koalaMediaLibrarySyncJobs";

export async function GET(request) {
  try {
    // First load after the migration: sweep everything already sitting in
    // competitor blobs into discovered_content.
    if (!await isMediaLibraryIndexed()) {
      await reindexAllCompetitors(await listCompetitors());
    }

    const params = new URL(request.url).searchParams;
    if (params.get("syncJob") !== null) {
      return Response.json({ ok: true, job: getSyncJob(params.get("syncJob") || "latest") });
    }

    return Response.json({
      ok: true,
      ...await listDiscoveredContent({
        library: params.get("library") || "",
        channel: params.get("channel") || "",
        competitorId: params.get("competitorId") || "",
        q: params.get("q") || "",
        sort: params.get("sort") || "recent",
        winnersOnly: params.get("winners") === "1",
        trendingOnly: params.get("trending") === "1",
        limit: params.get("limit") || 120,
        offset: params.get("offset") || 0
      })
    });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Media library read failed." },
      { status: 500 }
    );
  }
}

export async function POST(request) {
  try {
    const body = await request.json();
    const action = String(body?.action || "").trim();

    if (action === "reindex") {
      const indexed = await reindexAllCompetitors(await listCompetitors());
      return Response.json({ ok: true, indexed, ...await listDiscoveredContent({ limit: 1 }) });
    }

    if (action === "sync") {
      const job = startSyncJob(syncJobRequestSummary(body), report => syncCompetitors(body, report));
      return Response.json({ ok: true, job, ...await listDiscoveredContent({ limit: 1 }) }, { status: 202 });
    }

    if (action === "sync-trending") {
      const request = trendingJobRequest(body);
      if (!request.queries.length) {
        return Response.json({ ok: false, error: "Add at least one trending search query." }, { status: 400 });
      }
      if (!request.platformKeys.length) {
        return Response.json({ ok: false, error: "Pick Instagram or TikTok for the trending sync." }, { status: 400 });
      }
      const job = startSyncJob(request.summary, report => syncTrending(request, report));
      return Response.json({ ok: true, job, ...await listDiscoveredContent({ limit: 1 }) }, { status: 202 });
    }

    return Response.json({ ok: false, error: `Unknown action "${action}".` }, { status: 400 });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Media library action failed." },
      { status: 500 }
    );
  }
}

function startSyncJob(requestSummary, run) {
  const store = syncJobStore();
  const active = store.latestId ? store.jobs.get(store.latestId) : null;
  if (active?.status === "running") return publicSyncJob(active);

  const now = new Date().toISOString();
  const job = {
    id: `sync-${Date.now().toString(36)}`,
    status: "running",
    startedAt: now,
    finishedAt: "",
    results: [],
    error: "",
    request: requestSummary,
    progress: { completed: 0, total: 0, active: [] }
  };
  store.jobs.set(job.id, job);
  store.latestId = job.id;

  const reportProgress = update => {
    job.progress = { ...job.progress, ...(update || {}) };
    if (Array.isArray(update?.results)) job.results = update.results;
  };

  run(reportProgress)
    .then(result => {
      job.status = result.ok ? "complete" : "failed";
      job.results = result.results || [];
      job.progress = {
        ...job.progress,
        completed: result.ok ? job.results.length : job.progress.completed,
        active: []
      };
      job.error = result.ok ? "" : result.error || "Sync failed.";
      job.finishedAt = new Date().toISOString();
    })
    .catch(error => {
      job.status = "failed";
      job.error = error instanceof Error ? error.message : "Sync failed.";
      job.finishedAt = new Date().toISOString();
    });

  return publicSyncJob(job);
}

function getSyncJob(id) {
  const store = syncJobStore();
  const job = id === "latest" ? store.jobs.get(store.latestId) : store.jobs.get(id);
  return job ? publicSyncJob(job) : null;
}

function publicSyncJob(job) {
  return {
    id: job.id,
    status: job.status,
    startedAt: job.startedAt,
    finishedAt: job.finishedAt,
    results: job.results,
    error: job.error,
    request: job.request,
    progress: job.progress
  };
}

function syncJobStore() {
  if (!globalThis[SYNC_JOBS_KEY]) {
    globalThis[SYNC_JOBS_KEY] = { latestId: "", jobs: new Map() };
  }
  return globalThis[SYNC_JOBS_KEY];
}

function syncJobRequestSummary(body) {
  const channels = [];
  const requestedChannels = body?.channels || {};
  if (requestedChannels.metaAds !== false) channels.push("Meta ads");
  if (requestedChannels.instagram !== false) channels.push("Instagram");
  if (requestedChannels.tiktok !== false) channels.push("TikTok");
  const requestedIds = Array.isArray(body?.competitorIds) ? body.competitorIds.filter(Boolean) : [];
  return {
    target: requestedIds.length ? `${requestedIds.length} selected target${requestedIds.length === 1 ? "" : "s"}` : "All social-source targets",
    channels,
    limit: clampInteger(body?.limit, 20, 1, MAX_ITEMS_PER_CHANNEL)
  };
}

function trendingJobRequest(body) {
  const queries = (Array.isArray(body?.queries) ? body.queries : String(body?.queries || "").split(","))
    .map(value => String(value || "").trim())
    .filter(Boolean)
    .slice(0, MAX_TREND_QUERIES);
  const platforms = {
    instagram: body?.platforms?.instagram !== false,
    tiktok: body?.platforms?.tiktok !== false
  };
  const platformKeys = ["instagram", "tiktok"].filter(key => platforms[key]);
  const limit = clampInteger(body?.limit, 20, 1, MAX_ITEMS_PER_CHANNEL);
  return {
    queries,
    platformKeys,
    limit,
    summary: {
      target: queries.length ? `Trending: ${queries.map(query => `"${query}"`).join(", ")}` : "Trending search",
      channels: platformKeys.map(key => (key === "tiktok" ? "TikTok" : "Instagram")),
      limit
    }
  };
}

// Trending discovery: search TikTok by keyword and Instagram by hashtag, keep
// only posts with a known view count above the floor (search results always
// report views, so unknown counts are dropped too), and index them under the
// "Trending" bucket with competitor_id = ''.
async function syncTrending({ queries, platformKeys, limit }, reportProgress = () => {}) {
  const results = [];
  reportProgress({ completed: 0, total: queries.length, active: [], results });
  for (const query of queries) {
    reportProgress({ active: [`Trending “${query}”`] });
    const synced = [];
    const warnings = [];
    for (const platform of platformKeys) {
      try {
        const items = await fetchTrendingItems({ platform, query, limit });
        const posts = dedupeSocialPosts(items.map(item => normalizeSocialPost(item, platform)))
          .filter(post => meetsMinViews(post.views, { requireKnown: true }))
          .slice(0, limit)
          .map(post => ({ ...post, trendQuery: query }));
        const indexed = await indexTrendingPosts(posts, platform);
        synced.push(`${platform}: ${items.length} fetched, ${indexed} saved`);
      } catch (error) {
        warnings.push(
          `${platform === "tiktok" ? "TikTok" : "Instagram"}: ${error instanceof Error ? error.message : "fetch failed"}`
        );
      }
    }
    results.push({ id: `trend-${query}`, name: `Trending "${query}"`, synced, warnings });
    reportProgress({ completed: results.length, active: [], results: [...results] });
  }
  return { ok: true, results, ...await listDiscoveredContent({ limit: 1 }) };
}

async function fetchTrendingItems({ platform, query, limit }) {
  if (platform === "tiktok") {
    return runApifyActorItems({
      actorId: DEFAULT_TIKTOK_ACTOR,
      input: { searchQueries: [query], resultsPerPage: limit },
      timeoutSecs: 150
    });
  }
  const hashtag = query.toLowerCase().replace(/[^\p{L}\p{N}_]+/gu, "");
  if (!hashtag) throw new Error(`"${query}" cannot be turned into an Instagram hashtag.`);
  return runApifyActorItems({
    actorId: TRENDING_INSTAGRAM_ACTOR,
    input: { hashtags: [hashtag], resultsLimit: limit },
    timeoutSecs: 150
  });
}

// Server-side pull of fresh creatives: Meta Ad Library by search term/page
// ids, Instagram + TikTok profiles via Apify actors. Results merge into the
// competitor record exactly like the growth page fetchers do, and the
// upsert indexes them into discovered_content.
async function syncCompetitors(body, reportProgress = () => {}) {
  const competitors = await listCompetitors();
  const requestedIds = Array.isArray(body?.competitorIds) ? body.competitorIds.filter(Boolean) : [];
  const channels = {
    metaAds: body?.channels?.metaAds !== false,
    instagram: body?.channels?.instagram !== false,
    tiktok: body?.channels?.tiktok !== false
  };
  const limit = clampInteger(body?.limit, 20, 1, MAX_ITEMS_PER_CHANNEL);

  let targets;
  if (requestedIds.length) {
    targets = competitors.filter(entry => requestedIds.includes(entry.id) || requestedIds.includes(entry.appId));
  } else {
    targets = competitors.filter(entry => entry.social?.instagramUrl || entry.social?.tiktokUrl);
  }
  targets = targets.slice(0, MAX_SYNC_TARGETS);

  if (!targets.length) {
    return {
      ok: false,
      error: requestedIds.length
        ? "None of the requested competitors were found."
        : "No competitors have Instagram or TikTok profile URLs yet. Pick one explicitly to fetch its Meta ads, or add social sources on the growth page."
    };
  }

  const results = [];
  const active = new Set();
  reportProgress({ completed: 0, total: targets.length, active: [], results });

  for (let index = 0; index < targets.length; index += SYNC_TARGET_CONCURRENCY) {
    const batch = targets.slice(index, index + SYNC_TARGET_CONCURRENCY);
    await Promise.all(batch.map(async competitor => {
      active.add(competitor.name);
      reportProgress({ active: [...active] });
      let result;
      try {
        result = await syncCompetitor(competitor, channels, limit);
      } catch (error) {
        result = {
          id: competitor.id,
          name: competitor.name,
          synced: [],
          warnings: [error instanceof Error ? error.message : "Sync failed"]
        };
      }
      results.push(result);
      active.delete(competitor.name);
      reportProgress({ completed: results.length, active: [...active], results: [...results] });
    }));
  }

  return { ok: true, results, ...await listDiscoveredContent({ limit: 1 }) };
}

async function syncCompetitor(competitor, channels, limit) {
  let record = { ...competitor };
  const synced = [];
  const warnings = [];

  if (channels.metaAds) {
    try {
      const ads = record.ads || {};
      // Page-id queries return full snapshot media (videos, preview images,
      // DCO cards); keyword searches come back media-less. Lock onto page
      // ids learned from previously matched ads whenever we have them.
      const pageIds = String(ads.metaPageIds || "").trim() || derivePageIds(ads.items);
      const result = await fetchMetaAds({
        searchTerm: ads.metaSearchTerm || record.name,
        pageIds,
        country: record.country || "US",
        activeStatus: ads.activeStatus || "ACTIVE",
        mediaType: ads.mediaType || "ALL",
        publisherPlatforms: ads.publisherPlatforms || "facebook,instagram",
        // The Apify ads-library actor rejects runs under 10 charged results.
        limit: Math.max(limit, 10),
        matchPageName: record.name
      });
      record = mergeMetaAdsSnapshot(record, result);
      const learnedPageIds = String(record.ads.metaPageIds || "").trim() || derivePageIds(record.ads.items);
      if (learnedPageIds) {
        record = { ...record, ads: { ...record.ads, metaPageIds: learnedPageIds } };
      }
      synced.push(`meta-ads: ${record.ads.items.length}`);
    } catch (error) {
      warnings.push(`Meta Ad Library: ${error instanceof Error ? error.message : "fetch failed"}`);
    }
  }

  for (const platform of ["instagram", "tiktok"]) {
    if (!channels[platform]) continue;
    const profileUrl = record.social?.[`${platform}Url`] || "";
    if (!profileUrl) continue;
    try {
      const snapshot = await fetchSocialSnapshot({ record, platform, profileUrl, limit });
      const mergedSnapshot = mergeSocialSnapshot(record.social?.[platform], snapshot);
      record = {
        ...record,
        social: { ...(record.social || {}), [platform]: mergedSnapshot }
      };
      synced.push(`${platform}: ${snapshot.count} fetched, ${mergedSnapshot.count} saved`);
    } catch (error) {
      warnings.push(`${platform === "tiktok" ? "TikTok" : "Instagram"}: ${error instanceof Error ? error.message : "fetch failed"}`);
    }
  }

  if (synced.length) {
    await upsertCompetitor(record);
  }
  return { id: competitor.id, name: competitor.name, synced, warnings };
}

async function fetchSocialSnapshot({ record, platform, profileUrl, limit }) {
  const actorId =
    record.social?.[`${platform}ActorId`] ||
    (platform === "tiktok" ? process.env.APIFY_TIKTOK_ACTOR_ID : process.env.APIFY_INSTAGRAM_ACTOR_ID) ||
    (platform === "tiktok" ? DEFAULT_TIKTOK_ACTOR : DEFAULT_INSTAGRAM_ACTOR);
  const input = buildActorInput({
    profileUrl,
    inputJson: record.social?.[`${platform}InputJson`] || "",
    platform,
    limit
  });
  const items = await runApifyActorItems({ actorId, input, timeoutSecs: 150 });
  // Minimum-views rule: drop posts with a known view count under the floor
  // before they ever land on the competitor record. Null views stay
  // (Instagram image posts never report views).
  const posts = dedupeSocialPosts(items.map(item => normalizeSocialPost(item, platform)))
    .filter(post => meetsMinViews(post.views))
    .slice(0, limit);
  return {
    fetchedAt: new Date().toISOString(),
    count: posts.length,
    posts,
    summary: summarizeSocialPosts(posts),
    warnings: []
  };
}

function mergeSocialSnapshot(existing = {}, fresh = {}) {
  const posts = dedupeSocialPosts([...(fresh.posts || []), ...(existing.posts || [])]);
  return {
    ...existing,
    ...fresh,
    count: posts.length,
    posts,
    summary: summarizeSocialPosts(posts),
    warnings: [...(existing.warnings || []), ...(fresh.warnings || [])]
  };
}

function mergeMetaAdsSnapshot(competitor, data = {}) {
  const items = Array.isArray(data.ads) ? data.ads : [];
  const count = Number.isFinite(Number(data.summary?.activeCount)) ? Number(data.summary.activeCount) : items.length;
  const marketing = { ...(competitor.marketing || {}) };
  if (count > 0 && marketing.paidAds !== "Strong channel") {
    marketing.paidAds = "Confirmed active";
  } else if (count === 0 && ["Unknown", "Needs review", "", undefined].includes(marketing.paidAds)) {
    marketing.paidAds = "No evidence";
  }

  return {
    ...competitor,
    ads: {
      ...(competitor.ads || {}),
      provider: data.provider || "apify",
      actorId: data.actorId || "",
      fetchedAt: data.fetchedAt || new Date().toISOString(),
      country: data.country || competitor.country,
      count,
      items,
      summary: data.summary || {},
      warnings: data.warnings || []
    },
    marketing
  };
}

// Most-seen page ids across saved (already brand-filtered) ads, capped at 3.
function derivePageIds(items) {
  const counts = new Map();
  for (const item of Array.isArray(items) ? items : []) {
    const pageId = String(item?.pageId || "").trim();
    if (pageId) counts.set(pageId, (counts.get(pageId) || 0) + 1);
  }
  return [...counts.entries()]
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([pageId]) => pageId)
    .join(",");
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}
