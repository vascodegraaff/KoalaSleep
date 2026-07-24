// Media library: promotes every competitor Meta ad, Instagram post, and
// TikTok post out of the competitor data_json blobs into first-class
// discovered_content rows, so the /media page can filter, sort, and search
// creatives across channels with per-channel metrics. Rows are upserted on
// every competitor save, keyed by channel + external id, and keep the first
// time we saw an item plus any locally cached thumbnail.

import { createHash } from "node:crypto";

import { MIN_SOCIAL_VIEWS } from "./social-posts";
import { cloudflareDb } from "./cloudflare";

const INDEXED_KEY = "media_library_indexed_v1";
const MIN_VIEWS_CLEANUP_KEY = "media_min_views_v1";

export const MEDIA_LIBRARY_CHANNELS = ["meta-ad", "instagram", "tiktok"];

export async function indexCompetitorContent(competitor, bindings) {
  if (!competitor || typeof competitor !== "object") return 0;
  const db = cloudflareDb(bindings);
  const rows = extractRows(competitor);

  const now = new Date().toISOString();
  const upsert = db.prepare(`
    INSERT INTO discovered_content (
      id, channel, external_id, competitor_id, competitor_name, url,
      hook, caption, format, thumbnail_url, video_url, thumb_file,
      posted_at, start_at, stop_at, days_active,
      views, likes, comments, shares, engagement,
      extra_json, first_seen_at, last_seen_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      competitor_id = excluded.competitor_id,
      competitor_name = excluded.competitor_name,
      url = CASE WHEN excluded.url != '' THEN excluded.url ELSE discovered_content.url END,
      hook = CASE WHEN excluded.hook != '' THEN excluded.hook ELSE discovered_content.hook END,
      caption = CASE WHEN excluded.caption != '' THEN excluded.caption ELSE discovered_content.caption END,
      format = excluded.format,
      thumbnail_url = CASE WHEN excluded.thumbnail_url != '' THEN excluded.thumbnail_url ELSE discovered_content.thumbnail_url END,
      video_url = CASE WHEN excluded.video_url != '' THEN excluded.video_url ELSE discovered_content.video_url END,
      posted_at = CASE WHEN excluded.posted_at != '' THEN excluded.posted_at ELSE discovered_content.posted_at END,
      start_at = CASE WHEN excluded.start_at != '' THEN excluded.start_at ELSE discovered_content.start_at END,
      stop_at = CASE WHEN excluded.stop_at != '' THEN excluded.stop_at ELSE discovered_content.stop_at END,
      days_active = COALESCE(excluded.days_active, discovered_content.days_active),
      views = COALESCE(excluded.views, discovered_content.views),
      likes = COALESCE(excluded.likes, discovered_content.likes),
      comments = COALESCE(excluded.comments, discovered_content.comments),
      shares = COALESCE(excluded.shares, discovered_content.shares),
      engagement = COALESCE(excluded.engagement, discovered_content.engagement),
      extra_json = excluded.extra_json,
      last_seen_at = excluded.last_seen_at
  `);

  const statements = rows.map(row =>
      upsert.bind(
        row.id,
        row.channel,
        row.externalId,
        row.competitorId,
        row.competitorName,
        row.url,
        row.hook,
        row.caption,
        row.format,
        row.thumbnailUrl,
        row.videoUrl,
        row.postedAt,
        row.startAt,
        row.stopAt,
        row.daysActive,
        row.views,
        row.likes,
        row.comments,
        row.shares,
        row.engagement,
        JSON.stringify(row.extra || {}),
        now,
        now
      )
  );
  if (statements.length) await db.batch(statements);

  return rows.length;
}

// Trending search results share the discovered_content table but belong to no
// competitor: competitor_id stays '' so reindex never wipes them and the
// Trending pill can filter on it.
export function indexTrendingPosts(posts, platform, bindings) {
  return indexCompetitorContent({
    id: "",
    name: "Trending",
    social: { [platform]: { posts: Array.isArray(posts) ? posts : [] } }
  }, bindings);
}

