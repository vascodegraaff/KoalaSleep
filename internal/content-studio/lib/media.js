// Cloudflare R2 media store for generated assets and uploads.

import path from "node:path";
import { cloudflareMedia } from "./cloudflare";

export const MEDIA_BUCKETS = ["personas", "frames", "audio", "clips", "renders", "source-ads", "broll", "library", "blitz", "app-flows"];

export function publicMediaUrl(bucket, fileName) {
  assertBucket(bucket);
  return `/api/media/${bucket}/${encodeURIComponent(fileName)}`;
}

export function mediaKey(bucket, fileName) {
  assertBucket(bucket);
  return `${bucket}/${safeFileName(fileName)}`;
}

export function safeFileName(name, fallback = "file") {
  const cleaned = String(name || "")
    .trim()
    .replace(/[^a-zA-Z0-9._-]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 120);
  return cleaned || fallback;
}

export async function putMedia(bucket, fileName, value, contentType, bindings) {
  const key = mediaKey(bucket, fileName);
  await cloudflareMedia(bindings).put(key, value, { httpMetadata: contentType ? { contentType } : undefined });
  return { key, fileName: key.slice(key.indexOf("/") + 1), url: publicMediaUrl(bucket, fileName) };
}

export async function getMedia(bucket, fileName, bindings, options = {}) {
  return cloudflareMedia(bindings).get(mediaKey(bucket, fileName), options);
}

export async function downloadToBucket(url, bucket, baseName, bindings) {
  const response = await fetch(url, { cache: "no-store" });
  if (!response.ok || !response.body) throw new Error(`Download failed (${response.status}) for ${String(url).slice(0, 120)}`);
  const contentType = String(response.headers.get("content-type") || "").split(";")[0].trim();
  const extension = extensionFor(url, contentType);
  const fileName = `${safeFileName(baseName)}-${Date.now().toString(36)}${extension}`;
  return putMedia(bucket, fileName, response.body, contentType, bindings);
}

export async function listBucket(bucket, bindings) {
  assertBucket(bucket);
  const prefix = `${bucket}/`;
  const objects = [];
  let cursor;
  do {
    const page = await cloudflareMedia(bindings).list({ prefix, cursor, limit: 1000 });
    objects.push(...page.objects);
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  return objects
    .map(object => ({
      fileName: object.key.slice(prefix.length),
      url: publicMediaUrl(bucket, object.key.slice(prefix.length)),
      bytes: object.size,
      modifiedAt: object.uploaded.toISOString()
    }))
    .sort((a, b) => b.modifiedAt.localeCompare(a.modifiedAt));
}

const CONTENT_TYPE_EXTENSIONS = {
  "video/mp4": ".mp4", "video/quicktime": ".mov", "video/webm": ".webm",
  "audio/mpeg": ".mp3", "audio/wav": ".wav", "audio/x-wav": ".wav", "audio/mp4": ".m4a", "audio/aac": ".aac",
  "image/png": ".png", "image/jpeg": ".jpg", "image/webp": ".webp",
  "text/html; charset=utf-8": ".html", "application/json; charset=utf-8": ".json"
};

export const MEDIA_CONTENT_TYPES = Object.fromEntries(Object.entries(CONTENT_TYPE_EXTENSIONS).map(([type, ext]) => [ext, type]));

export async function toDataUri(bucket, fileName, bindings) {
  const object = await getMedia(bucket, fileName, bindings);
  if (!object) throw new Error(`Media not found: ${bucket}/${fileName}`);
  const type = object.httpMetadata?.contentType || MEDIA_CONTENT_TYPES[path.extname(fileName).toLowerCase()] || "application/octet-stream";
  const buffer = await object.arrayBuffer();
  return `data:${type};base64,${Buffer.from(buffer).toString("base64")}`;
}

function extensionFor(url, contentType) {
  if (CONTENT_TYPE_EXTENSIONS[contentType]) return CONTENT_TYPE_EXTENSIONS[contentType];
  try {
    const extension = path.extname(new URL(url).pathname);
    if (/^\.[a-z0-9]{2,5}$/i.test(extension)) return extension.toLowerCase();
  } catch {}
  return ".bin";
}

function assertBucket(bucket) {
  if (!MEDIA_BUCKETS.includes(bucket)) throw new Error(`Unknown media bucket: ${bucket}`);
}
