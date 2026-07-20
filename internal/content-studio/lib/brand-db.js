import { cloudflareDb } from "./cloudflare";

const BRAND_ID = "koala-sleep";
const SEEDED_KEY = "brand_seeded_v1";

export async function listBrandContext(bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);

  return {
    ok: true,
    storage: {
      type: "d1",
      path: "koala-growth-studio"
    },
    profile: await getBrandProfile(db),
    angles: await listContentAngles(db),
    toneRules: await listToneRules(db),
    segments: await listCustomerSegments(db)
  };
}

export async function updateBrandProfile(inputProfile, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);

  const previous = await getBrandProfile(db) || {};
  const now = new Date().toISOString();
  const profile = normalizeProfile({ ...previous, ...(plainObject(inputProfile) ? inputProfile : {}) }, now, previous);

  await db.prepare(`
    INSERT INTO brand_profile (
      id, name, tagline, positioning, promise, primary_cta,
      values_json, guardrails_json, proof_points_json, notes, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      name = excluded.name,
      tagline = excluded.tagline,
      positioning = excluded.positioning,
      promise = excluded.promise,
      primary_cta = excluded.primary_cta,
      values_json = excluded.values_json,
      guardrails_json = excluded.guardrails_json,
      proof_points_json = excluded.proof_points_json,
      notes = excluded.notes,
      updated_at = excluded.updated_at
  `).bind(
    profile.id,
    profile.name,
    profile.tagline,
    profile.positioning,
    profile.promise,
    profile.primaryCta,
    JSON.stringify(profile.values),
    JSON.stringify(profile.guardrails),
    JSON.stringify(profile.proofPoints),
    profile.notes,
    profile.createdAt,
    profile.updatedAt
  ).run();

  return profile;
}

export async function upsertContentAngle(inputAngle, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);

  const incoming = plainObject(inputAngle) ? inputAngle : {};
  const existing = await getContentAngle(db, incoming.id);
  const now = new Date().toISOString();
  const fallbackOrder = Number((await db.prepare("SELECT COUNT(*) AS count FROM content_angles").first())?.count || 0);
  const angle = normalizeContentAngle({ ...existing, ...incoming }, now, existing, fallbackOrder);

  await db.prepare(`
    INSERT INTO content_angles (
      id, title, pillar, description, examples_json, hook_examples_json,
      cta, sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      title = excluded.title,
      pillar = excluded.pillar,
      description = excluded.description,
      examples_json = excluded.examples_json,
      hook_examples_json = excluded.hook_examples_json,
      cta = excluded.cta,
      sort_order = excluded.sort_order,
      updated_at = excluded.updated_at
  `).bind(
    angle.id,
    angle.title,
    angle.pillar,
    angle.description,
    JSON.stringify(angle.examples),
    JSON.stringify(angle.hookExamples),
    angle.cta,
    angle.sortOrder,
    angle.createdAt,
    angle.updatedAt
  ).run();

  return angle;
}

export async function deleteContentAngle(id, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);
  const result = await db.prepare("DELETE FROM content_angles WHERE id = ?1").bind(toText(id)).run();
  return Number(result.meta?.changes || 0) > 0;
}

export async function upsertToneRule(inputRule, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);

  const incoming = plainObject(inputRule) ? inputRule : {};
  const existing = await getToneRule(db, incoming.id);
  const now = new Date().toISOString();
  const fallbackOrder = Number((await db.prepare("SELECT COUNT(*) AS count FROM tone_rules").first())?.count || 0);
  const rule = normalizeToneRule({ ...existing, ...incoming }, now, existing, fallbackOrder);

  await db.prepare(`
    INSERT INTO tone_rules (
      id, name, type, rule, examples_json, sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      name = excluded.name,
      type = excluded.type,
      rule = excluded.rule,
      examples_json = excluded.examples_json,
      sort_order = excluded.sort_order,
      updated_at = excluded.updated_at
  `).bind(
    rule.id,
    rule.name,
    rule.type,
    rule.rule,
    JSON.stringify(rule.examples),
    rule.sortOrder,
    rule.createdAt,
    rule.updatedAt
  ).run();

  return rule;
}

