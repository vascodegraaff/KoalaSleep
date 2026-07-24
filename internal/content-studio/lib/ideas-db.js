// Ideas / swipe-file data layer: persists the content-idea cards that used to
// live in the growth tab's localStorage board and the standalone canvas
// prototype, so every studio surface reads one SQLite source of truth. Rows
// are keyed by id; ideas promoted from the media library carry
// source_content_id (a discovered_content.id) so promoting the same creative
// twice returns the existing card instead of duplicating it.

import { getDiscoveredItem } from "./media-library.js";
import { cloudflareDb } from "./cloudflare";

export const IDEA_STATUSES = [
  "Inbox",
  "Adapted",
  "Scripted",
  "Needs app capture",
  "Ready to film",
  "Ready to edit",
  "Scheduled",
  "Posted",
  "Repeat",
  "Kill"
];

// One spec per non-id column: the legacy clients speak camelCase (growth tab
// board and standalone canvas), the table speaks snake_case, and arrays/objects
// are stored as JSON text. `keys` are checked in order, so explicit column
// names win over camelCase aliases.
const IDEA_COLUMNS = [
  { column: "title", definition: "TEXT NOT NULL DEFAULT ''", keys: ["title"], coerce: toText, empty: "" },
  { column: "source_url", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_url", "sourceUrl"], coerce: toText, empty: "" },
  { column: "platform", definition: "TEXT NOT NULL DEFAULT ''", keys: ["platform"], coerce: toText, empty: "" },
  { column: "status", definition: "TEXT NOT NULL DEFAULT 'Inbox'", keys: ["status"], coerce: toStatus, empty: "Inbox" },
  { column: "format", definition: "TEXT NOT NULL DEFAULT ''", keys: ["format"], coerce: toText, empty: "" },
  { column: "creator", definition: "TEXT NOT NULL DEFAULT ''", keys: ["creator"], coerce: toText, empty: "" },
  { column: "hook", definition: "TEXT NOT NULL DEFAULT ''", keys: ["hook"], coerce: toText, empty: "" },
  { column: "angle", definition: "TEXT NOT NULL DEFAULT ''", keys: ["angle"], coerce: toText, empty: "" },
  { column: "cta", definition: "TEXT NOT NULL DEFAULT ''", keys: ["cta"], coerce: toText, empty: "" },
  { column: "description", definition: "TEXT NOT NULL DEFAULT ''", keys: ["description"], coerce: toText, empty: "" },
  { column: "notes", definition: "TEXT NOT NULL DEFAULT ''", keys: ["notes"], coerce: toText, empty: "" },
  { column: "hashtags_json", definition: "TEXT NOT NULL DEFAULT '[]'", keys: ["hashtags_json", "hashtags"], coerce: toHashtagsJson, empty: "[]" },
  { column: "music_title", definition: "TEXT NOT NULL DEFAULT ''", keys: ["music_title", "musicTitle"], coerce: toText, empty: "" },
  { column: "thumbnail_url", definition: "TEXT NOT NULL DEFAULT ''", keys: ["thumbnail_url", "thumbnailUrl"], coerce: toText, empty: "" },
  { column: "metadata_source", definition: "TEXT NOT NULL DEFAULT ''", keys: ["metadata_source", "metadataSource"], coerce: toText, empty: "" },
  {
    column: "metadata_warnings_json",
    definition: "TEXT NOT NULL DEFAULT '[]'",
    keys: ["metadata_warnings_json", "metadata_warnings", "metadataWarnings"],
    coerce: toWarningsJson,
    empty: "[]"
  },
  { column: "source_content_id", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_content_id", "sourceContentId"], coerce: toText, empty: "" },
  { column: "brief_id", definition: "TEXT NOT NULL DEFAULT ''", keys: ["brief_id", "briefId"], coerce: toText, empty: "" },
  { column: "source_channel", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_channel", "sourceChannel"], coerce: toText, empty: "" },
  { column: "source_external_id", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_external_id", "sourceExternalId"], coerce: toText, empty: "" },
  { column: "source_competitor_id", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_competitor_id", "sourceCompetitorId"], coerce: toText, empty: "" },
  { column: "source_competitor_name", definition: "TEXT NOT NULL DEFAULT ''", keys: ["source_competitor_name", "sourceCompetitorName"], coerce: toText, empty: "" },
  {
    column: "source_metadata_json",
    definition: "TEXT NOT NULL DEFAULT '{}'",
    keys: ["source_metadata_json", "source_metadata", "sourceMetadata"],
    coerce: toJsonObjectText,
    empty: "{}"
  },
  { column: "x", definition: "REAL", keys: ["x"], coerce: toNumberOrNull, empty: null },
  { column: "y", definition: "REAL", keys: ["y"], coerce: toNumberOrNull, empty: null },
  { column: "created_at", definition: "TEXT NOT NULL DEFAULT ''", keys: ["created_at", "createdAt"], coerce: toText, empty: "" },
  { column: "updated_at", definition: "TEXT NOT NULL DEFAULT ''", keys: ["updated_at", "updatedAt"], coerce: toText, empty: "" }
];

const INSERT_COLUMNS = ["id", ...IDEA_COLUMNS.map(spec => spec.column)];
const SEARCH_COLUMNS = [
  "title",
  "source_url",
  "platform",
  "status",
  "format",
  "creator",
  "hook",
  "angle",
  "cta",
  "description",
  "notes",
  "hashtags_json",
  "music_title",
  "source_channel",
  "source_external_id",
  "source_competitor_name",
  "source_metadata_json"
];

export async function listIdeas({ status = "", sourceChannel = "", search = "", q = "" } = {}, bindings) {
  const db = cloudflareDb(bindings);
  const where = [];
  const params = [];
  const statusFilter = toText(status).trim();
  const sourceChannelFilter = toText(sourceChannel).trim();
  const searchText = toText(search || q).trim();

  if (statusFilter && statusFilter !== "All") {
    where.push("status = ?");
    params.push(statusFilter);
  }

  if (sourceChannelFilter) {
    where.push("source_channel = ?");
    params.push(sourceChannelFilter);
  }

  if (searchText) {
    where.push(`(${SEARCH_COLUMNS.map(column => `${column} LIKE ?`).join(" OR ")})`);
    params.push(...SEARCH_COLUMNS.map(() => `%${searchText}%`));
  }

  const whereSql = where.length ? `WHERE ${where.join(" AND ")}` : "";
  const statement = db.prepare(`SELECT * FROM ideas ${whereSql} ORDER BY created_at DESC, id ASC`);
  const result = await (params.length ? statement.bind(...params) : statement).all();
  return result.results.map(rowToIdea);
}

export function listVideoInboxIdeas({ search = "" } = {}, bindings) {
  return listIdeas({ sourceChannel: "video-inbox", search }, bindings);
}

export async function getIdea(id, bindings) {
  const row = await cloudflareDb(bindings).prepare("SELECT * FROM ideas WHERE id = ?1").bind(toText(id)).first();
  return row ? rowToIdea(row) : null;
}

export async function getIdeaBySourceContentId(sourceContentId, bindings) {
  const row = await cloudflareDb(bindings)
    .prepare("SELECT * FROM ideas WHERE source_content_id = ?1 LIMIT 1")
    .bind(toText(sourceContentId)).first();
  return row ? rowToIdea(row) : null;
}

export async function getVideoInboxIdeaBySourceUrl(sourceUrl, bindings) {
  const row = await cloudflareDb(bindings)
    .prepare("SELECT * FROM ideas WHERE source_channel = 'video-inbox' AND source_url = ?1 LIMIT 1")
    .bind(toText(sourceUrl)).first();
  return row ? rowToIdea(row) : null;
}

export async function createVideoInboxIdea({ sourceUrl, platform = "Web", notes = "" }, bindings) {
  const url = toText(sourceUrl).trim();
  const existing = await getVideoInboxIdeaBySourceUrl(url, bindings);
  if (existing) return { idea: existing, existing: true };

  return createIdea({
    title: `Saved ${platform || "web"} video`,
    sourceUrl: url,
    platform: platform || "Web",
    status: "Inbox",
    format: "Video",
    notes,
    metadataSource: "video-inbox",
    sourceChannel: "video-inbox",
    sourceMetadata: { savedFrom: "video-inbox" }
  }, bindings);
}

export async function createIdea(fields, bindings) {
  const db = cloudflareDb(bindings);
  const record = normalizeFields(fields);

  // Promoting the same discovered creative twice must land on the same card.
  if (record.source_content_id) {
    const match = await db.prepare("SELECT * FROM ideas WHERE source_content_id = ?1 LIMIT 1").bind(record.source_content_id).first();
    if (match) return { idea: rowToIdea(match), existing: true };
  }
  const collision = await db.prepare("SELECT * FROM ideas WHERE id = ?1").bind(record.id).first();
  if (collision) return { idea: rowToIdea(collision), existing: true };

  await insertIdea(db, record);
  return { idea: await getIdea(record.id, bindings), existing: false };
}

export async function createIdeaFromSourceContent(sourceContentId, overrides = {}, bindings) {
  const item = await getDiscoveredItem(toText(sourceContentId).trim(), bindings);
  if (!item) return null;

  const sourceFields = ideaFieldsFromDiscoveredItem(item);
  return createIdea({
    ...sourceFields,
    ...(overrides && typeof overrides === "object" ? overrides : {}),
    sourceContentId: item.id,
    sourceChannel: item.channel,
    sourceExternalId: item.externalId,
    sourceCompetitorId: item.competitorId,
    sourceCompetitorName: item.competitorName,
    sourceMetadata: sourceFields.sourceMetadata
  }, bindings);
}

export async function updateIdea(id, patch, bindings) {
  const db = cloudflareDb(bindings);
  const key = toText(id);
  const row = await db.prepare("SELECT * FROM ideas WHERE id = ?1").bind(key).first();
  if (!row) return null;

  const source = patch && typeof patch === "object" ? patch : {};
  const record = {};
  for (const spec of IDEA_COLUMNS) {
    const value = firstDefined(source, spec.keys);
    record[spec.column] = value === undefined ? row[spec.column] : spec.coerce(value);
  }
  if (firstDefined(source, ["updated_at", "updatedAt"]) === undefined) {
    record.updated_at = new Date().toISOString();
  }

  await db.prepare(`
    UPDATE ideas SET ${IDEA_COLUMNS.map(spec => `${spec.column} = ?`).join(", ")}
    WHERE id = ?
  `).bind(...IDEA_COLUMNS.map(spec => record[spec.column]), key).run();

  return getIdea(key, bindings);
}

export function moveIdea(id, fields = {}, bindings) {
  const patch = {};
  for (const key of ["status", "x", "y"]) {
    if (fields[key] !== undefined) patch[key] = fields[key];
  }
  return updateIdea(id, patch, bindings);
}

export async function deleteIdea(id, bindings) {
  const result = await cloudflareDb(bindings).prepare("DELETE FROM ideas WHERE id = ?1").bind(toText(id)).run();
  return Number(result.meta?.changes || 0) > 0;
}

// Whole-board saves (e.g. persisting card positions after a drag): insert new
// cards, overwrite existing ones, keep the original created_at.
export async function bulkUpsertIdeas(ideas, bindings) {
  const db = cloudflareDb(bindings);
  const upsert = prepareUpsert(db);
  const statements = [];
  const savedIds = [];

  for (const fields of Array.isArray(ideas) ? ideas : []) {
    if (!fields || typeof fields !== "object") continue;
    const record = normalizeFields(fields);
    statements.push(upsert.bind(...INSERT_COLUMNS.map(column => record[column])));
    savedIds.push(record.id);
  }
  if (statements.length) await db.batch(statements);
  const saved = await Promise.all(savedIds.map(id => getIdea(id, bindings)));
  return saved.filter(Boolean);
}

// One-time migrations from the legacy clients: upsert by id, source_content_id,
// then source_url so rerunning an import updates cards instead of duplicating
// them.
export async function importIdeas(ideas, bindings) {
  const db = cloudflareDb(bindings);
  const upsert = prepareUpsert(db);
  const byId = db.prepare("SELECT * FROM ideas WHERE id = ?");
  const bySourceContent = db.prepare("SELECT * FROM ideas WHERE source_content_id = ? LIMIT 1");
  const bySourceUrl = db.prepare("SELECT * FROM ideas WHERE source_url = ? LIMIT 1");
  let inserted = 0;
  let updated = 0;
  let skipped = 0;
  const saved = [];

  for (const fields of Array.isArray(ideas) ? ideas : []) {
    if (!fields || typeof fields !== "object") {
      skipped += 1;
      continue;
    }

    const record = normalizeFields(fields);
    const existing =
      await byId.bind(record.id).first() ||
      (record.source_content_id ? await bySourceContent.bind(record.source_content_id).first() : null) ||
      (record.source_url ? await bySourceUrl.bind(record.source_url).first() : null);

    if (existing) {
      record.id = existing.id;
      record.created_at = existing.created_at || record.created_at;
      updated += 1;
    } else {
      inserted += 1;
    }

    await upsert.bind(...INSERT_COLUMNS.map(column => record[column])).run();
    const idea = await getIdea(record.id, bindings);
    if (idea) saved.push(idea);
  }

  return {
    imported: inserted + updated,
    inserted,
    updated,
    skipped,
    ideas: saved
  };
}

function prepareUpsert(db) {
  const updatable = IDEA_COLUMNS.map(spec => spec.column).filter(column => column !== "created_at");
  return db.prepare(`
    INSERT INTO ideas (${INSERT_COLUMNS.join(", ")})
    VALUES (${INSERT_COLUMNS.map(() => "?").join(", ")})
    ON CONFLICT(id) DO UPDATE SET
      ${updatable.map(column => `${column} = excluded.${column}`).join(",\n      ")}
  `);
}

function insertIdea(db, record) {
  return db.prepare(`
    INSERT INTO ideas (${INSERT_COLUMNS.join(", ")})
    VALUES (${INSERT_COLUMNS.map(() => "?").join(", ")})
  `).bind(...INSERT_COLUMNS.map(column => record[column])).run();
}

function normalizeFields(fields) {
  const source = fields && typeof fields === "object" ? fields : {};
  const now = new Date().toISOString();
  const record = { id: toText(source.id) || crypto.randomUUID() };
  for (const spec of IDEA_COLUMNS) {
    const value = firstDefined(source, spec.keys);
    record[spec.column] = value === undefined ? spec.empty : spec.coerce(value);
  }
  if (!record.created_at) record.created_at = now;
  if (!record.updated_at) record.updated_at = now;
  return record;
}

function rowToIdea(row) {
  return {
    id: row.id,
    title: row.title,
    sourceUrl: row.source_url,
    platform: row.platform,
    status: row.status,
    format: row.format,
    creator: row.creator,
    hook: row.hook,
    angle: row.angle,
    cta: row.cta,
    description: row.description,
    notes: row.notes,
    hashtags: parseJsonArray(row.hashtags_json),
    musicTitle: row.music_title,
    thumbnailUrl: row.thumbnail_url,
    metadataSource: row.metadata_source,
    metadataWarnings: parseJsonArray(row.metadata_warnings_json),
    sourceContentId: row.source_content_id,
    briefId: row.brief_id,
    sourceChannel: row.source_channel,
    sourceExternalId: row.source_external_id,
    sourceCompetitorId: row.source_competitor_id,
    sourceCompetitorName: row.source_competitor_name,
    sourceMetadata: parseJsonObject(row.source_metadata_json),
    x: row.x,
    y: row.y,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

function ideaFieldsFromDiscoveredItem(item) {
  const platform = sourcePlatformLabel(item.channel);
  const caption = toText(item.caption).trim();
  const hook = firstText(item.hook, firstSentence(caption));
  const creator = firstText(item.competitorName, item.extra?.ownerUsername);
  const hashtags = Array.isArray(item.extra?.hashtags) ? item.extra.hashtags : extractHashtags(caption);
  const metrics = {
    views: item.views,
    likes: item.likes,
    comments: item.comments,
    shares: item.shares,
    engagement: item.engagement,
    daysActive: item.daysActive
  };

  return {
    title: truncate(firstText(hook, caption, creator, `${platform} idea`), 96),
    sourceUrl: item.url,
    platform,
    status: "Inbox",
    format: item.format || (item.channel === "meta-ad" ? "Ad" : "Post"),
    creator,
    hook,
    description: caption,
    notes: sourceNotes(item, metrics),
    hashtags,
    thumbnailUrl: item.thumbnailUrl,
    metadataSource: "media-library",
    sourceContentId: item.id,
    sourceChannel: item.channel,
    sourceExternalId: item.externalId,
    sourceCompetitorId: item.competitorId,
    sourceCompetitorName: item.competitorName,
    sourceMetadata: {
      channel: item.channel,
      url: item.url,
      competitorId: item.competitorId,
      competitorName: item.competitorName,
      postedAt: item.postedAt,
      startAt: item.startAt,
      stopAt: item.stopAt,
      firstSeenAt: item.firstSeenAt,
      lastSeenAt: item.lastSeenAt,
      metrics,
      extra: item.extra || {}
    }
  };
}

function sourcePlatformLabel(channel) {
  if (channel === "meta-ad") return "Meta Ad";
  if (channel === "instagram") return "Instagram";
  if (channel === "tiktok") return "TikTok";
  return toText(channel) || "Web";
}

function sourceNotes(item, metrics) {
  return [
    item.competitorName ? `Competitor: ${item.competitorName}` : "",
    item.channel ? `Source channel: ${sourcePlatformLabel(item.channel)}` : "",
    item.postedAt ? `Posted: ${item.postedAt}` : "",
    item.startAt ? `Ad start: ${item.startAt}` : "",
    metrics.views !== null && metrics.views !== undefined ? `Views: ${metrics.views}` : "",
    metrics.likes !== null && metrics.likes !== undefined ? `Likes: ${metrics.likes}` : ""
  ]
    .filter(Boolean)
    .join("\n");
}

function firstDefined(source, keys) {
  for (const key of keys) {
    if (source[key] !== undefined) return source[key];
  }
  return undefined;
}

function firstText(...values) {
  for (const value of values) {
    const text = toText(value).trim();
    if (text) return text;
  }
  return "";
}

function firstSentence(value) {
  const text = toText(value).replace(/\s+/g, " ").trim();
  if (!text) return "";
  const match = text.match(/^.{1,180}?(?:[.!?](?=\s|$)|$)/);
  return (match?.[0] || text).trim();
}

function truncate(value, maxLength) {
  const text = toText(value).trim();
  return text.length > maxLength ? `${text.slice(0, maxLength - 3).trim()}...` : text;
}

function extractHashtags(value) {
  return Array.from(new Set(toText(value).match(/#[\p{L}\p{N}_]+/gu) || [])).slice(0, 20);
}

function toText(value) {
  return value === null || value === undefined ? "" : String(value);
}

function toStatus(value) {
  const status = toText(value).trim();
  return IDEA_STATUSES.includes(status) ? status : "Inbox";
}

function toNumberOrNull(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function toHashtagsJson(value) {
  const fromArray = arrayOfStrings(value);
  if (fromArray) return JSON.stringify(fromArray);
  const raw = toText(value).trim();
  if (!raw) return "[]";
  // Loose string input: split like the growth tab's splitTags does.
  return JSON.stringify(raw.split(/[\s,]+/).map(tag => tag.trim()).filter(Boolean));
}

function toWarningsJson(value) {
  const fromArray = arrayOfStrings(value);
  if (fromArray) return JSON.stringify(fromArray);
  const raw = toText(value).trim();
  if (!raw) return "[]";
  // Warnings are sentences; a bare string becomes a single-entry list.
  return JSON.stringify([raw]);
}

function toJsonObjectText(value) {
  let object = value;
  if (typeof value === "string") {
    const raw = value.trim();
    if (!raw) return "{}";
    try {
      object = JSON.parse(raw);
    } catch {
      return "{}";
    }
  }
  if (!object || typeof object !== "object" || Array.isArray(object)) return "{}";
  try {
    return JSON.stringify(object);
  } catch {
    return "{}";
  }
}

// Returns a clean string array for array input or JSON-array text, else null.
function arrayOfStrings(value) {
  let list = value;
  if (typeof value === "string") {
    try {
      list = JSON.parse(value);
    } catch {
      return null;
    }
  }
  if (!Array.isArray(list)) return null;
  return list.map(item => toText(item).trim()).filter(Boolean);
}

function parseJsonArray(text) {
  try {
    const parsed = JSON.parse(text || "[]");
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function parseJsonObject(text) {
  try {
    const parsed = JSON.parse(text || "{}");
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {};
  } catch {
    return {};
  }
}
