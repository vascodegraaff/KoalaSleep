// Blitz data layer: deals LLM-generated remix cards from high-signal
// competitor creatives (long-running Meta ads, high-view organic posts),
// grounded in the full brand context (identity, angles, tone rules,
// segments) plus proven hooks from the content bank. Dealt cards persist in
// blitz_cards; swipes persist in blitz_decisions; FAL covers persist in
// blitz_generations.

import { createHash, randomUUID } from "node:crypto";
import { cloudflareDb } from "./cloudflare.js";
import { createIdea } from "./ideas-db.js";
import { listBrandContext } from "./brand-db.js";
import { listDiscoveredContent } from "./media-library.js";
import { falKey, runModel } from "./fal.js";

const DECISION_VERDICTS = new Set(["accepted", "rejected", "edited"]);
const OPENAI_ORIGIN = "https://api.openai.com";
const BLITZ_MODEL = process.env.BLITZ_MODEL || process.env.AD_STUDIO_ANALYZE_MODEL || "gpt-5";
const FAL_LLM_MODEL = process.env.BLITZ_FAL_LLM_MODEL || "google/gemini-2.5-flash";

const FORMAT_LABELS = {
  single_image: "Single image",
  slideshow: "Slideshow",
  video: "Video"
};

const PRODUCT_TRUTH = [
  "Koala Sleep is a free, privacy-first iOS sleep app with a koala mascot, made for Gen-Z women and young professionals.",
  "Real product moments you may reference: gentle sleep score dashboard, one-tap sleep tracking, bedtime wind-down routine built around one tiny goal, sleep sounds library, smart alarm wake window, gentle morning review, streaks and achievements.",
  "Privacy truth: Koala uses local sound features; raw bedroom audio is never saved.",
  "Never invent features, user counts, studies, awards, or medical outcomes."
];

export async function listBlitzCards({ limit = 24, includeDecided = false, library = "" } = {}, bindings) {
  const db = cloudflareDb(bindings);
  const brand = await listBrandContext(bindings);
  const decided = includeDecided ? new Map() : await decisionMap(db);
  const { results: rows = [] } = await db.prepare("SELECT * FROM blitz_cards ORDER BY created_at DESC, id ASC LIMIT 400").all();
  const max = clampInteger(limit, 24, 1, 80);
  const cards = [];

  for (const row of rows) {
    if (!includeDecided && decided.has(row.id)) continue;
    const card = parseCardJson(row.card_json);
    if (!card?.id) continue;
    if (!matchesLibrary(card, library)) continue;
    card.generatedMedia = await getBlitzGeneration(card.id, "cover", bindings);
    cards.push(card);
    if (cards.length >= max) break;
  }

  return {
    ok: true,
    cards,
    stats: {
      sourceItems: (await listDiscoveredContent({ limit: 1 }, bindings)).total,
      generated: rows.length,
      shown: cards.length,
      decisions: await decisionStats(db)
    },
    brand: {
      profile: brand.profile,
      angles: brand.angles,
      segments: brand.segments
    }
  };
}

// Generates a fresh "deal" of cards: picks unused high-signal sources,
// rotates brand angles across the deal, and asks OpenAI (strict JSON schema)
// for one remix per source.
export async function dealBlitzCards({ count = 3, library = "" } = {}, bindings) {
  if (!process.env.OPENAI_API_KEY && !falKey()) {
    throw userError("Set OPENAI_API_KEY or FAL_KEY in internal/content-studio/.env.local to deal Blitz cards.");
  }

  const db = cloudflareDb(bindings);
  const brand = await listBrandContext(bindings);
  const dealSize = clampInteger(count, 3, 1, 8);
  const sources = await selectHighSignalSources({ db, library, count: dealSize, bindings });
  if (!sources.length) {
    throw userError("No unused high-signal sources left. Sync more competitor media or switch the source filter.");
  }

  const angles = (brand.angles || []).filter(Boolean);
  const angleOffset = Number((await db.prepare("SELECT COUNT(*) AS count FROM blitz_cards").first())?.count || 0);
  const assignments = sources.map((item, index) => ({
    item,
    angle: angles.length ? angles[(angleOffset + index) % angles.length] : null
  }));

  const provenHooks = readProvenHooks(brand);
  const prompt = buildDealPrompt({ brand, assignments, provenHooks });
  const { entries, model } = await requestCardCopy({ prompt, schema: dealSchema(assignments, brand) });

  const now = new Date().toISOString();
  const seenSources = new Set();
  const cards = [];

  for (const entry of entries) {
    if (seenSources.has(entry.sourceContentId)) continue;
    seenSources.add(entry.sourceContentId);
    const card = assembleCard(entry, assignments, brand, now);
    if (!card) continue;
    await db.prepare(`INSERT INTO blitz_cards (id, source_content_id, card_json, model, created_at)
      VALUES (?, ?, ?, ?, ?)`).bind(card.id, card.sourceContentId, JSON.stringify(card), model, now).run();
    cards.push(card);
  }

  if (!cards.length) {
    throw new Error("Blitz generation returned no usable cards.");
  }

  return {
    ok: true,
    dealt: cards.length,
    model,
    cards,
    stats: { decisions: await decisionStats(db) }
  };
}

