// Shared normalization for Instagram/TikTok posts fetched through Apify
// actors. Used by the /api/apify-social route (client-driven fetches from the
// growth page) and the media library's server-side sync, so both paths store
// the exact same post shape on competitors.

// Organic posts below this view count are noise: never store or index them.
// Posts with unknown views (Instagram images don't report views) pass unless
// the caller demands a known count (trending search results always have one).
export const MIN_SOCIAL_VIEWS = 1000;

export function meetsMinViews(views, { requireKnown = false } = {}) {
  const number = toNumber(views);
  if (number === null) return !requireKnown;
  return number >= MIN_SOCIAL_VIEWS;
}

export function buildActorInput(body) {
  const jsonOverride = String(body?.inputJson || "").trim();
  if (jsonOverride) return JSON.parse(jsonOverride);
  if (body?.input && typeof body.input === "object") return body.input;

  const profileUrl = String(body?.profileUrl || body?.url || "").trim();
  const handle = cleanHandle(body?.handle || extractHandle(profileUrl, body?.platform));
  const startUrls = profileUrl ? [{ url: profileUrl }] : [];
  const directUrls = profileUrl ? [profileUrl] : [];
  const usernames = handle ? [handle] : [];

  return compactObject({
    directUrls,
    startUrls,
    urls: directUrls,
    profiles: usernames,
    usernames,
    handles: usernames,
    resultsLimit: body.limit,
    maxItems: body.limit,
    resultsPerPage: body.limit
  });
}

export function normalizeSocialPost(item = {}, platform) {
  const caption = pickString(item, [
    "caption",
    "text",
    "description",
    "title",
    "shortcodeText",
    "videoDescription",
    "desc"
  ]);
  const url = pickString(item, [
    "url",
    "postUrl",
    "post_url",
    "webVideoUrl",
    "videoWebUrl",
    "displayUrl",
    "link"
  ]);
  const videoUrl = pickString(item, ["videoUrl", "video_url", "videoPlayUrl", "videoDownloadUrl", "video"]);
  const thumbnailUrl = pickString(item, ["thumbnailUrl", "thumbnail_url", "displayUrl", "coverUrl", "cover", "image"]);
  const imageUrl = pickString(item, ["imageUrl", "image_url", "displayUrl", "photoUrl", "thumbnailUrl"]);
  const images = normalizeImages(item);
  const likes = toNumber(pickRaw(item, ["likesCount", "likeCount", "likes", "diggCount"]));
  const comments = toNumber(pickRaw(item, ["commentsCount", "commentCount", "comments"]));
  const shares = toNumber(pickRaw(item, ["sharesCount", "shareCount", "shares"]));
  const views = toNumber(pickRaw(item, ["viewsCount", "viewCount", "playCount", "plays", "videoPlayCount"]));
  const format = inferFormat({ item, videoUrl, images });

  return compactObject({
    id: String(pickRaw(item, ["id", "postId", "shortCode", "shortcode", "awemeId"]) || ""),
    platform,
    url,
    caption,
    hook: extractHook(caption),
    format,
    timestamp: pickString(item, ["timestamp", "takenAt", "takenAtTimestamp", "createdAt", "createTime", "publishedAt"]),
    likes,
    comments,
    shares,
    views,
    engagement: scoreEngagement({ likes, comments, shares, views }),
    videoUrl,
    thumbnailUrl,
    imageUrl,
    images,
    hashtags: normalizeHashtags(pickRaw(item, ["hashtags", "tags"]), caption),
    ownerUsername: cleanHandle(pickRaw(item, ["ownerUsername", "username", "authorMeta.name", "author.username", "author.uniqueId"]))
  });
}

export function summarizeSocialPosts(posts) {
  const formatCounts = posts.reduce((acc, post) => {
    const key = post.format || "unknown";
    acc[key] = (acc[key] || 0) + 1;
    return acc;
  }, {});
  const topHashtags = topCounts(posts.flatMap(post => post.hashtags || []), 12);
  const topHooks = posts
    .slice()
    .sort((a, b) => (b.engagement || 0) - (a.engagement || 0))
    .map(post => post.hook)
    .filter(Boolean)
    .slice(0, 12);

  return compactObject({
    totalPosts: posts.length,
    formatCounts,
    topHashtags,
    topHooks,
    medianViews: median(posts.map(post => post.views).filter(value => value !== null)),
    medianLikes: median(posts.map(post => post.likes).filter(value => value !== null))
  });
}

