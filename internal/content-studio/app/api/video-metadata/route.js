const MAX_HTML_CHARS = 750000;
const REQUEST_TIMEOUT_MS = 9000;

export async function POST(request) {
  try {
    const body = await request.json();
    const sourceUrl = String(body?.url || "").trim();
    const parsedUrl = parseHttpUrl(sourceUrl);

    if (!parsedUrl) {
      return Response.json(
        { ok: false, error: "Paste a valid http or https video URL." },
        { status: 400 }
      );
    }

    const provider = detectProvider(parsedUrl);
    const warnings = [];

    let metadata = null;
    if (provider === "TikTok") {
      metadata = await fetchTikTokOEmbed(parsedUrl, warnings);
    }

    if (provider === "Instagram") {
      metadata = await fetchInstagramOEmbed(parsedUrl, warnings);
    }

    const fallback = await fetchOpenGraphMetadata(parsedUrl, provider, warnings);
    const merged = mergeMetadata(parsedUrl, provider, metadata, fallback, warnings);

    return Response.json({ ok: true, metadata: merged });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Metadata extraction failed."
      },
      { status: 500 }
    );
  }
}

function parseHttpUrl(value) {
  try {
    const url = new URL(value);
    if (!["http:", "https:"].includes(url.protocol)) return null;
    return url;
  } catch {
    return null;
  }
}

function detectProvider(url) {
  const host = url.hostname.replace(/^www\./, "").toLowerCase();
  if (host.includes("tiktok.com")) return "TikTok";
  if (host.includes("instagram.com")) return "Instagram";
  if (host.includes("youtube.com") || host.includes("youtu.be")) return "YouTube";
  return "Web";
}

async function fetchTikTokOEmbed(url, warnings) {
  const endpoint = new URL("https://www.tiktok.com/oembed");
  endpoint.searchParams.set("url", url.toString());

  try {
    const response = await fetchWithTimeout(endpoint, {
      headers: {
        Accept: "application/json"
      }
    });
    if (!response.ok) {
      warnings.push(`TikTok oEmbed returned ${response.status}.`);
      return null;
    }

    const data = await response.json();
    const html = String(data.html || "");
    return compactObject({
      source: "tiktok-oembed",
      providerName: data.provider_name || "TikTok",
      platform: "TikTok",
      title: cleanText(data.title),
      description: extractTikTokDescription(html) || cleanText(data.title),
      authorName: cleanText(data.author_name),
      authorUrl: data.author_url || "",
      thumbnailUrl: data.thumbnail_url || "",
      embedHtml: html,
      videoId: extractTikTokPostId(
        html.match(/data-video-id="([^"]+)"/)?.[1] ||
        html.match(/data-post-id="([^"]+)"/)?.[1] ||
        html
      ),
      hashtags: extractHashtags(`${data.title || ""} ${html}`),
      musicTitle: extractTikTokMusic(html),
      raw: data
    });
  } catch (error) {
    warnings.push(`TikTok oEmbed failed: ${error.message}`);
    return null;
  }
}

async function fetchInstagramOEmbed(url, warnings) {
  const token = process.env.INSTAGRAM_OEMBED_TOKEN || process.env.META_ACCESS_TOKEN;
  if (!token) {
    warnings.push("Instagram oEmbed skipped because INSTAGRAM_OEMBED_TOKEN is not configured.");
    return null;
  }

  const graphVersion = process.env.META_GRAPH_VERSION || "v23.0";
  const endpoint = new URL(`https://graph.facebook.com/${graphVersion}/instagram_oembed`);
  endpoint.searchParams.set("url", url.toString());
  endpoint.searchParams.set("omitscript", "true");
  endpoint.searchParams.set("access_token", token);

  try {
    const response = await fetchWithTimeout(endpoint, {
      headers: {
        Accept: "application/json"
      }
    });
    if (!response.ok) {
      warnings.push(`Instagram oEmbed returned ${response.status}.`);
      return null;
    }

    const data = await response.json();
    return compactObject({
      source: "instagram-oembed",
      providerName: data.provider_name || "Instagram",
      platform: "Instagram Reel",
      title: cleanText(data.title),
      description: cleanText(data.title),
      authorName: cleanText(data.author_name),
      authorUrl: data.author_url || "",
      thumbnailUrl: data.thumbnail_url || "",
      embedHtml: data.html || "",
      raw: data
    });
  } catch (error) {
    warnings.push(`Instagram oEmbed failed: ${error.message}`);
    return null;
  }
}

async function fetchOpenGraphMetadata(url, provider, warnings) {
  try {
    const response = await fetchWithTimeout(url, {
      redirect: "follow",
      headers: {
        Accept: "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
        "User-Agent":
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
      }
    });

    if (!response.ok) {
      warnings.push(`Page metadata fetch returned ${response.status}.`);
      return null;
    }

    const contentType = response.headers.get("content-type") || "";
    if (!contentType.includes("text/html")) {
      warnings.push(`Page metadata fetch returned ${contentType || "non-HTML content"}.`);
      return null;
    }

    const html = (await response.text()).slice(0, MAX_HTML_CHARS);
    const canonicalUrl = getCanonicalUrl(html, url);
    const title =
      getMeta(html, "property", "og:title") ||
      getMeta(html, "name", "twitter:title") ||
      extractTitle(html);
    const description =
      getMeta(html, "property", "og:description") ||
      getMeta(html, "name", "description") ||
      getMeta(html, "name", "twitter:description");
    const image =
      getMeta(html, "property", "og:image") ||
      getMeta(html, "name", "twitter:image") ||
      getMeta(html, "property", "og:image:secure_url");
    const author =
      getMeta(html, "name", "author") ||
      getMeta(html, "property", "article:author") ||
      extractHandle(url, title || description || "");

    return compactObject({
      source: "open-graph",
      providerName: provider,
      platform: provider === "Instagram" ? "Instagram Reel" : provider,
      title: cleanText(title),
      description: cleanText(description),
      authorName: cleanText(author),
      thumbnailUrl: absolutizeUrl(image, url),
      videoId: provider === "TikTok"
        ? extractTikTokPostId(response.url || canonicalUrl || url.toString()) || extractTikTokPostId(html)
        : "",
      hashtags: extractHashtags(`${title || ""} ${description || ""}`)
    });
  } catch (error) {
    warnings.push(`Open Graph fallback failed: ${error.message}`);
    return null;
  }
}