export async function decideBlitzCard({ card, verdict, editedCard = null } = {}, bindings) {
  const cleanVerdict = normalizeVerdict(verdict);
  const sourceCard = card && typeof card === "object" ? card : null;
  if (!sourceCard?.id) {
    throw userError("card is required.");
  }

  const finalCard = editedCard && typeof editedCard === "object"
    ? mergeEditedCard(sourceCard, editedCard)
    : sourceCard;
  const db = cloudflareDb(bindings);
  const now = new Date().toISOString();
  let idea = null;
  let existing = false;

  if (cleanVerdict === "accepted" || cleanVerdict === "edited") {
    const result = await createIdea(ideaFieldsFromCard(finalCard), bindings);
    idea = result.idea;
    existing = Boolean(result.existing);
  }

  await db.prepare(`
    INSERT INTO blitz_decisions (
      id, card_id, source_content_id, verdict, idea_id, card_json, edit_json, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).bind(
    randomUUID(),
    finalCard.id,
    finalCard.source?.id || "",
    cleanVerdict,
    idea?.id || "",
    JSON.stringify(finalCard),
    editedCard ? JSON.stringify(editedCard) : "{}",
    now
  ).run();

  return {
    ok: true,
    verdict: cleanVerdict,
    idea,
    existing,
    stats: {
      decisions: await decisionStats(db)
    }
  };
}

export async function getBlitzGeneration(cardId, slot = "cover", bindings) {
  const row = await cloudflareDb(bindings)
    .prepare("SELECT * FROM blitz_generations WHERE card_id = ? AND slot = ? LIMIT 1")
    .bind(String(cardId || ""), String(slot || "cover")).first();
  return row ? rowToGeneration(row) : null;
}

export async function saveBlitzGeneration({ cardId, slot = "cover", url, remoteUrl = "", prompt = "", model = "", format = "", metadata = {} }, bindings) {
  const now = new Date().toISOString();
  await cloudflareDb(bindings)
    .prepare(`
      INSERT INTO blitz_generations (
        card_id, slot, url, remote_url, prompt, model, format, metadata_json, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(card_id, slot) DO UPDATE SET
        url = excluded.url,
        remote_url = excluded.remote_url,
        prompt = excluded.prompt,
        model = excluded.model,
        format = excluded.format,
        metadata_json = excluded.metadata_json,
        updated_at = excluded.updated_at
    `)
    .bind(
      String(cardId || ""),
      String(slot || "cover"),
      String(url || ""),
      String(remoteUrl || ""),
      String(prompt || ""),
      String(model || ""),
      String(format || ""),
      JSON.stringify(metadata && typeof metadata === "object" ? metadata : {}),
      now,
      now
    ).run();
  return getBlitzGeneration(cardId, slot, bindings);
}

export async function listBlitzDecisions({ limit = 30 } = {}, bindings) {
  const { results = [] } = await cloudflareDb(bindings).prepare(`
      SELECT *
      FROM blitz_decisions
      ORDER BY created_at DESC
      LIMIT ?
    `).bind(clampInteger(limit, 30, 1, 200)).all();
  return results.map(rowToDecision);
}

// ---------------------------------------------------------------------------
// Source selection

// High-signal only: Meta ads by longest run first, organic by views first,
// interleaved, skipping sources already claimed by a pending or accepted card.
async function selectHighSignalSources({ db, library, count, bindings }) {
  const used = await usedSourceIds(db);
  const usable = items =>
    (items || []).filter(item => item?.id && !used.has(item.id) && firstText(item.hook, item.caption, item.extra?.title));

  const meta = library === "social"
    ? []
    : usable((await listDiscoveredContent({ library: "meta", sort: "running", limit: 80 }, bindings)).items);
  const organic = library === "meta"
    ? []
    : usable((await listDiscoveredContent({ library: "social", sort: "views", limit: 80 }, bindings)).items);

  const selected = [];
  let metaIndex = 0;
  let organicIndex = 0;
  while (selected.length < count && (metaIndex < meta.length || organicIndex < organic.length)) {
    if (metaIndex < meta.length) selected.push(meta[metaIndex++]);
    if (selected.length < count && organicIndex < organic.length) selected.push(organic[organicIndex++]);
  }
  return selected;
}

// A source is "used" while a dealt card for it is still pending, or once a
// card built from it was accepted/edited. Rejected sources may be re-dealt
// with a different angle.
async function usedSourceIds(db) {
  const ids = new Set();
  const accepted = (await db.prepare(`
    SELECT DISTINCT source_content_id AS id
    FROM blitz_decisions
    WHERE verdict IN ('accepted', 'edited') AND source_content_id != ''
  `).all()).results || [];
  const pending = (await db.prepare(`
    SELECT DISTINCT c.source_content_id AS id
    FROM blitz_cards c
    LEFT JOIN blitz_decisions d ON d.card_id = c.id
    WHERE d.card_id IS NULL AND c.source_content_id != ''
  `).all()).results || [];
  for (const row of [...accepted, ...pending]) ids.add(row.id);
  return ids;
}

// ---------------------------------------------------------------------------
// Prompt construction

function buildDealPrompt({ brand, assignments, provenHooks }) {
  const profile = brand.profile || {};
  const lines = [];

  lines.push(
    "You are the short-form growth writer for Koala Sleep. For each source creative below, produce one ready-to-post 9:16 remix concept.",
    "The goal is to steal what made the source perform — the MECHANISM — and rebuild it around Koala Sleep's actual product and voice.",
    ""
  );

  lines.push("== BRAND IDENTITY ==");
  lines.push(`Name: ${profile.name || "Koala Sleep"}`);
  if (profile.tagline) lines.push(`Tagline: ${profile.tagline}`);
  if (profile.positioning) lines.push(`Positioning: ${profile.positioning}`);
  if (profile.promise) lines.push(`Owned space / promise: ${profile.promise}`);
  if (profile.primaryCta) lines.push(`Primary CTA: ${profile.primaryCta}`);
  if (profile.values?.length) lines.push(`Values: ${profile.values.join("; ")}`);
  if (profile.proofPoints?.length) lines.push(`Proof points: ${profile.proofPoints.join(" | ")}`);
  if (profile.guardrails?.length) lines.push(`Hard guardrails: ${profile.guardrails.join(" | ")}`);
  lines.push("");

  lines.push("== PRODUCT TRUTH (only claim what is listed here) ==");
  lines.push(...PRODUCT_TRUTH.map(item => `- ${item}`));
  lines.push("");

  lines.push("== CONTENT ANGLES ==");
  for (const angle of brand.angles || []) {
    lines.push(`- [${angle.id}] ${angle.title}${angle.pillar && angle.pillar !== angle.title ? ` (pillar: ${angle.pillar})` : ""} — ${angle.description || "no description"}`);
    if (angle.examples?.length) lines.push(`  Scenario examples: ${angle.examples.join("; ")}`);
    if (angle.hookExamples?.length) lines.push(`  Hook examples: ${angle.hookExamples.map(hook => `"${hook}"`).join(" / ")}`);
    if (angle.cta) lines.push(`  Angle CTA: ${angle.cta}`);
  }
  lines.push("");

  lines.push("== TONE RULES ==");
  for (const rule of brand.toneRules || []) {
    lines.push(`- ${rule.type === "avoid" ? "AVOID" : "DO"}: ${rule.rule}${rule.examples?.length ? ` (e.g. ${rule.examples.join(" / ")})` : ""}`);
  }
  lines.push("");

  lines.push("== NAMED SEGMENTS (weight 1 = highest priority) ==");
  (brand.segments || []).forEach((segment, index) => {
    lines.push(`- ${segment.name} (weight ${index + 1})`);
    if (segment.painPoints?.length) lines.push(`  Pains: ${segment.painPoints.join(" | ")}`);
    if (segment.koalaAngles?.length) lines.push(`  Koala angle: ${segment.koalaAngles.join(" | ")}`);
    if (segment.contentNotes) lines.push(`  Content notes: ${segment.contentNotes}`);
  });
  lines.push("");

  if (provenHooks.length) {
    lines.push("== PROVEN KOALA HOOKS (style reference — match this energy, do not copy verbatim) ==");
    lines.push(...provenHooks.map(hook => `- "${hook}"`));
    lines.push("");
  }

  lines.push("== SOURCE CREATIVES TO REMIX (one card per source) ==");
  assignments.forEach(({ item, angle }, index) => {
    lines.push(`CARD ${index + 1} — sourceContentId: ${item.id}`);
    lines.push(`Assigned angle (use this one, echo its id in angleId): ${angle ? `${angle.title} [${angle.id}]` : "best-fit angle"}`);
    lines.push(`Channel: ${platformLabel(item.channel)} | Competitor: ${item.competitorName || "unknown"} | Source format: ${item.format || "post"}`);
    const hook = firstText(item.hook);
    if (hook) lines.push(`Source hook: ${truncate(hook, 300)}`);
    const caption = firstText(item.caption, item.extra?.description, item.extra?.title);
    if (caption && caption !== hook) lines.push(`Source caption (full): """${truncate(caption, 1500)}"""`);
    lines.push(`Performance signal: ${sourceMetricLine(item)}`);
    const hashtags = Array.isArray(item.extra?.hashtags) ? item.extra.hashtags : [];
    if (hashtags.length) lines.push(`Source hashtags: ${hashtags.slice(0, 15).join(", ")}`);
    lines.push("");
  });

  lines.push(
    "== REMIX RULES ==",
    "1. Steal the MECHANISM, never the topic: identify the source's hook pattern, structure, and pacing device (ranking, POV, confession, before/after, open loop, listicle...) and describe it in `mechanism`. Rebuild it around Koala's sleep reality even if the source sells something unrelated.",
    "2. Stay true to PRODUCT TRUTH. No invented features, stats, or medical claims. Respect every guardrail.",
    "3. Write for exactly ONE named segment per card (pick the best fit for the assigned angle and mechanism) and let its pains shape the copy.",
    "4. Native short-form voice: first person, specific, conversational, like a creator talking to a friend. No ad-speak — words like 'unlock', 'game-changer', 'revolutionize', 'say goodbye to' are banned.",
    "5. `slides`: exactly 4 short on-screen beats — beat 1 is the hook, beat 4 lands the CTA. Keep each under 12 words.",
    "6. `whyThisContent` MUST cite all three: the angle title, the target segment name, and the source's concrete performance metric (e.g. \"142k views\" or \"ran 56 days\").",
    "7. Pick `format`: video for talking-head/confession mechanisms, slideshow for list/ranking mechanisms, single_image for one-line problem/solution posts.",
    "8. `caption` is the post caption: 1-3 short paragraphs, ends near the CTA, no hashtag wall (hashtags go in `hashtags`, without the # symbol)."
  );

  return lines.join("\n");
}

function sourceMetricLine(item) {
  const parts = [];
  if (item.daysActive) parts.push(`ad ran ${item.daysActive} days${item.provenWinner ? " (proven winner: 90+ days of spend)" : ""}`);
  if (item.views) parts.push(`${compactNumber(item.views)} views`);
  if (item.likes) parts.push(`${compactNumber(item.likes)} likes`);
  if (item.comments) parts.push(`${compactNumber(item.comments)} comments`);
  if (item.shares) parts.push(`${compactNumber(item.shares)} shares`);
  if (item.engagement) parts.push(`engagement ${item.engagement}`);
  return parts.join(", ") || "saved competitor reference (no metrics)";
}

// Proven hooks come from the growth wiki's Hook Bank; fall back to the hook
// examples stored on brand angles if the wiki file is unavailable.
function readProvenHooks(brand) {
  return (brand.angles || [])
    .flatMap(angle => angle.hookExamples || [])
    .filter(Boolean)
    .slice(0, 8);
}

function hookBankBullets(markdown) {
  const lines = String(markdown || "").split(/\r?\n/);
  const start = lines.findIndex(line => line.trim() === "## Hook Bank");
  if (start < 0) return [];
  const hooks = [];
  for (let index = start + 1; index < lines.length; index += 1) {
    if (/^##\s+/.test(lines[index])) break;
    const bullet = lines[index].trim().match(/^[-*]\s+(.+)$/);
    if (bullet) hooks.push(bullet[1].replace(/^"+|"+$/g, ""));
  }
  return hooks;
}

// ---------------------------------------------------------------------------
// OpenAI call (strict JSON schema, one defensive retry)

function dealSchema(assignments, brand) {
  const sourceIds = assignments.map(assignment => assignment.item.id);
  const angleIds = Array.from(new Set(assignments.map(assignment => assignment.angle?.id).filter(Boolean)));
  const segmentNames = (brand.segments || []).map(segment => segment.name).filter(Boolean);

  const cardSchema = {
    type: "object",
    additionalProperties: false,
    properties: {
      sourceContentId: { type: "string", enum: sourceIds },
      format: { type: "string", enum: ["single_image", "slideshow", "video"] },
      formatName: { type: "string", description: "Short name of the borrowed mechanism, e.g. Ranking List, POV Scenario, Confession UGC" },
      mechanism: { type: "string", description: "One sentence: the hook pattern / structure / pacing device stolen from the source" },
      title: { type: "string", description: "Internal card title, under 90 characters" },
      hook: { type: "string", description: "First-frame text or opening spoken line" },
      headline: { type: "string", description: "On-image headline for the cover visual" },
      overlay: { type: "string", description: "Small secondary overlay text" },
      angleId: angleIds.length ? { type: "string", enum: angleIds } : { type: "string" },
      segment: segmentNames.length ? { type: "string", enum: segmentNames } : { type: "string" },
      cta: { type: "string" },
      caption: { type: "string" },
      hashtags: { type: "array", items: { type: "string" } },
      slides: { type: "array", items: { type: "string" }, description: "Exactly 4 on-screen beats: hook first, CTA last" },
      durationSeconds: { type: "number" },
      whyThisContent: { type: "string", description: "Rationale citing the angle title, the segment name, and the source's concrete metric" }
    },
    required: [
      "sourceContentId", "format", "formatName", "mechanism", "title", "hook",
      "headline", "overlay", "angleId", "segment", "cta", "caption",
      "hashtags", "slides", "durationSeconds", "whyThisContent"
    ]
  };

  return {
    type: "object",
    additionalProperties: false,
    properties: {
      cards: { type: "array", items: cardSchema }
    },
    required: ["cards"]
  };
}

// Provider chain: OpenAI with a strict JSON schema when the key works, else
// fal.ai any-llm with defensive parsing. Each provider gets one retry.
async function requestCardCopy({ prompt, schema }) {
  const failures = [];

  if (process.env.OPENAI_API_KEY) {
    try {
      return {
        entries: await withOneRetry(() => requestViaOpenAi({ prompt, schema })),
        model: BLITZ_MODEL
      };
    } catch (error) {
      failures.push(`OpenAI (${BLITZ_MODEL}): ${error.message}`);
    }
  }

  if (falKey()) {
    try {
      return {
        entries: await withOneRetry(() => requestViaFal({ prompt, schema })),
        model: `fal:${FAL_LLM_MODEL}`
      };
    } catch (error) {
      failures.push(`fal (${FAL_LLM_MODEL}): ${error.message}`);
    }
  }

  throw new Error(failures.join(" | ") || "Blitz generation failed.");
}

async function withOneRetry(request) {
  try {
    return await request();
  } catch {
    return request();
  }
}

async function requestViaOpenAi({ prompt, schema }) {
  const response = await fetch(`${OPENAI_ORIGIN}/v1/chat/completions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${process.env.OPENAI_API_KEY}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      model: BLITZ_MODEL,
      max_completion_tokens: 12000,
      response_format: {
        type: "json_schema",
        json_schema: { name: "blitz_deal", strict: true, schema }
      },
      messages: [{ role: "user", content: prompt }]
    }),
    cache: "no-store"
  });
  const data = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error(`OpenAI ${response.status}: ${data?.error?.message || "Blitz generation request failed"}`);
  }
  const message = data?.choices?.[0]?.message;
  if (message?.refusal) {
    throw new Error(`OpenAI refused: ${message.refusal}`);
  }
  return parseCardEntries(message?.content);
}