export async function reindexAllCompetitors(competitors, bindings) {
  // Only clear competitor-sourced rows: trending discoveries live in the same
  // table with competitor_id = '' and have no blob to re-extract from.
  const db = cloudflareDb(bindings);
  await db.prepare("DELETE FROM discovered_content WHERE competitor_id != ''").run();
  let indexed = 0;
  for (const competitor of Array.isArray(competitors) ? competitors : []) {
    try {
      indexed += await indexCompetitorContent(competitor, bindings);
    } catch {
      // One bad blob must not sink the reindex.
    }
  }
  await setSetting(db, INDEXED_KEY, new Date().toISOString());
  return indexed;
}

export async function isMediaLibraryIndexed(bindings) {
  return Boolean(await getSetting(cloudflareDb(bindings), INDEXED_KEY));
}

export async function listDiscoveredContent({
  library = "",
  channel = "",
  competitorId = "",
  q = "",
  sort = "recent",
  winnersOnly = false,
  trendingOnly = false,
  limit = 120,
  offset = 0
} = {}, bindings) {
  const db = cloudflareDb(bindings);
  const where = [];
  const params = [];

  if (library === "meta") {
    where.push("channel = ?");
    params.push("meta-ad");
  } else if (library === "social") {
    if (["instagram", "tiktok"].includes(channel)) {
      where.push("channel = ?");
      params.push(channel);
    } else {
      where.push("channel IN (?, ?)");
      params.push("instagram", "tiktok");
    }
  } else if (channel && MEDIA_LIBRARY_CHANNELS.includes(channel)) {
    where.push("channel = ?");
    params.push(channel);
  }
  if (winnersOnly) {
    where.push("channel = ? AND days_active >= 90");
    params.push("meta-ad");
  }
  if (trendingOnly) {
    where.push("competitor_id = ''");
  } else if (competitorId) {
    where.push("competitor_id = ?");
    params.push(competitorId);
  }
  const query = String(q || "").trim();
  if (query) {
    where.push("(hook LIKE ? OR caption LIKE ? OR competitor_name LIKE ? OR format LIKE ? OR extra_json LIKE ?)");
    const like = `%${query}%`;
    params.push(like, like, like, like, like);
  }

  const whereSql = where.length ? `WHERE ${where.join(" AND ")}` : "";
  const orderSql = orderClause(sort);
  const cappedLimit = clampInteger(limit, 120, 1, 500);
  const cappedOffset = Math.max(0, Math.round(Number(offset) || 0));

  const rowsResult = await db
    .prepare(`SELECT * FROM discovered_content ${whereSql} ${orderSql} LIMIT ? OFFSET ?`)
    .bind(...params, cappedLimit, cappedOffset).all();
  const totalRow = await db
    .prepare(`SELECT COUNT(*) AS count FROM discovered_content ${whereSql}`)
    .bind(...params).first();

  return {
    items: rowsResult.results.map(rowToItem),
    total: Number(totalRow?.count || 0),
    stats: await libraryStats(db)
  };
}

export async function getDiscoveredItem(id, bindings) {
  const row = await cloudflareDb(bindings)
    .prepare("SELECT * FROM discovered_content WHERE id = ?1")
    .bind(String(id || "")).first();
  return row ? rowToItem(row) : null;
}

export async function setThumbFile(id, fileName, bindings) {
  await cloudflareDb(bindings)
    .prepare("UPDATE discovered_content SET thumb_file = ?1 WHERE id = ?2")
    .bind(String(fileName || ""), String(id || "")).run();
}

async function libraryStats(db) {
  const channels = { "meta-ad": 0, instagram: 0, tiktok: 0 };
  const channelRows = await db.prepare("SELECT channel, COUNT(*) AS count FROM discovered_content GROUP BY channel").all();
  for (const row of channelRows.results) {
    channels[row.channel] = row.count;
  }
  const competitors = (await db
    .prepare(`
      SELECT competitor_id AS id, competitor_name AS name, COUNT(*) AS count
      FROM discovered_content
      WHERE competitor_id != ''
      GROUP BY competitor_id, competitor_name
      ORDER BY count DESC, name ASC
    `)
    .all()).results;
  const trending = await db
    .prepare("SELECT COUNT(*) AS count FROM discovered_content WHERE competitor_id = ''")
    .first("count");
  const latest = await db.prepare("SELECT MAX(last_seen_at) AS latest FROM discovered_content").first("latest") || "";
  const winners = await db
    .prepare(`
      SELECT COUNT(*) AS count, MAX(days_active) AS max_days
      FROM discovered_content
      WHERE channel = 'meta-ad' AND days_active >= 90
    `)
    .first();
  const winnerCompetitors = (await db
    .prepare(`
      SELECT competitor_id AS id, competitor_name AS name, COUNT(*) AS count, MAX(days_active) AS maxDays
      FROM discovered_content
      WHERE channel = 'meta-ad' AND days_active >= 90 AND competitor_id != ''
      GROUP BY competitor_id, competitor_name
      ORDER BY count DESC, maxDays DESC, name ASC
    `)
    .all()).results;

  return {
    total: Object.values(channels).reduce((sum, count) => sum + count, 0),
    channels,
    competitors,
    trending,
    winners: {
      total: winners.count || 0,
      maxDays: winners.max_days || 0,
      competitors: winnerCompetitors
    },
    latestSeenAt: latest
  };
}

