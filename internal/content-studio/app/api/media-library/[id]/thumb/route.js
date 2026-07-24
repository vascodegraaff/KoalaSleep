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

  const baseName = item.id.replace(/[^a-zA-Z0-9]+/g, "-");
  const saved = await tryDownloadThumbnail(item.thumbnailUrl, baseName);
  if (saved) {
    await setThumbFile(item.id, saved.fileName);
    return redirect(saved.url, request);
  }

  // Instagram CDN URLs usually expire within days. Recover a current URL from
  // the public embed page, then persist the image so subsequent requests never
  // need to hit Instagram again. TikTok uses its public oEmbed endpoint.
  const fallback = await fallbackThumbnailUrl(item);
  const recovered = fallback && fallback !== item.thumbnailUrl
    ? await tryDownloadThumbnail(fallback, baseName)
    : null;
  if (!recovered) return new Response("Thumbnail unavailable", { status: 404 });

  await setThumbFile(item.id, recovered.fileName);
  return redirect(recovered.url, request);
}

function redirect(pathname, request) {
  return new Response(null, {
    status: 302,
    headers: { Location: new URL(pathname, request.url).toString() }
  });
}

async function fallbackThumbnailUrl(item) {
  if (!item.url) return "";

  if (item.channel === "instagram") {
    return instagramEmbedThumbnail(item.url);
  }
  if (item.channel !== "tiktok") return "";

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

async function tryDownloadThumbnail(url, baseName) {
  if (!url || url === "tiktok-oembed") return null;
  try {
    return await downloadToBucket(url, "library", baseName);
  } catch {
    return null;
  }
}

async function instagramEmbedThumbnail(postUrl) {
  try {
    const endpoint = new URL(postUrl);
    endpoint.search = "";
    endpoint.hash = "";
    endpoint.pathname = `${endpoint.pathname.replace(/\/+$/, "")}/embed/`;
    const response = await fetch(endpoint, {
      cache: "no-store",
      headers: {
        Accept: "text/html",
        "User-Agent": "Mozilla/5.0 (compatible; KoalaGrowthStudio/1.0)"
      }
    });
    if (!response.ok) return "";
    const html = await response.text();
    const imageTag = html.match(/<img\b[^>]*\bclass=["'][^"']*\bEmbeddedMediaImage\b[^"']*["'][^>]*>/i)?.[0] || "";
    const source = imageTag.match(/\bsrc=["']([^"']+)["']/i)?.[1] || "";
    return decodeHtmlAttribute(source);
  } catch {
    return "";
  }
}

function decodeHtmlAttribute(value) {
  return String(value || "")
    .replace(/&amp;|&#0*38;|&#x0*26;/gi, "&")
    .replace(/&quot;|&#0*34;|&#x0*22;/gi, '"')
    .replace(/&#0*39;|&#x0*27;|&apos;/gi, "'");
}
