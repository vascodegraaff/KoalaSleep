#!/usr/bin/env node

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { dirname, extname, join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const studioDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = resolve(studioDir, "../..");
const designDir = join(repoRoot, "design");
const wrangler = join(studioDir, "node_modules/.bin/wrangler");
const bucket = process.env.KOALA_FLOW_BUCKET || "koala-growth-media";
const catalogOnly = process.argv.includes("--catalog-only");
const remote = process.argv.includes("--remote");

if (!existsSync(designDir)) throw new Error(`Design directory not found: ${designDir}`);
if (!catalogOnly && !existsSync(wrangler)) {
  throw new Error("Wrangler is not installed. Run npm install in internal/content-studio.");
}

const boardFiles = walk(designDir).filter(file => file.endsWith(`${sep}flow.html`)).sort();
const flows = boardFiles.map(inspectBoard);
const catalog = {
  version: 1,
  generatedAt: new Date().toISOString(),
  sourceRoot: "design",
  flows
};
const catalogPath = join(studioDir, ".app-flow-catalog.json");
writeFileSync(catalogPath, `${JSON.stringify(catalog, null, 2)}\n`);

console.log(`Cataloged ${flows.length} app-flow boards (${flows.reduce((sum, flow) => sum + flow.screenCount, 0)} labeled screens).`);
for (const flow of flows) {
  console.log(`  ${flow.slug}: ${flow.screenCount || "?"} screens · ${formatBytes(flow.boardBytes)} · ${flow.sourcePath}`);
}

if (catalogOnly) {
  console.log(`Catalog preview: ${relative(repoRoot, catalogPath)}`);
  process.exit(0);
}

if (!remote) throw new Error("Pass --remote to upload the catalog and boards to production R2.");

let uploaded = 0;
for (const flow of flows) {
  const boardPath = resolve(repoRoot, flow.sourcePath);
  const baseDir = dirname(boardPath);
  const prefix = `app-flows/${flow.slug}`;

  putObject(`${prefix}/flow.html`, boardPath, "text/html; charset=utf-8");
  uploaded += 1;

  const manifestPath = findManifest(baseDir);
  if (manifestPath) {
    putObject(`${prefix}/manifest.json`, manifestPath, "application/json; charset=utf-8");
  } else {
    const generatedManifest = join(studioDir, `.app-flow-${flow.slug}-manifest.json`);
    writeFileSync(generatedManifest, `${JSON.stringify({
      app: flow.title,
      screenCount: flow.screenCount,
      groups: flow.groupTitles,
      source: flow.sourcePath
    }, null, 2)}\n`);
    putObject(`${prefix}/manifest.json`, generatedManifest, "application/json; charset=utf-8");
  }
  uploaded += 1;

  if (flow.previewSource) {
    putObject(`${prefix}/preview.png`, resolve(repoRoot, flow.previewSource), "image/png");
    uploaded += 1;
  }

  for (const assetPath of findRelativeAssets(boardPath)) {
    const assetRelative = relative(baseDir, assetPath).split(sep).join("/");
    putObject(`${prefix}/${assetRelative}`, assetPath, contentType(assetPath));
    uploaded += 1;
  }
}

putObject("app-flows/index.json", catalogPath, "application/json; charset=utf-8");
console.log(`Uploaded ${uploaded + 1} objects to R2 bucket ${bucket}.`);

function inspectBoard(boardPath) {
  const baseDir = dirname(boardPath);
  const sourcePath = relative(repoRoot, boardPath).split(sep).join("/");
  const manifestPath = findManifest(baseDir);
  const manifest = readJson(manifestPath);
  const html = readFileSync(boardPath, "utf8");
  const sourceSlug = relative(designDir, baseDir)
    .split(sep)
    .filter((part, index) => !(index === 0 && part === "app-flow"))
    .join("-");
  const slug = slugify(sourceSlug);
  const title =
    manifest?.app ||
    manifest?.title ||
    decodeHtml((html.match(/<title[^>]*>([\s\S]*?)<\/title>/i)?.[1] || sourceSlug).replace(/\s+/g, " ").trim());
  const groupTitles = extractGroupTitles(manifest);
  const screenCount = extractScreenCount(manifest, html);
  const previewPath = ["flow_preview.png", "contact_sheet.png"]
    .map(name => join(baseDir, name))
    .find(existsSync);
  const stats = statSync(boardPath);

  return {
    slug,
    title,
    sourcePath,
    screenCount,
    groupCount: groupTitles.length,
    groupTitles,
    boardBytes: stats.size,
    updatedAt: stats.mtime.toISOString(),
    hasPreview: Boolean(previewPath),
    previewSource: previewPath ? relative(repoRoot, previewPath).split(sep).join("/") : "",
    fingerprint: createHash("sha256").update(`${stats.size}:${stats.mtimeMs}`).digest("hex").slice(0, 16)
  };
}

function findManifest(baseDir) {
  const local = join(baseDir, "flow-manifest.json");
  if (existsSync(local)) return local;
  if (relative(designDir, baseDir).split(sep).join("/") === "figma-export") {
    const figmaManifest = join(repoRoot, ".claude/skills/figma-app-flow/flow-manifest.json");
    if (existsSync(figmaManifest)) return figmaManifest;
  }
  return "";
}

function extractScreenCount(manifest, html) {
  if (Number.isFinite(Number(manifest?.screenCount))) return Number(manifest.screenCount);
  if (manifest?.nodes && typeof manifest.nodes === "object") return Object.keys(manifest.nodes).length;
  if (Array.isArray(manifest?.groups)) {
    const total = manifest.groups.reduce((sum, group) => sum + (Array.isArray(group.screens) ? group.screens.length : 0), 0);
    if (total) return total;
  }
  const dataKeyFrames = html.match(/class=["'][^"']*\bframe\b[^"']*["'][^>]*data-key=/gi)?.length || 0;
  if (dataKeyFrames) return dataKeyFrames;
  const relativeImages = new Set(
    [...html.matchAll(/<img\b[^>]*\bsrc=["']((?!data:|https?:|\/)[^"']+)["']/gi)]
      .map(match => match[1].split("#")[0].split("?")[0])
  );
  if (relativeImages.size) return relativeImages.size;
  return html.match(/<img\b/gi)?.length || 0;
}

function extractGroupTitles(manifest) {
  if (!Array.isArray(manifest?.groups)) return [];
  return manifest.groups
    .map(group => typeof group === "string" ? group : group?.title || group?.name || group?.id)
    .filter(Boolean);
}

function findRelativeAssets(boardPath) {
  const baseDir = dirname(boardPath);
  const html = readFileSync(boardPath, "utf8");
  const matches = html.matchAll(/\b(?:src|href)=["']([^"']+)["']/gi);
  const assets = new Set();
  for (const match of matches) {
    const value = match[1].split("#")[0].split("?")[0];
    if (!value || /^(?:data:|https?:|javascript:|mailto:|#|\/)/i.test(value)) continue;
    const assetPath = resolve(baseDir, decodeURIComponent(value));
    if (!assetPath.startsWith(`${baseDir}${sep}`) || !existsSync(assetPath) || !statSync(assetPath).isFile()) continue;
    assets.add(assetPath);
  }
  return [...assets].sort();
}

function putObject(key, filePath, mime) {
  console.log(`Uploading ${key} (${formatBytes(statSync(filePath).size)})`);
  execFileSync(
    wrangler,
    [
      "r2", "object", "put", `${bucket}/${key}`,
      "--file", filePath,
      "--content-type", mime,
      "--cache-control", "private, max-age=3600",
      "--remote",
      "--force"
    ],
    { cwd: studioDir, stdio: "inherit" }
  );
}

function walk(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return walk(path);
    return entry.isFile() ? [path] : [];
  });
}

function readJson(path) {
  if (!path) return null;
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch {
    return null;
  }
}

function slugify(value) {
  return String(value)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 100);
}

function decodeHtml(value) {
  return value
    .replace(/&amp;/g, "&")
    .replace(/&quot;/g, "\"")
    .replace(/&#39;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">");
}

function contentType(path) {
  switch (extname(path).toLowerCase()) {
    case ".png": return "image/png";
    case ".jpg":
    case ".jpeg": return "image/jpeg";
    case ".webp": return "image/webp";
    case ".svg": return "image/svg+xml";
    case ".css": return "text/css; charset=utf-8";
    case ".js": return "text/javascript; charset=utf-8";
    case ".json": return "application/json; charset=utf-8";
    default: return "application/octet-stream";
  }
}

function formatBytes(bytes) {
  if (bytes >= 1024 ** 2) return `${(bytes / 1024 ** 2).toFixed(1)} MB`;
  return `${Math.max(1, Math.round(bytes / 1024))} KB`;
}
