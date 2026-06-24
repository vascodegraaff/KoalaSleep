import { existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { seedCompetitorInputs } from "./competitor-seeds";

const DB_VERSION = 1;
const SEEDED_KEY = "competitors_seeded_v1";

export function getCompetitorDbPath() {
  return process.env.KOALA_SQLITE_PATH || path.join(process.cwd(), "data", "koala-growth.sqlite");
}

export function listCompetitors() {
  const db = getDatabase();
  seedCompetitorsIfNeeded(db);
  return db
    .prepare("SELECT data_json FROM competitors ORDER BY sort_order ASC, name ASC")
    .all()
    .map(row => parseCompetitor(row.data_json))
    .filter(Boolean);
}

export function replaceCompetitors(competitors) {
  if (!Array.isArray(competitors)) {
    throw new Error("competitors must be an array");
  }

  const db = getDatabase();
  const now = new Date().toISOString();
  const normalized = competitors.map((competitor, index) => sanitizeCompetitorRecord(competitor, index, now));
  const ids = normalized.map(competitor => competitor.id).filter(Boolean);

  db.exec("BEGIN IMMEDIATE");
  try {
    if (ids.length) {
      const placeholders = ids.map(() => "?").join(",");
      db.prepare(`DELETE FROM competitors WHERE id NOT IN (${placeholders})`).run(...ids);
    } else {
      db.prepare("DELETE FROM competitors").run();
    }

    const upsert = db.prepare(`
      INSERT INTO competitors (
        id, app_id, name, country, sort_order, data_json, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        app_id = excluded.app_id,
        name = excluded.name,
        country = excluded.country,
        sort_order = excluded.sort_order,
        data_json = excluded.data_json,
        updated_at = excluded.updated_at
    `);

    for (const competitor of normalized) {
      upsert.run(
        competitor.id,
        competitor.appId || null,
        competitor.name || "Untitled competitor",
        competitor.country || "US",
        Number.isFinite(competitor.order) ? competitor.order : 0,
        JSON.stringify(competitor),
        competitor.createdAt || now,
        competitor.updatedAt || now
      );
    }

    setSetting(db, SEEDED_KEY, now);
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }

  return listCompetitors();
}

function getDatabase() {
  if (globalThis.__koalaCompetitorDb) return globalThis.__koalaCompetitorDb;

  const dbPath = getCompetitorDbPath();
  const directory = path.dirname(dbPath);
  if (!existsSync(directory)) mkdirSync(directory, { recursive: true });

  const db = new DatabaseSync(dbPath);
  db.exec("PRAGMA journal_mode = WAL");
  db.exec("PRAGMA foreign_keys = ON");
  db.exec(`
    CREATE TABLE IF NOT EXISTS settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS competitors (
      id TEXT PRIMARY KEY,
      app_id TEXT,
      name TEXT NOT NULL,
      country TEXT NOT NULL DEFAULT 'US',
      sort_order INTEGER NOT NULL DEFAULT 0,
      data_json TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE UNIQUE INDEX IF NOT EXISTS idx_competitors_app_id
      ON competitors(app_id)
      WHERE app_id IS NOT NULL AND app_id != '';

    CREATE INDEX IF NOT EXISTS idx_competitors_country
      ON competitors(country);
  `);
  setSetting(db, "schema_version", String(DB_VERSION));

  globalThis.__koalaCompetitorDb = db;
  return db;
}

function seedCompetitorsIfNeeded(db) {
  const count = db.prepare("SELECT COUNT(*) AS count FROM competitors").get().count;
  const seededAt = getSetting(db, SEEDED_KEY);
  if (count > 0 || seededAt) return;

  const now = new Date().toISOString();
  const insert = db.prepare(`
    INSERT INTO competitors (
      id, app_id, name, country, sort_order, data_json, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `);

  db.exec("BEGIN IMMEDIATE");
  try {
    seedCompetitorInputs.forEach((competitor, index) => {
      const record = sanitizeCompetitorRecord(competitor, index, now);
      insert.run(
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
    setSetting(db, SEEDED_KEY, now);
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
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

function getSetting(db, key) {
  return db.prepare("SELECT value FROM settings WHERE key = ?").get(key)?.value || "";
}

function setSetting(db, key, value) {
  db.prepare(`
    INSERT INTO settings (key, value)
    VALUES (?, ?)
    ON CONFLICT(key) DO UPDATE SET value = excluded.value
  `).run(key, value);
}
