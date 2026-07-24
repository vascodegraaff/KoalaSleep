import path from "node:path";
import { listBucket } from "./media";

const IMAGE_EXTENSIONS = new Set([".png", ".jpg", ".jpeg", ".webp"]);
const VIDEO_EXTENSIONS = new Set([".mp4", ".mov", ".webm", ".m4v"]);

export async function listBrollAssets(bindings) {
  const assets = [];
  for (const entry of await listBucket("broll", bindings)) {
    const extension = path.extname(entry.fileName).toLowerCase();
    if (!IMAGE_EXTENSIONS.has(extension) && !VIDEO_EXTENSIONS.has(extension)) continue;
    assets.push({
      source: entry.url,
      label: entry.fileName,
      kind: IMAGE_EXTENSIONS.has(extension) ? "image" : "video",
      previewUrl: entry.url,
      group: "Uploaded b-roll"
    });
  }
  return assets;
}