function mergeMetadata(url, provider, primary, fallback, warnings) {
  const merged = {
    platform: provider === "Instagram" ? "Instagram Reel" : provider,
    providerName: provider,
    sourceUrl: url.toString(),
    source: "manual",
    title: "",
    description: "",
    authorName: "",
    authorUrl: "",
    thumbnailUrl: "",
    embedHtml: "",
    videoId: "",
    hashtags: [],
    musicTitle: "",
    fetchedAt: new Date().toISOString(),
    warnings
  };

  for (const source of [fallback, primary]) {
    if (!source) continue;
    for (const [key, value] of Object.entries(source)) {
      if (key === "raw") continue;
      if (key === "hashtags") {
        merged.hashtags = unique([...(merged.hashtags || []), ...(value || [])]);
      } else if (value) {
        merged[key] = value;
      }
    }
  }

  merged.title = merged.title || inferTitleFromUrl(url, provider);
  merged.description = merged.description || merged.title;
  merged.hookSuggestion = buildHookSuggestion(merged);
  merged.formatSuggestion = provider === "TikTok" || provider === "Instagram" ? "Trend sound" : "POV";

  return merged;
}

async function fetchWithTimeout(url, options = {}) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
  try {
    return await fetch(url, {
      ...options,
      cache: "no-store",
      signal: controller.signal
    });
  } finally {
    clearTimeout(timeout);
  }
}

function getMeta(html, attrName, attrValue) {
  const escaped = escapeRegExp(attrValue);
  const attr = escapeRegExp(attrName);
  const regexes = [
    new RegExp(`<meta[^>]+${attr}=["']${escaped}["'][^>]+content=["']([^"']*)["'][^>]*>`, "i"),
    new RegExp(`<meta[^>]+content=["']([^"']*)["'][^>]+${attr}=["']${escaped}["'][^>]*>`, "i")
  ];
  for (const regex of regexes) {
    const match = html.match(regex);
    if (match?.[1]) return decodeHtml(match[1]);
  }
  return "";
}

function extractTitle(html) {
  return decodeHtml(html.match(/<title[^>]*>([\s\S]*?)<\/title>/i)?.[1] || "");
}

function extractTikTokDescription(html) {
  const paragraph = html.match(/<p>([\s\S]*?)<\/p>/i)?.[1] || "";
  return cleanText(stripTags(paragraph));
}

function extractTikTokMusic(html) {
  const title = html.match(/title=["'](♬[^"']+)["']/)?.[1] || "";
  return cleanText(title.replace(/^♬\s*/, ""));
}

function extractTikTokPostId(value) {
  const text = String(value || "");
  if (/^\d+$/.test(text)) return text;
  return text.match(/\/(?:video|photo)\/(\d+)/i)?.[1] || "";
}

function getCanonicalUrl(html, baseUrl) {
  const value = html.match(/<link[^>]+rel=["']canonical["'][^>]+href=["']([^"']+)["'][^>]*>/i)?.[1]
    || html.match(/<link[^>]+href=["']([^"']+)["'][^>]+rel=["']canonical["'][^>]*>/i)?.[1]
    || "";
  return absolutizeUrl(decodeHtml(value), baseUrl);
}

function extractHashtags(value) {
  const matches = String(value || "").match(/#[\p{L}\p{N}_]+/gu) || [];
  return unique(matches.map(tag => tag.toLowerCase()));
}

function extractHandle(url, text) {
  const pathHandle = url.pathname.split("/").find(part => part.startsWith("@"));
  if (pathHandle) return pathHandle;
  const textHandle = String(text || "").match(/@[\w.]+/)?.[0] || "";
  return textHandle;
}

function inferTitleFromUrl(url, provider) {
  const handle = extractHandle(url, "");
  if (handle) return `${provider} ${handle}`;
  return `${provider} idea`;
}

function buildHookSuggestion(metadata) {
  const text = cleanText(metadata.description || metadata.title || "");
  if (!text) return "";
  const firstSentence = text.split(/(?<=[.!?])\s+/)[0] || text;
  return firstSentence.length > 140 ? `${firstSentence.slice(0, 137)}...` : firstSentence;
}

function stripTags(value) {
  return String(value || "").replace(/<[^>]+>/g, " ");
}

function decodeHtml(value) {
  return String(value || "")
    .replace(/&amp;/g, "&")
    .replace(/&quot;/g, '"')
    .replace(/&#039;/g, "'")
    .replace(/&#x27;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/\s+/g, " ")
    .trim();
}

function cleanText(value) {
  return decodeHtml(stripTags(value));
}

function absolutizeUrl(value, baseUrl) {
  if (!value) return "";
  try {
    return new URL(value, baseUrl).toString();
  } catch {
    return value;
  }
}

function compactObject(object) {
  return Object.fromEntries(
    Object.entries(object).filter(([, value]) => {
      if (Array.isArray(value)) return value.length > 0;
      return value !== undefined && value !== null && value !== "";
    })
  );
}

function unique(values) {
  return [...new Set(values.filter(Boolean))];
}

function escapeRegExp(value) {
  return String(value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}