async function requestViaFal({ prompt, schema }) {
  const fullPrompt = [
    prompt,
    "",
    "== OUTPUT FORMAT ==",
    "Respond with ONLY a raw JSON object — no markdown fences, no commentary.",
    "Inside string values never use the ASCII double-quote character; use typographic quotes (‘ ’ “ ”) instead so the JSON stays valid.",
    "It must match this JSON schema exactly (every property required):",
    JSON.stringify(schema)
  ].join("\n");

  const { result } = await runModel("fal-ai/any-llm", {
    model: FAL_LLM_MODEL,
    prompt: fullPrompt
  }, { timeoutMs: 4 * 60 * 1000, pollMs: 1500 });

  if (result?.error) {
    throw new Error(`fal any-llm error: ${JSON.stringify(result.error).slice(0, 300)}`);
  }
  return parseCardEntries(result?.output);
}

function parseCardEntries(content) {
  const raw = extractJson(content);
  let parsed;
  try {
    parsed = JSON.parse(raw);
  } catch {
    // Common LLM slip: trailing commas before } or ].
    parsed = JSON.parse(raw.replace(/,\s*([}\]])/g, "$1"));
  }
  const cards = Array.isArray(parsed?.cards)
    ? parsed.cards.filter(entry => entry && typeof entry === "object")
    : [];
  if (!cards.length) {
    throw new Error("Model returned no cards.");
  }
  return cards;
}

