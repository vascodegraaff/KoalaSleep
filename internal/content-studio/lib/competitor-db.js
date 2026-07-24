import { seedCompetitorInputs } from "./competitor-seeds";
import { indexCompetitorContent } from "./media-library";
import { cloudflareDb } from "./cloudflare";

const DB_VERSION = 1;
const SEEDED_KEY = "competitors_seeded_v1";

export async function listCompetitors(bindings) {
  const db = cloudflareDb(bindings);
  await seedCompetitorsIfNeeded(db);
  const result = await db
    .prepare("SELECT data_json FROM competitors ORDER BY sort_order ASC, name ASC")
    .all();
  return result.results
    .map(row => parseCompetitor(row.data_json))
    .filter(Boolean);
}

export async function replaceCompetitors(competitors, bindings) {
  if (!Array.isArray(competitors)) {
    throw new Error("competitors must be an array");
  }

  const db = cloudflareDb(bindings);
  const now = new Date().toISOString();
  const normalized = competitors.map((competitor, index) => sanitizeCompetitorRecord(competitor, index, now));
  const ids = normalized.map(competitor => competitor.id).filter(Boolean);

  const statements = [];
  if (ids.length) {
    const placeholders = ids.map((_, index) => `?${index + 1}`).join(",");
    statements.push(db.prepare(`DELETE FROM competitors WHERE id NOT IN (${placeholders})`).bind(...ids));
  } else {
    statements.push(db.prepare("DELETE FROM competitors"));
  }

  const upsert = db.prepare(`
      INSERT INTO competitors (
        id, app_id, name, country, sort_order, data_json, created_at, updated_at
      ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
      ON CONFLICT(id) DO UPDATE SET
        app_id = excluded.app_id,
        name = excluded.name,
        country = excluded.country,
        sort_order = excluded.sort_order,
        data_json = excluded.data_json,
        updated_at = excluded.updated_at
  `);

  for (const competitor of normalized) {
    statements.push(upsert.bind(
        competitor.id,
        competitor.appId || null,
        competitor.name || "Untitled competitor",
        competitor.country || "US",
        Number.isFinite(competitor.order) ? competitor.order : 0,
        JSON.stringify(competitor),
        competitor.createdAt || now,
        competitor.updatedAt || now
    ));
  }
  statements.push(settingStatement(db, SEEDED_KEY, now));
  await db.batch(statements);

  // After the commit (the library writes on its own connection): promote any
  // fetched ads/posts into discovered_content for the media library.
  for (const competitor of normalized) {
    try {
      await indexCompetitorContent(competitor, bindings);
    } catch {
      // Library indexing must never fail a competitor save.
    }
  }

  return listCompetitors(bindings);
}

export async function upsertCompetitor(competitor, bindings) {
  if (!competitor || typeof competitor !== "object") {
    throw new Error("competitor must be an object");
  }

  const db = cloudflareDb(bindings);
  await seedCompetitorsIfNeeded(db);
  const now = new Date().toISOString();
  const existingOrder = Number.isFinite(competitor.order)
    ? competitor.order
    : Number((await db.prepare("SELECT COUNT(*) AS count FROM competitors").first())?.count || 0);
  const record = sanitizeCompetitorRecord(competitor, existingOrder, now);
  record.updatedAt = now;

  db.prepare(`
    INSERT INTO competitors (
      id, app_id, name, country, sort_order, data_json, created_at, updated_at
    ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
    ON CONFLICT(id) DO UPDATE SET
      app_id = excluded.app_id,
      name = excluded.name,
      country = excluded.country,
      sort_order = excluded.sort_order,
      data_json = excluded.data_json,
      updated_at = excluded.updated_at
  `).bind(
    record.id,
    record.appId || null,
    record.name || "Untitled competitor",
    record.country || "US",
    Number.isFinite(record.order) ? record.order : 0,
    JSON.stringify(record),
    record.createdAt || now,
    record.updatedAt
  ).run();

  try {
    await indexCompetitorContent(record, bindings);
  } catch {
    // Library indexing must never fail a competitor save.
  }

  return record;
}