function orderClause(sort) {
  switch (sort) {
    case "views":
      return "ORDER BY views IS NULL, views DESC";
    case "likes":
      return "ORDER BY likes IS NULL, likes DESC";
    case "engagement":
      return "ORDER BY engagement IS NULL OR engagement = 0, engagement DESC";
    case "running":
      return "ORDER BY days_active IS NULL, days_active DESC";
    case "winners":
      return `
        ORDER BY
          CASE WHEN channel = 'meta-ad' AND days_active >= 90 THEN 0 ELSE 1 END,
          days_active IS NULL,
          days_active DESC,
          COALESCE(NULLIF(start_at, ''), first_seen_at) DESC
      `;
    case "recent":
    default:
      return "ORDER BY COALESCE(NULLIF(posted_at, ''), NULLIF(start_at, ''), first_seen_at) DESC";
  }
}

function rowToItem(row) {
  let extra = {};
  try {
    extra = JSON.parse(row.extra_json || "{}");
  } catch {
    extra = {};
  }
  const thumbnailUrl = row.thumbnail_url || (row.channel === "tiktok" && row.url ? "tiktok-oembed" : "");
  const format = row.video_url ? "video" : thumbnailUrl && row.channel === "meta-ad" ? "image" : row.format;
  return {
    id: row.id,
    channel: row.channel,
    externalId: row.external_id,
    competitorId: row.competitor_id,
    competitorName: row.competitor_name,
    url: row.url,
    hook: row.hook,
    caption: row.caption,
    format,
    thumbnailUrl,
    videoUrl: row.video_url,
    thumbFile: row.thumb_file,
    postedAt: row.posted_at,
    startAt: row.start_at,
    stopAt: row.stop_at,
    daysActive: row.days_active,
    views: row.views,
    likes: row.likes,
    comments: row.comments,
    shares: row.shares,
    engagement: row.engagement,
    extra,
    provenWinner: row.channel === "meta-ad" && Number(row.days_active || 0) >= 90,
    firstSeenAt: row.first_seen_at,
    lastSeenAt: row.last_seen_at
  };
}