export async function deleteToneRule(id, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);
  const result = await db.prepare("DELETE FROM tone_rules WHERE id = ?1").bind(toText(id)).run();
  return Number(result.meta?.changes || 0) > 0;
}

export async function upsertCustomerSegment(inputSegment, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);

  const incoming = plainObject(inputSegment) ? inputSegment : {};
  const existing = await getCustomerSegment(db, incoming.id);
  const now = new Date().toISOString();
  const fallbackOrder = Number((await db.prepare("SELECT COUNT(*) AS count FROM customer_segments").first())?.count || 0);
  const segment = normalizeCustomerSegment({ ...existing, ...incoming }, now, existing, fallbackOrder);

  await db.prepare(`
    INSERT INTO customer_segments (
      id, name, pain_points_json, koala_angles_json, content_notes,
      sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      name = excluded.name,
      pain_points_json = excluded.pain_points_json,
      koala_angles_json = excluded.koala_angles_json,
      content_notes = excluded.content_notes,
      sort_order = excluded.sort_order,
      updated_at = excluded.updated_at
  `).bind(
    segment.id,
    segment.name,
    JSON.stringify(segment.painPoints),
    JSON.stringify(segment.koalaAngles),
    segment.contentNotes,
    segment.sortOrder,
    segment.createdAt,
    segment.updatedAt
  ).run();

  return segment;
}

export async function deleteCustomerSegment(id, bindings) {
  const db = cloudflareDb(bindings);
  await seedBrandIfNeeded(db);
  const result = await db.prepare("DELETE FROM customer_segments WHERE id = ?1").bind(toText(id)).run();
  return Number(result.meta?.changes || 0) > 0;
}

export async function applyBrandAction(body, bindings) {
  const action = toText(body?.action).trim();
  if (!action) {
    badRequest("Expected an action: update_profile, upsert_angle, delete_angle, upsert_tone_rule, delete_tone_rule, upsert_segment, or delete_segment.");
  }

  let changed;
  if (action === "update_profile") {
    changed = { profile: await updateBrandProfile(body.profile, bindings) };
  } else if (action === "upsert_angle") {
    changed = { angle: await upsertContentAngle(body.angle, bindings) };
  } else if (action === "delete_angle") {
    changed = { deleted: await deleteContentAngle(body.id || body.angleId, bindings), id: toText(body.id || body.angleId) };
  } else if (action === "upsert_tone_rule") {
    changed = { toneRule: await upsertToneRule(body.toneRule || body.rule, bindings) };
  } else if (action === "delete_tone_rule") {
    changed = { deleted: await deleteToneRule(body.id || body.toneRuleId || body.ruleId, bindings), id: toText(body.id || body.toneRuleId || body.ruleId) };
  } else if (action === "upsert_segment") {
    changed = { segment: await upsertCustomerSegment(body.segment, bindings) };
  } else if (action === "delete_segment") {
    changed = { deleted: await deleteCustomerSegment(body.id || body.segmentId, bindings), id: toText(body.id || body.segmentId) };
  } else {
    badRequest(`Unsupported brand action "${action}".`);
  }

  return {
    ...await listBrandContext(bindings),
    changed
  };
}

export function brandErrorStatus(error) {
  return Number.isInteger(error?.statusCode) ? error.statusCode : 500;
}