async function seedCompetitorsIfNeeded(db) {
  const count = Number((await db.prepare("SELECT COUNT(*) AS count FROM competitors").first())?.count || 0);
  const seededAt = await getSetting(db, SEEDED_KEY);
  if (count > 0 || seededAt) return;

  const now = new Date().toISOString();
  const insert = db.prepare(`
    INSERT INTO competitors (
      id, app_id, name, country, sort_order, data_json, created_at, updated_at
    ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
  `);

  const statements = seedCompetitorInputs.map((competitor, index) => {
      const record = sanitizeCompetitorRecord(competitor, index, now);
      return insert.bind(
        record.id,
        record.appId || null,
        record.name,
        record.country,
        record.order,
        JSON.stringify(record),
        record.createdAt,
        record.updatedAt
      );
    });
  statements.push(settingStatement(db, SEEDED_KEY, now));
  await db.batch(statements);
}

function sanitizeCompetitorRecord(competitor = {}, index = 0, now = new Date().toISOString()) {
  const appId = String(competitor.appId || parseAppId(competitor.sourceUrl || "") || "").trim();
  const name = competitor.name || inferName(competitor.sourceUrl) || "Untitled competitor";
  const id = competitor.id || (appId ? `competitor-${appId}` : `competitor-${Date.now()}-${index}`);
  return {
    ...competitor,
    id,
    appId,
    sourceUrl: competitor.sourceUrl || (appId ? `https://www.appstoretracker.com/app/app-${appId}` : ""),
    trackerUrl: competitor.trackerUrl || (appId ? `https://www.appstoretracker.com/app/app-${appId}` : competitor.sourceUrl || ""),
    name,
    country: normalizeCountry(competitor.country || "US"),
    metrics: competitor.metrics && typeof competitor.metrics === "object" ? competitor.metrics : {},
    topCountries: Array.isArray(competitor.topCountries) ? competitor.topCountries : [],
    screenshots: Array.isArray(competitor.screenshots) ? competitor.screenshots : [],
    marketing:
      competitor.marketing && typeof competitor.marketing === "object"
        ? competitor.marketing
        : {
            paidAds: "Unknown",
            organicSocial: "Unknown",
            ugcCreators: "Unknown",
            evidenceUrls: "",
            notes: ""
          },
    ads:
      competitor.ads && typeof competitor.ads === "object"
        ? competitor.ads
        : {
            metaSearchTerm: name,
            metaPageIds: "",
            activeStatus: "ACTIVE",
            mediaType: "ALL",
            publisherPlatforms: "facebook,instagram",
            fetchedAt: "",
            count: 0,
            items: [],
            summary: {},
            warnings: []
          },
    social:
      competitor.social && typeof competitor.social === "object"
        ? competitor.social
        : {
            instagramUrl: "",
            instagramActorId: "",
            instagramInputJson: "",
            instagram: { fetchedAt: "", count: 0, posts: [], summary: {}, warnings: [] },
            tiktokUrl: "",
            tiktokActorId: "",
            tiktokInputJson: "",
            tiktok: { fetchedAt: "", count: 0, posts: [], summary: {}, warnings: [] }
          },
    order: Number.isFinite(competitor.order) ? competitor.order : index,
    createdAt: competitor.createdAt || now,
    updatedAt: competitor.updatedAt || now
  };
}

function parseCompetitor(value) {
  try {
    return JSON.parse(value);
  } catch {
    return null;
  }
}

function parseAppId(value) {
  return String(value || "").match(/(\d{8,})/)?.[1] || "";
}

function inferName(value) {
  try {
    const url = new URL(value);
    const slug = url.pathname
      .split("/")
      .filter(Boolean)
      .pop()
      ?.replace(/-\d+$/, "")
      .replace(/^app-/, "");
    if (!slug) return "";
    return slug
      .split("-")
      .filter(Boolean)
      .map(word => word.charAt(0).toUpperCase() + word.slice(1))
      .join(" ");
  } catch {
    return "";
  }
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

async function getSetting(db, key) {
  return (await db.prepare("SELECT value FROM settings WHERE key = ?1").bind(key).first())?.value || "";
}

function settingStatement(db, key, value) {
  return db.prepare(`
    INSERT INTO settings (key, value)
    VALUES (?1, ?2)
    ON CONFLICT(key) DO UPDATE SET value = excluded.value
  `).bind(key, value);
}
