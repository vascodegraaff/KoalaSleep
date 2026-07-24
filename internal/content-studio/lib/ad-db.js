// D1 persistence for personas, briefs, generation jobs, and renders.

import { cloudflareDb } from "./cloudflare";

const TABLES = { persona: "ad_personas", brief: "ad_briefs", job: "ad_jobs", render: "ad_renders" };

async function listRecords(table, bindings) {
  const result = await cloudflareDb(bindings).prepare(`SELECT data_json FROM ${table} ORDER BY updated_at DESC`).all();
  return result.results.map(row => parseRecord(row.data_json)).filter(Boolean);
}

async function getRecord(table, id, bindings) {
  const row = await cloudflareDb(bindings).prepare(`SELECT data_json FROM ${table} WHERE id = ?1`).bind(String(id || "")).first();
  return row ? parseRecord(row.data_json) : null;
}

async function createRecord(table, data, bindings) {
  const now = new Date().toISOString();
  const record = { ...data, id: data.id || crypto.randomUUID(), createdAt: now, updatedAt: now };
  await cloudflareDb(bindings)
    .prepare(`INSERT INTO ${table} (id, data_json, created_at, updated_at) VALUES (?1, ?2, ?3, ?4)`)
    .bind(record.id, JSON.stringify(record), now, now)
    .run();
  return record;
}

async function updateRecord(table, id, patch, bindings) {
  const existing = await getRecord(table, id, bindings);
  if (!existing) return null;
  const record = {
    ...existing,
    ...(typeof patch === "function" ? patch(existing) : patch),
    id: existing.id,
    createdAt: existing.createdAt,
    updatedAt: new Date().toISOString()
  };
  await cloudflareDb(bindings)
    .prepare(`UPDATE ${table} SET data_json = ?1, updated_at = ?2 WHERE id = ?3`)
    .bind(JSON.stringify(record), record.updatedAt, record.id)
    .run();
  return record;
}

async function deleteRecord(table, id, bindings) {
  await cloudflareDb(bindings).prepare(`DELETE FROM ${table} WHERE id = ?1`).bind(String(id || "")).run();
}

function parseRecord(value) {
  try { return JSON.parse(value); } catch { return null; }
}

const store = table => ({
  list: bindings => listRecords(table, bindings),
  get: (id, bindings) => getRecord(table, id, bindings),
  create: (data, bindings) => createRecord(table, data, bindings),
  update: (id, patch, bindings) => updateRecord(table, id, patch, bindings),
  remove: (id, bindings) => deleteRecord(table, id, bindings)
});

export const personaStore = store(TABLES.persona);
export const briefStore = store(TABLES.brief);
export const jobStore = store(TABLES.job);
export const renderStore = store(TABLES.render);

export function newPersona(input = {}) {
  return {
    name: String(input.name || "Untitled persona").trim(),
    description: String(input.description || "").trim(),
    identityPrompt: String(input.identityPrompt || "").trim(),
    voiceProvider: input.voiceProvider === "elevenlabs" ? "elevenlabs" : "minimax",
    voiceId: String(input.voiceId || "").trim(),
    canonicalImage: input.canonicalImage || null,
    referencePack: Array.isArray(input.referencePack) ? input.referencePack : [],
    notes: String(input.notes || "").trim()
  };
}

export function newBrief(input = {}) {
  const segments = Array.isArray(input?.script?.segments) ? input.script.segments : [];
  return {
    title: String(input.title || "Untitled brief").trim(),
    status: input.status || "draft",
    source: {
      type: input?.source?.type || "manual",
      url: String(input?.source?.url || "").trim(),
      file: input?.source?.file || null,
      competitorName: String(input?.source?.competitorName || "").trim(),
      notes: String(input?.source?.notes || "").trim()
    },
    analysis: input.analysis || null,
    script: {
      hook: String(input?.script?.hook || "").trim(),
      scenePrompt: String(input?.script?.scenePrompt || "").trim(),
      segments: segments.map(segment => ({
        id: segment.id || crypto.randomUUID().slice(0, 8),
        text: String(segment.text || "").trim(),
        broll: segment.broll ? { source: String(segment.broll.source || "").trim(), label: String(segment.broll.label || "").trim() } : null
      })),
      cta: String(input?.script?.cta || "").trim()
    },
    caption: String(input.caption || "").trim(),
    defaultPersonaId: String(input.defaultPersonaId || "").trim()
  };
}