async function seedBrandIfNeeded(db) {
  const seededAt = await getSetting(db, SEEDED_KEY);
  const counts = await db.batch([
    db.prepare("SELECT COUNT(*) AS count FROM brand_profile"),
    db.prepare("SELECT COUNT(*) AS count FROM content_angles"),
    db.prepare("SELECT COUNT(*) AS count FROM tone_rules"),
    db.prepare("SELECT COUNT(*) AS count FROM customer_segments")
  ]);
  if (seededAt || counts.reduce((total, result) => total + Number(result.results?.[0]?.count || 0), 0) > 0) return;

  const now = new Date().toISOString();
  const seed = buildSeedData(now);
  const profile = seed.profile;
  const statements = [
    db.prepare(`INSERT INTO brand_profile (
      id, name, tagline, positioning, promise, primary_cta,
      values_json, guardrails_json, proof_points_json, notes, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(
      profile.id, profile.name, profile.tagline, profile.positioning, profile.promise,
      profile.primaryCta, JSON.stringify(profile.values), JSON.stringify(profile.guardrails),
      JSON.stringify(profile.proofPoints), profile.notes, profile.createdAt, profile.updatedAt
    ),
    ...seed.angles.map(angle => db.prepare(`INSERT INTO content_angles (
      id, title, pillar, description, examples_json, hook_examples_json,
      cta, sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(
      angle.id, angle.title, angle.pillar, angle.description, JSON.stringify(angle.examples),
      JSON.stringify(angle.hookExamples), angle.cta, angle.sortOrder, angle.createdAt, angle.updatedAt
    )),
    ...seed.toneRules.map(rule => db.prepare(`INSERT INTO tone_rules (
      id, name, type, rule, examples_json, sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`).bind(
      rule.id, rule.name, rule.type, rule.rule, JSON.stringify(rule.examples),
      rule.sortOrder, rule.createdAt, rule.updatedAt
    )),
    ...seed.segments.map(segment => db.prepare(`INSERT INTO customer_segments (
      id, name, pain_points_json, koala_angles_json, content_notes,
      sort_order, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`).bind(
      segment.id, segment.name, JSON.stringify(segment.painPoints), JSON.stringify(segment.koalaAngles),
      segment.contentNotes, segment.sortOrder, segment.createdAt, segment.updatedAt
    )),
    db.prepare(`INSERT INTO settings (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value`).bind(SEEDED_KEY, now)
  ];
  await db.batch(statements);
}

async function getBrandProfile(db) {
  const row = await db.prepare("SELECT * FROM brand_profile WHERE id = ?").bind(BRAND_ID).first();
  return row ? rowToProfile(row) : null;
}

async function listContentAngles(db) {
  const { results = [] } = await db.prepare("SELECT * FROM content_angles ORDER BY sort_order ASC, title ASC").all();
  return results.map(rowToContentAngle);
}

async function getContentAngle(db, id) {
  if (!id) return null;
  const row = await db.prepare("SELECT * FROM content_angles WHERE id = ?").bind(toText(id)).first();
  return row ? rowToContentAngle(row) : null;
}

async function listToneRules(db) {
  const { results = [] } = await db.prepare("SELECT * FROM tone_rules ORDER BY sort_order ASC, name ASC").all();
  return results.map(rowToToneRule);
}

async function getToneRule(db, id) {
  if (!id) return null;
  const row = await db.prepare("SELECT * FROM tone_rules WHERE id = ?").bind(toText(id)).first();
  return row ? rowToToneRule(row) : null;
}

async function listCustomerSegments(db) {
  const { results = [] } = await db.prepare("SELECT * FROM customer_segments ORDER BY sort_order ASC, name ASC").all();
  return results.map(rowToCustomerSegment);
}

async function getCustomerSegment(db, id) {
  if (!id) return null;
  const row = await db.prepare("SELECT * FROM customer_segments WHERE id = ?").bind(toText(id)).first();
  return row ? rowToCustomerSegment(row) : null;
}

function rowToProfile(row) {
  return {
    id: row.id,
    name: row.name,
    tagline: row.tagline,
    positioning: row.positioning,
    promise: row.promise,
    primaryCta: row.primary_cta,
    values: parseJsonArray(row.values_json),
    guardrails: parseJsonArray(row.guardrails_json),
    proofPoints: parseJsonArray(row.proof_points_json),
    notes: row.notes,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

function rowToContentAngle(row) {
  return {
    id: row.id,
    title: row.title,
    pillar: row.pillar,
    description: row.description,
    examples: parseJsonArray(row.examples_json),
    hookExamples: parseJsonArray(row.hook_examples_json),
    cta: row.cta,
    sortOrder: row.sort_order,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

function rowToToneRule(row) {
  return {
    id: row.id,
    name: row.name,
    type: row.type,
    rule: row.rule,
    examples: parseJsonArray(row.examples_json),
    sortOrder: row.sort_order,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

function rowToCustomerSegment(row) {
  return {
    id: row.id,
    name: row.name,
    painPoints: parseJsonArray(row.pain_points_json),
    koalaAngles: parseJsonArray(row.koala_angles_json),
    contentNotes: row.content_notes,
    sortOrder: row.sort_order,
    createdAt: row.created_at,
    updatedAt: row.updated_at
  };
}

function buildSeedData(now) {
  const profile = normalizeProfile(defaultProfile(""), now, {});
  const segments = defaultSegments().map((segment, index) =>
    normalizeCustomerSegment(segment, now, {}, index)
  );
  const angles = defaultAngles().map((angle, index) =>
    normalizeContentAngle(
      angle,
      now,
      {},
      index
    )
  );
  const toneRules = defaultToneRules().map((rule, index) => normalizeToneRule(rule, now, {}, index));

  return { profile, angles, toneRules, segments };
}

function defaultProfile(contentBankPath) {
  return {
    id: BRAND_ID,
    name: "Koala Sleep",
    tagline: "A gentler sleep app for chaotic bedtimes.",
    positioning: "Koala Sleep helps people build tiny bedtime habits and understand their nights without shame.",
    promise: "One small, doable sleep improvement tonight.",
    primaryCta: "Try Koala Sleep for one tiny bedtime goal tonight.",
    values: [
      "Anti-shame sleep tracking",
      "Tiny routine wins",
      "Gentle accountability",
      "Privacy-first audio handling"
    ],
    guardrails: [
      "Do not make medical claims.",
      "Do not imply raw bedroom audio is stored.",
      "Do not shame users for short, irregular, or interrupted sleep.",
      "Do not position Koala as a productivity optimization tool."
    ],
    proofPoints: [
      "Koala focuses on encouragement instead of harsh sleep grades.",
      "The app is built around one small bedtime goal at a time.",
      "Sleep sound features and local sound signals should be explained plainly and calmly."
    ],
    notes: contentBankPath ? `Seeded from ${contentBankPath}` : "Seeded from Koala Sleep default brand context."
  };
}

function defaultAngles() {
  return [
    {
      id: "angle-relatable-bedtime-failure",
      title: "Relatable Bedtime Failure",
      pillar: "Relatable Bedtime Failure",
      description: "Make the viewer feel seen when bedtime turns into scrolling, procrastination, or morning regret.",
      examples: ["Staying up after saying one more video.", "Checking the time and realizing it is 2 AM.", "Morning regret."],
      hookExamples: ["If you doomscroll at night, this is for you.", "For anyone whose bedtime routine is just TikTok and regret."],
      cta: "Search Koala Sleep if your bedtime is chaos."
    },
    {
      id: "angle-anti-shame-sleep-tracking",
      title: "Anti-Shame Sleep Tracking",
      pillar: "Anti-Shame Sleep Tracking",
      description: "Differentiate Koala from sleep apps that make people feel worse after a rough night.",
      examples: ["Bad sleep score reaction.", "Gentle morning review.", "One supportive next action."],
      hookExamples: ["Your sleep score should not bully you.", "Most sleep apps judge you. Mine tries to help."],
      cta: "Koala is built for encouragement, not shame."
    },
    {
      id: "angle-tiny-routine-wins",
      title: "Tiny Routine Wins",
      pillar: "Tiny Routine Wins",
      description: "Show that better sleep can start with one small, achievable nightly action.",
      examples: ["Put phone away.", "Start sleep sound.", "One line brain dump."],
      hookExamples: ["You do not need a perfect night. You need one better habit.", "A tiny bedtime reset for tonight."],
      cta: "Try Koala Sleep for one bedtime goal tonight."
    }
  ];
}

function defaultSegments() {
  return [
    {
      id: "segment-the-doomscroller",
      name: "The Doomscroller",
      painPoints: ["Says they will sleep early, then loses 90 minutes to their phone.", "Feels guilty in the morning."],
      koalaAngles: ["One tiny bedtime goal tonight.", "A gentle app that helps you stop turning bedtime into screen time."],
      contentNotes: "Lead with recognition, late-night clock reveals, and low-pressure phone boundary ideas."
    },
    {
      id: "segment-the-sleep-score-avoider",
      name: "The Sleep-Score Avoider",
      painPoints: ["Uses trackers but hates waking up to a bad grade.", "Wants insight without shame."],
      koalaAngles: ["Your sleep app should not make you feel worse.", "A sleep score that encourages instead of scolding."],
      contentNotes: "Contrast harsh scores with supportive, specific next steps."
    },
    {
      id: "segment-the-cozy-routine-builder",
      name: "The Cozy Routine Builder",
      painPoints: ["Likes routines, aesthetics, and reset content.", "Wants a small nightly ritual that feels calm."],
      koalaAngles: ["Turn bedtime into a tiny calming ritual.", "Meet your koala bedtime coach."],
      contentNotes: "Use cozy ritual visuals, sounds, and small checklist wins."
    }
  ];
}

function defaultToneRules() {
  return [
    {
      id: "tone-rule-gentle-specific",
      name: "Gentle and Specific",
      type: "do",
      rule: "Use supportive, concrete language that points to one doable next action.",
      examples: ["Try one tiny bedtime goal tonight.", "Pick one thing that makes bedtime less chaotic."]
    },
    {
      id: "tone-rule-anti-shame",
      name: "No Sleep Shame",
      type: "do",
      rule: "Frame rough nights as normal and recoverable, not as personal failure.",
      examples: ["Your sleep app should not make you feel worse.", "Built for encouragement, not shame."]
    },
    {
      id: "tone-rule-privacy-plainspoken",
      name: "Plainspoken Privacy",
      type: "do",
      rule: "Explain microphone and sleep data behavior plainly; avoid vague reassurance.",
      examples: ["Koala uses local sound features, not saved raw recordings."]
    },
    {
      id: "tone-rule-no-medical-claims",
      name: "No Medical Claims",
      type: "avoid",
      rule: "Do not diagnose, treat, or promise clinical sleep outcomes.",
      examples: ["Avoid cure language.", "Keep Koala positioned as wellness support."]
    },
    {
      id: "tone-rule-no-optimization-pressure",
      name: "No Optimization Pressure",
      type: "avoid",
      rule: "Do not make sleep feel like another productivity score to perfect.",
      examples: ["Avoid biohacker framing.", "Avoid implying perfect routines are required."]
    }
  ];
}

function parsePrimaryIcps(markdown) {
  return parseSubsections(sectionText(markdown, "Primary ICPs"))
    .map((section, index) => {
      const name = section.title.replace(/^\d+\.\s*/, "").trim();
      return {
        id: `segment-${slugify(name) || index + 1}`,
        name,
        painPoints: bulletsAfter(section.body, "Pain:"),
        koalaAngles: bulletsAfter(section.body, "Koala angle:"),
        contentNotes: `Build content around ${name.toLowerCase()} pain points and Koala's gentler bedtime framing.`
      };
    })
    .filter(segment => segment.name);
}

function parseContentPillars(markdown) {
  return parseSubsections(sectionText(markdown, "Content Pillars"))
    .map((section, index) => {
      const purpose = section.body.split(/\r?\n/).find(line => line.trim().startsWith("Purpose:")) || "";
      const description = purpose.replace(/^Purpose:\s*/i, "").trim();
      return {
        id: `angle-${slugify(section.title) || index + 1}`,
        title: section.title,
        pillar: section.title,
        description,
        examples: bulletsAfter(section.body, "Examples:"),
        hookExamples: [],
        cta: defaultCtaForPillar(section.title)
      };
    })
    .filter(angle => angle.title);
}

function parseHookBank(markdown) {
  return allBullets(sectionText(markdown, "Hook Bank"));
}

function sectionText(markdown, heading) {
  const lines = String(markdown || "").split(/\r?\n/);
  const start = lines.findIndex(line => line.trim() === `## ${heading}`);
  if (start < 0) return "";

  const section = [];
  for (let index = start + 1; index < lines.length; index += 1) {
    if (/^##\s+/.test(lines[index])) break;
    section.push(lines[index]);
  }
  return section.join("\n");
}

function parseSubsections(text) {
  const sections = [];
  let current = null;

  for (const line of String(text || "").split(/\r?\n/)) {
    const heading = line.match(/^###\s+(.+?)\s*$/);
    if (heading) {
      if (current) sections.push(current);
      current = { title: heading[1].trim(), lines: [] };
      continue;
    }
    if (current) current.lines.push(line);
  }

  if (current) sections.push(current);
  return sections.map(section => ({ title: section.title, body: section.lines.join("\n") }));
}

function bulletsAfter(text, label) {
  const bullets = [];
  let collecting = false;

  for (const line of String(text || "").split(/\r?\n/)) {
    const trimmed = line.trim();
    if (trimmed.toLowerCase() === label.toLowerCase()) {
      collecting = true;
      continue;
    }
    if (!collecting) continue;
    if (/^[A-Za-z][A-Za-z /-]*:\s*$/.test(trimmed)) break;

    const bullet = trimmed.match(/^[-*]\s+(.+)$/);
    if (bullet) bullets.push(cleanQuotedText(bullet[1]));
  }

  return bullets;
}

function allBullets(text) {
  return String(text || "")
    .split(/\r?\n/)
    .map(line => line.trim().match(/^[-*]\s+(.+)$/)?.[1] || "")
    .map(cleanQuotedText)
    .filter(Boolean);
}

function normalizeProfile(input, now, previous) {
  const source = plainObject(input) ? input : {};
  const fallback = plainObject(previous) ? previous : {};

  return {
    id: BRAND_ID,
    name: toText(source.name) || fallback.name || "Koala Sleep",
    tagline: toText(source.tagline) || fallback.tagline || "",
    positioning: toText(source.positioning) || fallback.positioning || "",
    promise: toText(source.promise) || fallback.promise || "",
    primaryCta: toText(firstDefined(source, ["primaryCta", "primary_cta"])) || fallback.primaryCta || "",
    values: stringArray(firstDefined(source, ["values", "values_json"]) ?? fallback.values),
    guardrails: stringArray(firstDefined(source, ["guardrails", "guardrails_json"]) ?? fallback.guardrails),
    proofPoints: stringArray(firstDefined(source, ["proofPoints", "proof_points", "proof_points_json"]) ?? fallback.proofPoints),
    notes: toText(source.notes) || fallback.notes || "",
    createdAt: toText(firstDefined(source, ["createdAt", "created_at"])) || fallback.createdAt || now,
    updatedAt: now
  };
}

function normalizeContentAngle(input, now, previous, fallbackOrder) {
  const source = plainObject(input) ? input : {};
  const fallback = plainObject(previous) ? previous : {};
  const title = toText(source.title) || fallback.title || "Untitled angle";

  return {
    id: toText(source.id) || fallback.id || `angle-${slugify(title) || crypto.randomUUID().slice(0, 8)}`,
    title,
    pillar: toText(source.pillar) || fallback.pillar || title,
    description: toText(source.description) || fallback.description || "",
    examples: stringArray(firstDefined(source, ["examples", "examples_json"]) ?? fallback.examples),
    hookExamples: stringArray(firstDefined(source, ["hookExamples", "hook_examples", "hook_examples_json"]) ?? fallback.hookExamples),
    cta: toText(source.cta) || fallback.cta || "Try Koala Sleep for one tiny bedtime goal tonight.",
    sortOrder: toInteger(firstDefined(source, ["sortOrder", "sort_order"]), fallback.sortOrder ?? fallbackOrder),
    createdAt: toText(firstDefined(source, ["createdAt", "created_at"])) || fallback.createdAt || now,
    updatedAt: now
  };
}

function normalizeToneRule(input, now, previous, fallbackOrder) {
  const source = plainObject(input) ? input : {};
  const fallback = plainObject(previous) ? previous : {};
  const name = toText(source.name) || fallback.name || "Untitled rule";

  return {
    id: toText(source.id) || fallback.id || `tone-rule-${slugify(name) || crypto.randomUUID().slice(0, 8)}`,
    name,
    type: normalizeRuleType(source.type || fallback.type),
    rule: toText(source.rule) || fallback.rule || name,
    examples: stringArray(firstDefined(source, ["examples", "examples_json"]) ?? fallback.examples),
    sortOrder: toInteger(firstDefined(source, ["sortOrder", "sort_order"]), fallback.sortOrder ?? fallbackOrder),
    createdAt: toText(firstDefined(source, ["createdAt", "created_at"])) || fallback.createdAt || now,
    updatedAt: now
  };
}

function normalizeCustomerSegment(input, now, previous, fallbackOrder) {
  const source = plainObject(input) ? input : {};
  const fallback = plainObject(previous) ? previous : {};
  const name = toText(source.name) || fallback.name || "Untitled segment";

  return {
    id: toText(source.id) || fallback.id || `segment-${slugify(name) || crypto.randomUUID().slice(0, 8)}`,
    name,
    painPoints: stringArray(firstDefined(source, ["painPoints", "pain_points", "pain_points_json"]) ?? fallback.painPoints),
    koalaAngles: stringArray(firstDefined(source, ["koalaAngles", "koala_angles", "koala_angles_json"]) ?? fallback.koalaAngles),
    contentNotes: toText(firstDefined(source, ["contentNotes", "content_notes"])) || fallback.contentNotes || "",
    sortOrder: toInteger(firstDefined(source, ["sortOrder", "sort_order"]), fallback.sortOrder ?? fallbackOrder),
    createdAt: toText(firstDefined(source, ["createdAt", "created_at"])) || fallback.createdAt || now,
    updatedAt: now
  };
}

function defaultCtaForPillar(title) {
  const normalized = slugify(title);
  if (normalized.includes("failure")) return "Search Koala Sleep if your bedtime is chaos.";
  if (normalized.includes("shame")) return "Koala is built for encouragement, not shame.";
  if (normalized.includes("routine")) return "Try Koala Sleep for one bedtime goal tonight.";
  if (normalized.includes("privacy")) return "Koala uses local sound features, not saved recordings.";
  if (normalized.includes("founder")) return "Comment KOALA if you want the beta link.";
  return "Try Koala Sleep for one tiny bedtime goal tonight.";
}

function firstDefined(source, keys) {
  for (const key of keys) {
    if (source[key] !== undefined) return source[key];
  }
  return undefined;
}

function parseJsonArray(value) {
  if (Array.isArray(value)) return value;
  try {
    const parsed = JSON.parse(value || "[]");
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function stringArray(value) {
  const array = Array.isArray(value) ? value : typeof value === "string" && value.trim().startsWith("[") ? parseJsonArray(value) : value ? [value] : [];
  return array.map(item => cleanQuotedText(toText(item))).filter(Boolean);
}

function normalizeRuleType(value) {
  const type = toText(value).toLowerCase();
  return ["do", "avoid", "voice", "proof"].includes(type) ? type : "do";
}

function toInteger(value, fallback = 0) {
  if (value === null || value === undefined || value === "") return fallback;
  const number = Number(value);
  return Number.isFinite(number) ? Math.trunc(number) : fallback;
}

function cleanQuotedText(value) {
  return toText(value).replace(/^"+|"+$/g, "");
}

function slugify(value) {
  return toText(value)
    .toLowerCase()
    .replace(/&/g, " and ")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

function toText(value) {
  return value === null || value === undefined ? "" : String(value).trim();
}

function plainObject(value) {
  return Boolean(value && typeof value === "object" && !Array.isArray(value));
}

async function getSetting(db, key) {
  return (await db.prepare("SELECT value FROM settings WHERE key = ?").bind(key).first())?.value || "";
}

function badRequest(message) {
  const error = new Error(message);
  error.statusCode = 400;
  throw error;
}