function extractRows(competitor) {
  const rows = [];
  const competitorId = String(competitor.id || "");
  const competitorName = String(competitor.name || "Unknown");

  for (const item of competitor.ads?.items || []) {
    if (!item || typeof item !== "object") continue;
    const body = firstString(item.body, item.title, item.description);
    if (!item.id && !body) continue;
    const startAt = normalizeDate(item.startAt || item.createdAt);
    const stopAt = normalizeDate(item.stopAt);
    const thumbnailUrl = firstString(
      item.imageUrl,
      item.thumbnailUrl,
      item.previewImageUrl,
      item.videoPreviewImageUrl,
      item.media?.imageUrl,
      item.media?.thumbnailUrl
    );
    const videoUrl = firstString(item.videoUrl, item.videoHdUrl, item.videoSdUrl, item.media?.videoUrl);
    rows.push({
      id: contentId("meta-ad", item.id, `${item.pageId || ""}:${body}`),
      channel: "meta-ad",
      externalId: String(item.id || ""),
      competitorId,
      competitorName,
      url: String(item.snapshotUrl || ""),
      hook: firstString(item.hook, item.title, item.body).slice(0, 300),
      caption: String(item.body || "").slice(0, 4000),
      format: String(item.mediaType || (videoUrl ? "video" : thumbnailUrl ? "image" : "ad")),
      thumbnailUrl,
      videoUrl,
      postedAt: startAt,
      startAt,
      stopAt,
      daysActive: daysBetween(startAt, stopAt),
      views: null,
      likes: null,
      comments: null,
      shares: null,
      engagement: null,
      extra: {
        pageName: item.pageName || "",
        platforms: Array.isArray(item.platforms) ? item.platforms : [],
        mediaType: item.mediaType || "",
        title: item.title || "",
        description: item.description || ""
      }
    });
  }

  for (const platform of ["instagram", "tiktok"]) {
    for (const post of competitor.social?.[platform]?.posts || []) {
      if (!post || typeof post !== "object") continue;
      const thumbnailUrl = firstString(post.thumbnailUrl, post.imageUrl, ...(post.images || []));
      const hasMetrics = [post.views, post.likes, post.comments, post.shares].some(value => value !== null && value !== undefined);
      const hasSubstance = post.id || post.caption || thumbnailUrl || post.videoUrl || hasMetrics;
      if (!hasSubstance) continue;
      // Known view counts below the floor are noise; null views (Instagram
      // image posts never report them) stay in.
      const views = toNumberOrNull(post.views);
      if (views !== null && views < MIN_SOCIAL_VIEWS) continue;
      rows.push({
        id: contentId(platform, post.id, post.url || post.caption),
        channel: platform,
        externalId: String(post.id || ""),
        competitorId,
        competitorName,
        url: String(post.url || ""),
        hook: String(post.hook || "").slice(0, 300),
        caption: String(post.caption || "").slice(0, 4000),
        format: String(post.format || "post"),
        thumbnailUrl,
        videoUrl: String(post.videoUrl || ""),
        postedAt: normalizeDate(post.timestamp),
        startAt: "",
        stopAt: "",
        daysActive: null,
        views,
        likes: toNumberOrNull(post.likes),
        comments: toNumberOrNull(post.comments),
        shares: toNumberOrNull(post.shares),
        engagement: toNumberOrNull(post.engagement),
        extra: {
          ownerUsername: post.ownerUsername || "",
          hashtags: Array.isArray(post.hashtags) ? post.hashtags.slice(0, 20) : [],
          imageCount: Array.isArray(post.images) ? post.images.length : 0,
          ...(post.trendQuery ? { trendQuery: String(post.trendQuery) } : {})
        }
      });
    }
  }

  return rows;
}

function contentId(channel, externalId, fallbackSeed) {
  const key = String(externalId || "").trim();
  if (key) return `${channel}:${key}`;
  const seed = String(fallbackSeed || "").trim();
  if (!seed) return "";
  return `${channel}:${createHash("md5").update(seed).digest("hex").slice(0, 16)}`;
}

// Timestamps arrive as ISO strings, date-only strings, or unix epochs
// (seconds or milliseconds) depending on the Apify actor.
function normalizeDate(value) {
  if (value === null || value === undefined || value === "") return "";
  const raw = String(value).trim();
  if (/^\d{9,13}$/.test(raw)) {
    const epoch = Number(raw) * (raw.length <= 10 ? 1000 : 1);
    const date = new Date(epoch);
    return Number.isNaN(date.getTime()) ? "" : date.toISOString();
  }
  const date = new Date(raw);
  return Number.isNaN(date.getTime()) ? "" : date.toISOString();
}

function daysBetween(startAt, stopAt) {
  if (!startAt) return null;
  const start = new Date(startAt).getTime();
  if (Number.isNaN(start)) return null;
  const end = stopAt ? new Date(stopAt).getTime() : Date.now();
  if (Number.isNaN(end) || end < start) return 1;
  return Math.max(1, Math.round((end - start) / 86400000) + 1);
}

function firstString(...values) {
  for (const value of values) {
    const text = String(value || "").trim();
    if (text) return text;
  }
  return "";
}

function toNumberOrNull(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}

async function getSetting(db, key) {
  return (await db.prepare("SELECT value FROM settings WHERE key = ?1").bind(key).first())?.value || "";
}

function setSetting(db, key, value) {
  return db.prepare(`
    INSERT INTO settings (key, value)
    VALUES (?1, ?2)
    ON CONFLICT(key) DO UPDATE SET value = excluded.value
  `).bind(key, value).run();
}
