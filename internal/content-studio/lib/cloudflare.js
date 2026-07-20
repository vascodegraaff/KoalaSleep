import { getCloudflareContext } from "@opennextjs/cloudflare";

export function cloudflareEnv(bindings) {
  if (bindings?.DB && bindings?.MEDIA) return bindings;
  return getCloudflareContext().env;
}

export function cloudflareDb(bindings) {
  const db = cloudflareEnv(bindings).DB;
  if (!db) throw new Error("Cloudflare D1 binding DB is unavailable.");
  return db;
}

export function cloudflareMedia(bindings) {
  const media = cloudflareEnv(bindings).MEDIA;
  if (!media) throw new Error("Cloudflare R2 binding MEDIA is unavailable.");
  return media;
}