function extractJson(text) {
  const trimmed = String(text || "").trim();
  if (trimmed.startsWith("{")) return trimmed;
  const start = trimmed.indexOf("{");
  const end = trimmed.lastIndexOf("}");
  if (start >= 0 && end > start) return trimmed.slice(start, end + 1);
  return trimmed || "{}";
}

// ---------------------------------------------------------------------------
// Card assembly

function assembleCard(entry, assignments, brand, now) {
  const assignment = assignments.find(candidate => candidate.item.id === entry.sourceContentId);
  if (!assignment) return null;
  const item = assignment.item;
  const angle = (brand.angles || []).find(candidate => candidate.id === entry.angleId) || assignment.angle || {};
  const segment = (brand.segments || []).find(candidate => candidate.name === entry.segment) || null;
  const profile = brand.profile || {};

  const format = FORMAT_LABELS[entry.format] ? entry.format : "slideshow";
  const formatLabel = FORMAT_LABELS[format];
  const hook = firstText(entry.hook, entry.headline, entry.title);
  const cta = firstText(entry.cta, angle.cta, profile.primaryCta, "Try Koala Sleep tonight.");
  const slides = normalizeSlides(entry.slides, hook, cta);
  const sourceSignal = signalForItem(item);
  const rationale = firstText(entry.whyThisContent);
  const durationSeconds = clampInteger(entry.durationSeconds, defaultDuration(format), 6, 60);
  const id = `blitz:${hash([item.id, entry.angleId, now, randomUUID()].join("|"))}`;

  return {
    id,
    sourceContentId: item.id,
    format,
    formatLabel,
    formatType: formatLabel.toLowerCase(),
    title: truncate(firstText(entry.title, hook), 88),
    hook,
    koalaAngle: firstText(angle.title, entry.angleId, "Koala sleep reset"),
    segment: firstText(entry.segment, segment?.name, "Sleep-curious iPhone users"),
    cta,
    caption: firstText(entry.caption, `${hook}\n\n${cta}`),
    hashtags: normalizeHashtags(entry.hashtags, item),
    mechanism: firstText(entry.mechanism),
    rationale,
    sourceSignal,
    popularFormat: {
      name: firstText(entry.formatName, formatLabel),
      badge: "Remixed mechanism",
      originalTemplate: truncate(firstText(item.hook, firstSentence(item.caption), item.competitorName, "Competitor creative"), 140),
      remixHook: hook,
      why: rationale || "Blitz keeps the proven structure and swaps in Koala's sleep angle.",
      generatedExample: {
        headline: firstText(entry.headline, hook),
        overlay: firstText(entry.overlay, angle.title),
        slides
      }
    },
    generatedMedia: null,
    notes: [
      `Remixed from ${item.competitorName || "competitor content"} (${platformLabel(item.channel)}).`,
      `Source signal: ${sourceSignal}`,
      entry.mechanism ? `Mechanism borrowed: ${entry.mechanism}` : "",
      angle.description ? `Brand angle: ${angle.title} — ${angle.description}` : "",
      segment?.contentNotes ? `Segment note: ${segment.contentNotes}` : "",
      rationale ? `Why this content: ${rationale}` : ""
    ].filter(Boolean).join("\n"),
    receipt: [
      { label: "Source", value: item.competitorName || platformLabel(item.channel) },
      { label: "Signal", value: sourceSignal },
      { label: "Angle", value: firstText(angle.title, entry.angleId, "Koala sleep reset") },
      { label: "Segment", value: firstText(entry.segment, "Target segment") }
    ],
    frames: slides,
    vertical: {
      aspectRatio: "9:16",
      platforms: platformsForChannel(item.channel),
      durationSeconds,
      format: formatLabel,
      hookOverlay: hook,
      captionStyle: format === "video" ? "creator-callout" : "large-subtitle",
      pacing: [
        "0-2s: thumb-stopping hook",
        `2-${Math.max(6, durationSeconds - 8)}s: show the sleep pain and Koala contrast`,
        `${Math.max(7, durationSeconds - 7)}-${durationSeconds}s: clear CTA`
      ],
      scenes: slides.map((text, index) => ({
        label: `Scene ${index + 1}`,
        text,
        shot: index === 0
          ? "vertical hook frame"
          : index === slides.length - 1
            ? "app demo plus CTA"
            : "captioned Koala proof point"
      })),
      editNotes: [
        entry.mechanism ? `Keep the borrowed mechanism intact: ${entry.mechanism}` : "",
        `Target: ${firstText(entry.segment, "sleep-curious users")}.`,
        angle.description || "",
        cta
      ].filter(Boolean)
    },
    source: sourceForCard(item),
    createdAt: now
  };
}

