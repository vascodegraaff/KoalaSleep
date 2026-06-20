// figma_build.js — use_figma layout builder for the KoalaSleep app flow.
//
// `scripts/build_figma_code.py` injects flow-manifest.json (narrowed to nodes that
// have a captured PNG) in place of `const M = /*__MANIFEST__*/ null;`, then the result
// is passed as the `code` argument to the Figma `use_figma` tool.
//
// Idempotent: frames are matched by name `<frameNamePrefix><nodeKey>` and reused, so a
// re-run updates positions/labels/arrows in place instead of duplicating. Image fills
// are applied afterwards by `upload_assets` (per-frame, keyed by the returned id map).
//
// Returns: { ids: {nodeKey: frameId}, created, updated, pageId }.

const M = /*__MANIFEST__*/ null;

const L = M.layout;
const PREFIX = M.frameNamePrefix;
const FRAME_W = L.frameWidth;
const FRAME_H = Math.round(FRAME_W * 852 / 393); // iPhone 16 logical-point ratio
const NS = "koala"; // shared-plugin-data namespace

// Work on a dedicated page so the board is easy to find / refresh.
const PAGE_NAME = "App Flow — " + M.app;
let page = figma.root.children.find(p => p.name === PAGE_NAME);
if (!page) { page = figma.createPage(); page.name = PAGE_NAME; }
await figma.setCurrentPageAsync(page);

await figma.loadFontAsync({ family: "Inter", style: "Bold" });
await figma.loadFontAsync({ family: "Inter", style: "Regular" });

const INK = { r: 0.92, g: 0.93, b: 0.97 };
const MUTED = { r: 0.62, g: 0.64, b: 0.72 };
const FRAME_BG = { r: 0.10, g: 0.10, b: 0.16 };
const EDGE_COLOR = {
  tab: { r: 0.45, g: 0.5, b: 0.95 },
  sheet: { r: 0.30, g: 0.70, b: 0.75 },
  cover: { r: 0.55, g: 0.45, b: 0.85 },
  alert: { r: 0.85, g: 0.55, b: 0.35 },
  push: { r: 0.40, g: 0.65, b: 0.55 },
  dismiss: { r: 0.50, g: 0.50, b: 0.58 },
  replace: { r: 0.50, g: 0.50, b: 0.58 },
  state: { r: 0.45, g: 0.45, b: 0.50 },
};

function text(str, x, y, size, color, style) {
  const t = figma.createText();
  t.fontName = { family: "Inter", style: style || "Regular" };
  t.characters = str;
  t.fontSize = size;
  t.fills = [{ type: "SOLID", color: color }];
  t.x = x; t.y = y;
  page.appendChild(t);
  return t;
}

function upsertFrame(name) {
  let f = page.findOne(n => n.type === "FRAME" && n.name === name);
  let created = false;
  if (!f) { f = figma.createFrame(); f.name = name; created = true; }
  f.resize(FRAME_W, FRAME_H);
  f.cornerRadius = 28;
  f.clipsContent = true;
  // New frames get a transparent fill + outline placeholder so that when an IMAGE fill
  // is applied later it is actually visible (an opaque fill would hide it). Existing
  // frames are left untouched so a re-run preserves any image fill already applied.
  if (created) {
    f.fills = [];
    f.strokes = [{ type: "SOLID", color: { r: 0.78, g: 0.79, b: 0.84 } }];
    f.strokeWeight = 1;
    f.dashPattern = [6, 6];
  }
  page.appendChild(f);
  return { f, created };
}

// --- Lay out groups left-to-right, nodes top-down ---
const nodesByGroup = {};
for (const key of Object.keys(M.nodes)) {
  const n = M.nodes[key];
  (nodesByGroup[n.group] = nodesByGroup[n.group] || []).push(key);
}

const box = {};
const ids = {};
let created = 0, updated = 0;
let x = L.leftPad;

for (const g of M.groups) {
  const items = nodesByGroup[g.id] || [];
  if (!items.length) continue;
  text(g.title.toUpperCase(), x, L.topPad - 64, 22, MUTED, "Bold");
  let y = L.topPad;
  for (const key of items) {
    const n = M.nodes[key];
    const r = upsertFrame(PREFIX + key);
    r.f.x = x; r.f.y = y;
    if (r.created) created++; else updated++;
    ids[key] = r.f.id;
    box[key] = { x, y, w: FRAME_W, h: FRAME_H };
    text(n.title, x, y - 30, 16, n.primary ? INK : MUTED, n.primary ? "Bold" : "Regular");
    if (n.note) {
      const note = text(n.note, x, y + FRAME_H + 10, 11, MUTED, "Regular");
      note.textAutoResize = "HEIGHT";
      note.resize(FRAME_W, note.height);
    }
    y += FRAME_H + L.rowGap + (n.note ? 56 : 0);
  }
  x += FRAME_W + L.groupGap;
}

// --- Connector arrows from edges (clear prior run's arrows first) ---
for (const old of page.findAll(n => n.getSharedPluginData(NS, "edge") === "1")) old.remove();

function edgePoints(a, b) {
  const acx = a.x + a.w / 2, acy = a.y + a.h / 2;
  const bcx = b.x + b.w / 2, bcy = b.y + b.h / 2;
  if (b.x > a.x + a.w) return [{ x: a.x + a.w, y: acy }, { x: b.x, y: bcy }];
  if (b.x + b.w < a.x) return [{ x: a.x, y: acy }, { x: b.x + b.w, y: bcy }];
  if (b.y > a.y) return [{ x: acx, y: a.y + a.h }, { x: bcx, y: b.y }];
  return [{ x: acx, y: a.y }, { x: bcx, y: b.y + b.h }];
}

function arrow(p0, p1, color, label) {
  const dx = p1.x - p0.x, dy = p1.y - p0.y;
  const len = Math.max(1, Math.hypot(dx, dy));
  const ang = Math.atan2(dy, dx);
  const line = figma.createLine();
  line.strokes = [{ type: "SOLID", color: color }];
  line.strokeWeight = 2.5;
  line.strokeCap = "ARROW_LINES";
  line.relativeTransform = [[Math.cos(ang), -Math.sin(ang), p0.x], [Math.sin(ang), Math.cos(ang), p0.y]];
  line.resize(len, 0);
  line.setSharedPluginData(NS, "edge", "1");
  page.appendChild(line);
  if (label) {
    const t = text(label, (p0.x + p1.x) / 2 - 6, (p0.y + p1.y) / 2 - 16, 10, color, "Regular");
    t.setSharedPluginData(NS, "edge", "1");
  }
}

let edgeCount = 0;
for (const e of M.edges) {
  if (!box[e.from] || !box[e.to]) continue;
  const [p0, p1] = edgePoints(box[e.from], box[e.to]);
  arrow(p0, p1, EDGE_COLOR[e.type] || EDGE_COLOR.replace, e.label);
  edgeCount++;
}

// Title block.
const titleName = "koala/__title";
let title = page.findOne(n => n.type === "TEXT" && n.name === titleName);
if (!title) { title = figma.createText(); title.name = titleName; page.appendChild(title); }
title.fontName = { family: "Inter", style: "Bold" };
title.characters = M.app + " — App Flow";
title.fontSize = 40;
title.fills = [{ type: "SOLID", color: INK }];
title.x = L.leftPad; title.y = 60;

return { ids, created, updated, edgeCount, pageId: page.id };
