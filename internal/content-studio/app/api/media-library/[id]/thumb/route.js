import { getDiscoveredItem, setThumbFile } from "../../../../../lib/media-library";
import { downloadToBucket, publicMediaUrl } from "../../../../../lib/media";

// Instagram/TikTok CDN URLs expire and block hotlinking, so thumbnails are
// downloaded into the "library" media bucket on first view and served from
// disk afterwards. 404 lets the card fall back to a text tile.
export async function GET(request, { params }) {
  const { id } = await params;
  const item = await getDiscoveredItem(decodeURIComponent(id));
  if (!item) {
    return new Response("Not found", { status: 404 });
  }

  if (item.thumbFile) {
    return redirect(publicMediaUrl("library", item.thumbFile), request);
  }

  const remote =
    item.thumbnailUrl && item.thumbnailUrl !== "tiktok-oembed"
      ? item.thumbnailUrl
      : await fallbackThumbnailUrl(item);
  if (!remote) {
    return new Response("No thumbnail", { status: 404 });
  }

  try {
    const saved = await downloadToBucket(remote, "library", item.id.replace(/[^a-zA-Z0-9]+/g, "-"));
    await setThumbFile(item.id, saved.fileName);
    return redirect(saved.url, request);
  } catch {
    return new Response("Thumbnail unavailable", { status: 404 });
  }
}

function redirect(pathname, request) {
  return new Response(null, {
    status: 302,
    headers: { Location: new URL(pathname, request.url).toString() }
  });
}

async function fallbackThumbnailUrl(item) {
  if (item.channel !== "tiktok" || !item.url) return "";

  try {
    const endpoint = new URL("https://www.tiktok.com/oembed");
    endpoint.searchParams.set("url", item.url);
    const response = await fetch(endpoint, { cache: "no-store" });
    if (!response.ok) return "";
    const data = await response.json();
    return typeof data.thumbnail_url === "string" ? data.thumbnail_url : "";
  } catch {
    return "";
  }
}