function normalizeSlides(slides, hook, cta) {
  const clean = (Array.isArray(slides) ? slides : [])
    .map(slide => firstText(slide))
    .filter(Boolean)
    .slice(0, 4);
  if (!clean.length && hook) clean.push(hook);
  while (clean.length < 4) {
    clean.push(clean.length === 3 ? cta : hook || cta);
  }
  return clean;
}

function normalizeHashtags(hashtags, item) {
  const sourceTags = Array.isArray(item.extra?.hashtags) ? item.extra.hashtags : [];
  const generated = (Array.isArray(hashtags) ? hashtags : [])
    .map(tag => firstText(tag).replace(/^#+/, "").toLowerCase().replace(/\s+/g, ""))
    .filter(Boolean);
  return Array.from(new Set([...generated, ...sourceTags.map(tag => String(tag).toLowerCase())])).slice(0, 10);
}

function platformsForChannel(channel) {
  const platforms = channel === "meta-ad"
    ? ["Instagram Reels", "TikTok", "YouTube Shorts"]
    : [platformLabel(channel), "Instagram Reels", "YouTube Shorts"];
  return Array.from(new Set(platforms));
}

function defaultDuration(format) {
  return format === "single_image" ? 8 : format === "slideshow" ? 16 : 22;
}

function matchesLibrary(card, library) {
  const channel = card?.source?.channel || "";
  if (library === "meta") return channel === "meta-ad";
  if (library === "social") return channel === "instagram" || channel === "tiktok";
  return true;
}

function parseCardJson(text) {
  try {
    const parsed = JSON.parse(text || "{}");
    return parsed && typeof parsed === "object" ? parsed : null;
  } catch {
    return null;
  }
}

function sourceForCard(item) {
  return {
    id: item.id,
    channel: item.channel,
    externalId: item.externalId,
    competitorId: item.competitorId,
    competitorName: item.competitorName,
    hook: item.hook,
    caption: item.caption,
    format: item.format,
    url: item.url,
    thumbnailUrl: item.thumbnailUrl,
    videoUrl: item.videoUrl,
    thumbFile: item.thumbFile,
    postedAt: item.postedAt,
    startAt: item.startAt,
    stopAt: item.stopAt,
    daysActive: item.daysActive,
    provenWinner: item.provenWinner,
    views: item.views,
    likes: item.likes,
    comments: item.comments,
    shares: item.shares,
    engagement: item.engagement,
    extra: item.extra || {}
  };
}

function ideaFieldsFromCard(card) {
  return {
    title: card.title,
    sourceUrl: card.source?.url || "",
    platform: platformLabel(card.source?.channel),
    status: "Inbox",
    format: card.formatLabel || card.format,
    creator: card.source?.competitorName || "",
    hook: card.hook,
    angle: card.koalaAngle,
    cta: card.cta,
    description: card.caption,
    notes: [
      card.notes,
      "",
      "Vertical content:",
      `Format: ${card.vertical?.format || card.formatLabel || card.format}`,
      `Duration: ${card.vertical?.durationSeconds || 18}s`,
      `Platforms: ${(card.vertical?.platforms || ["TikTok", "Reels", "Shorts"]).join(", ")}`,
      `Popular format: ${card.popularFormat?.name || card.formatLabel || card.format}`,
      "",
      "Blitz frames:",
      ...(card.frames || []).map((frame, index) => `${index + 1}. ${frame}`)
    ].join("\n"),
    hashtags: card.hashtags || [],
    thumbnailUrl: card.source?.thumbnailUrl || "",
    metadataSource: "blitz",
    sourceContentId: card.id,
    sourceChannel: card.source?.channel || "",
    sourceExternalId: card.source?.externalId || "",
    sourceCompetitorId: card.source?.competitorId || "",
    sourceCompetitorName: card.source?.competitorName || "",
    sourceMetadata: {
      blitzCardId: card.id,
      rationale: card.rationale || "",
      mechanism: card.mechanism || "",
      vertical: card.vertical || {},
      popularFormat: card.popularFormat || {},
      receipt: card.receipt || [],
      source: card.source || {}
    }
  };
}

function mergeEditedCard(card, edited) {
  return {
    ...card,
    ...edited,
    source: card.source,
    receipt: Array.isArray(edited.receipt) ? edited.receipt : card.receipt,
    frames: Array.isArray(edited.frames) ? edited.frames : card.frames,
    hashtags: Array.isArray(edited.hashtags) ? edited.hashtags : card.hashtags
  };
}

function rowToGeneration(row) {
  let metadata = {};
  try {
    metadata = JSON.parse(row.metadata_json || "{}");
  } catch {
    metadata = {};
  }
  return {
    cardId: row.card_id,
    slot: row.slot,
    url: row.url,
    remoteUrl: row.remote_url,
    prompt: row.prompt,
    model: row.model,
    format: row.format,
    metadata,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

async function decisionMap(db) {
  const { results: rows = [] } = await db.prepare("SELECT card_id, verdict FROM blitz_decisions").all();
  return new Map(rows.map(row => [row.card_id, row.verdict]));
}

async function decisionStats(db) {
  const { results: rows = [] } = await db.prepare("SELECT verdict, COUNT(*) AS count FROM blitz_decisions GROUP BY verdict").all();
  const stats = { accepted: 0, rejected: 0, edited: 0, total: 0 };
  for (const row of rows) {
    stats[row.verdict] = row.count;
    stats.total += row.count;
  }
  return stats;
}

function rowToDecision(row) {
  let card = {};
  let edit = {};
  try {
    card = JSON.parse(row.card_json || "{}");
  } catch {
    card = {};
  }
  try {
    edit = JSON.parse(row.edit_json || "{}");
  } catch {
    edit = {};
  }
  return {
    id: row.id,
    cardId: row.card_id,
    sourceContentId: row.source_content_id,
    verdict: row.verdict,
    ideaId: row.idea_id,
    card,
    edit,
    createdAt: row.created_at
  };
}

function signalForItem(item) {
  if (item.provenWinner) return `Proven winner: active ${item.daysActive} days`;
  if (item.daysActive) return `Active ${item.daysActive} days`;
  if (item.views) return `${compactNumber(item.views)} views`;
  if (item.likes) return `${compactNumber(item.likes)} likes`;
  return "Saved competitor reference";
}

function platformLabel(channel) {
  if (channel === "meta-ad") return "Meta Ad";
  if (channel === "instagram") return "Instagram";
  if (channel === "tiktok") return "TikTok";
  return "Media";
}

function firstText(...values) {
  for (const value of values) {
    const text = String(value || "").trim();
    if (text) return text;
  }
  return "";
}

function firstSentence(value) {
  const text = String(value || "").replace(/\s+/g, " ").trim();
  if (!text) return "";
  const match = text.match(/^.{1,180}?(?:[.!?](?=\s|$)|$)/);
  return (match?.[0] || text).trim();
}

function truncate(value, maxLength) {
  const text = String(value || "").trim();
  return text.length > maxLength ? `${text.slice(0, maxLength - 3).trim()}...` : text;
}

function compactNumber(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) return "";
  if (number >= 1_000_000) return `${(number / 1_000_000).toFixed(number >= 10_000_000 ? 0 : 1)}m`;
  if (number >= 1_000) return `${(number / 1_000).toFixed(number >= 10_000 ? 0 : 1)}k`;
  return String(number);
}

function hash(value) {
  return createHash("md5").update(String(value || "")).digest("hex");
}

function normalizeVerdict(value) {
  const verdict = String(value || "").trim().toLowerCase();
  if (DECISION_VERDICTS.has(verdict)) return verdict;
  throw userError("verdict must be accepted, rejected, or edited.");
}

function userError(message) {
  const error = new Error(message);
  error.statusCode = 400;
  return error;
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}