export function extractSocialItems(data) {
  if (Array.isArray(data)) return data;
  if (data && typeof data === "object") {
    for (const key of ["items", "data", "results", "posts", "videos"]) {
      if (Array.isArray(data[key])) return data[key];
    }
    return [data];
  }
  return [];
}

export function dedupeSocialPosts(items) {
  const seen = new Set();
  return items.filter(item => {
    const key = item.id || item.url || `${item.platform}-${item.caption}`;
    if (!key || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function extractHandle(value, platform) {
  const raw = String(value || "").trim();
  if (!raw) return "";
  if (raw.startsWith("@")) return raw.slice(1);
  try {
    const url = new URL(raw.startsWith("http") ? raw : `https://${raw}`);
    const parts = url.pathname.split("/").filter(Boolean);
    const handle = parts.find(part => part.startsWith("@")) || parts[0] || "";
    return cleanHandle(handle);
  } catch {
    return cleanHandle(raw);
  }
}

function cleanHandle(value) {
  return String(value || "")
    .trim()
    .replace(/^@/, "")
    .replace(/[/?#].*$/, "");
}

function inferFormat({ item, videoUrl, images }) {
  const typeText = String(item.type || item.productType || item.mediaType || item.displayFormat || "").toLowerCase();
  if (typeText.includes("carousel") || images.length > 1) return "carousel";
  if (typeText.includes("video") || videoUrl || item.isVideo) return "video";
  if (images.length || item.imageUrl || item.displayUrl) return "image";
  return typeText || "post";
}

function normalizeImages(item) {
  const candidates = [];
  for (const field of ["images", "imageUrls", "image_urls", "childPosts", "carouselMedia", "media"]) {
    const value = item[field];
    if (Array.isArray(value)) candidates.push(...value);
  }
  return candidates
    .map(candidate => {
      if (typeof candidate === "string") return candidate;
      if (candidate && typeof candidate === "object") {
        return pickString(candidate, ["url", "imageUrl", "displayUrl", "src", "thumbnailUrl"]);
      }
      return "";
    })
    .filter(Boolean)
    .slice(0, 8);
}

function normalizeHashtags(value, caption = "") {
  const fromValue = Array.isArray(value)
    ? value.map(item => (typeof item === "string" ? item : item?.name || item?.tag || "")).filter(Boolean)
    : String(value || "")
        .split(/[\s,]+/)
        .filter(Boolean);
  const fromCaption = String(caption || "").match(/#[\p{L}\p{N}_]+/gu) || [];
  return unique([...fromValue, ...fromCaption].map(tag => tag.replace(/^#/, "").toLowerCase())).slice(0, 20);
}

function pickString(object, fields) {
  const value = pickRaw(object, fields);
  if (value === null || value === undefined) return "";
  if (typeof value === "string") return value.trim();
  if (typeof value === "number") return String(value);
  return "";
}

function pickRaw(object, fields) {
  for (const field of fields) {
    const value = field.split(".").reduce((current, part) => (current && typeof current === "object" ? current[part] : undefined), object);
    if (value !== undefined && value !== null && value !== "") return value;
  }
  return null;
}

function toNumber(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function scoreEngagement({ likes, comments, shares, views }) {
  return [likes, comments, shares, views ? views * 0.02 : null]
    .filter(value => Number.isFinite(Number(value)))
    .reduce((sum, value) => sum + Number(value), 0);
}

function extractHook(text) {
  return String(text || "")
    .replace(/\s+/g, " ")
    .trim()
    .split(/(?<=[.!?])\s+/)[0]
    ?.slice(0, 180) || "";
}

function topCounts(values, limit) {
  const counts = values.reduce((acc, value) => {
    if (!value) return acc;
    acc[value] = (acc[value] || 0) + 1;
    return acc;
  }, {});
  return Object.entries(counts)
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
    .slice(0, limit)
    .map(([label, count]) => ({ label, count }));
}

function median(values) {
  const numbers = values.map(Number).filter(Number.isFinite).sort((a, b) => a - b);
  if (!numbers.length) return null;
  const middle = Math.floor(numbers.length / 2);
  return numbers.length % 2 ? numbers[middle] : Math.round((numbers[middle - 1] + numbers[middle]) / 2);
}

function unique(values) {
  return [...new Set(values.filter(Boolean))];
}

function compactObject(object) {
  return Object.fromEntries(
    Object.entries(object).filter(([, value]) => {
      if (Array.isArray(value)) return value.length > 0;
      if (value && typeof value === "object") return Object.keys(value).length > 0;
      return value !== undefined && value !== null && value !== "";
    })
  );
}
