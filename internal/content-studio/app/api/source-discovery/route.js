const REQUEST_TIMEOUT_MS = 14000;
const SEARCH_ORIGIN = "https://duckduckgo.com/html/";

export const runtime = "nodejs";

export async function POST(request) {
  try {
    const body = await request.json();
    const name = String(body?.name || "").trim();
    const developer = String(body?.developer || "").trim();
    const appId = String(body?.appId || "").trim();

    if (!name && !developer && !appId) {
      return Response.json({ ok: false, error: "Add an app name, developer, or app ID first." }, { status: 400 });
    }

    const context = { name, developer, appId };
    const queries = buildQueries(context);
    const settled = await Promise.allSettled(queries.map(query => searchWeb(query)));
    const results = settled.flatMap((result, index) => {
      if (result.status !== "fulfilled") return [];
      return result.value.map(item => ({ ...item, query: queries[index] }));
    });

    const candidates = {
      instagram: withGeneratedFallback(rankCandidates(extractPlatformCandidates(results, "instagram"), context), "instagram", context),
      tiktok: withGeneratedFallback(rankCandidates(extractPlatformCandidates(results, "tiktok"), context), "tiktok", context),
      facebook: withGeneratedFallback(rankCandidates(extractPlatformCandidates(results, "facebook"), context), "facebook", context)
    };

    return Response.json({
      ok: true,
      source: "source-discovery-agent",
      fetchedAt: new Date().toISOString(),
      meta: {
        searchTerm: name || developer || appId,
        facebookUrl: candidates.facebook[0]?.url || "",
        facebookCandidates: candidates.facebook.slice(0, 5)
      },
      instagram: {
        url: candidates.instagram[0]?.url || "",
        candidates: candidates.instagram.slice(0, 5)
      },
      tiktok: {
        url: candidates.tiktok[0]?.url || "",
        candidates: candidates.tiktok.slice(0, 5)
      },
      warnings: settled
        .filter(result => result.status === "rejected")
        .map(result => result.reason?.message || "Search failed.")
        .slice(0, 4)
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Source discovery failed."
      },
      { status: 500 }
    );
  }
}

function buildQueries({ name, developer }) {
  const terms = unique([name, developer].filter(Boolean));
  const base = terms[0] || terms[1] || "";
  return unique([
    ...terms.flatMap(term => [
      `site:instagram.com ${quote(term)}`,
      `site:tiktok.com ${quote(term)}`,
      `site:facebook.com ${quote(term)}`,
      `${quote(term)} official instagram`,
      `${quote(term)} official tiktok`,
      `${quote(term)} facebook page`
    ]),
    base ? `${quote(base)} app instagram tiktok facebook` : ""
  ]).filter(Boolean);
}

async function searchWeb(query) {
  const response = await fetchWithTimeout(`${SEARCH_ORIGIN}?q=${encodeURIComponent(query)}`, {
    headers: {
      Accept: "text/html,application/xhtml+xml",
      "Accept-Language": "en-US,en;q=0.9",
      "User-Agent":
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
    }
  });
  if (!response.ok) throw new Error(`Search returned ${response.status}.`);
  const html = await response.text();
  return parseSearchResults(html);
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

function parseSearchResults(html) {
  const results = [];
  const resultPattern = /<a[^>]+class="[^"]*result__a[^"]*"[^>]+href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/gi;
  let match;
  while ((match = resultPattern.exec(html))) {
    const url = decodeSearchUrl(match[1]);
    if (!url) continue;
    results.push({
      url,
      title: stripHtml(match[2])
    });
  }

  if (results.length) return results;

  const linkPattern = /href="([^"]+)"/gi;
  while ((match = linkPattern.exec(html))) {
    const url = decodeSearchUrl(match[1]);
    if (url) results.push({ url, title: "" });
  }
  return dedupeByUrl(results).slice(0, 40);
}

function decodeSearchUrl(value) {
  const raw = decodeHtml(value || "");
  if (!raw) return "";
  try {
    const maybeUrl = raw.startsWith("//") ? `https:${raw}` : raw;
    const parsed = new URL(maybeUrl, "https://duckduckgo.com");
    const uddg = parsed.searchParams.get("uddg");
    if (uddg) return decodeURIComponent(uddg);
    if (["instagram.com", "www.instagram.com", "tiktok.com", "www.tiktok.com", "facebook.com", "www.facebook.com"].some(host => parsed.hostname === host)) {
      return parsed.toString();
    }
  } catch {
    return "";
  }
  return "";
}

function extractPlatformCandidates(results, platform) {
  return dedupeByUrl(
    results
      .map(result => normalizePlatformCandidate(result, platform))
      .filter(Boolean)
  );
}

function normalizePlatformCandidate(result, platform) {
  try {
    const url = new URL(result.url);
    const host = url.hostname.replace(/^www\./, "").toLowerCase();
    const parts = url.pathname.split("/").filter(Boolean);
    const first = parts[0] || "";

    if (platform === "instagram") {
      if (host !== "instagram.com" || !first || ignoredInstagramPath(first)) return null;
      return candidate(`https://www.instagram.com/${first}/`, result);
    }

    if (platform === "tiktok") {
      if (host !== "tiktok.com" || !first.startsWith("@")) return null;
      return candidate(`https://www.tiktok.com/${first}`, result);
    }

    if (platform === "facebook") {
      if (host !== "facebook.com" || !first || ignoredFacebookPath(first)) return null;
      return candidate(`https://www.facebook.com/${first}/`, result);
    }
  } catch {
    return null;
  }
  return null;
}

function candidate(url, result) {
  return {
    url,
    title: result.title || "",
    query: result.query || ""
  };
}

function rankCandidates(candidates, context) {
  return candidates
    .map(candidate => ({
      ...candidate,
      score: scoreCandidate(candidate, context)
    }))
    .filter(candidate => candidate.score > 0)
    .sort((a, b) => b.score - a.score || a.url.localeCompare(b.url));
}

function withGeneratedFallback(candidates, platform, context) {
  if (candidates.length) return candidates;
  return generatedHandleCandidates(platform, context);
}

function generatedHandleCandidates(platform, { name, developer }) {
  const handles = generatedHandles(name, developer);
  return handles.map((handle, index) => {
    const url =
      platform === "instagram"
        ? `https://www.instagram.com/${handle}/`
        : platform === "tiktok"
          ? `https://www.tiktok.com/@${handle}`
          : `https://www.facebook.com/${handle}/`;
    return {
      url,
      title: "Generated source candidate",
      query: "generated",
      score: Math.max(1, 4 - index)
    };
  });
}

function generatedHandles(name, developer) {
  const compactName = compact(name);
  const words = String(name || "")
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter(word => word.length > 2 && !["the", "and", "for", "app", "ios"].includes(word));
  const firstWord = words[0] || compactName;
  const compactDeveloper = compact(developer).replace(/ltd|llc|inc|software|digital|limited/g, "");
  return unique([
    firstWord,
    `${firstWord}app`,
    compactName,
    `${firstWord}sleep`,
    `${firstWord}tracker`,
    compactDeveloper,
    `${compactDeveloper}app`
  ])
    .filter(handle => handle && handle.length > 2)
    .slice(0, 4);
}

function scoreCandidate(candidate, { name, developer }) {
  const targetWords = tokenSet(`${name} ${developer}`);
  const haystack = tokenSet(`${candidate.url} ${candidate.title} ${candidate.query}`);
  if (!targetWords.size) return 1;

  let score = 0;
  const compactUrl = compact(candidate.url);
  for (const word of targetWords) {
    if (word.length > 2 && haystack.has(word)) score += 3;
    if (word.length > 4 && compactUrl.includes(word)) score += 4;
  }

  const compactTarget = compact(`${name} ${developer}`);
  if (compactTarget && compactUrl.includes(compactTarget.slice(0, Math.min(12, compactTarget.length)))) score += 6;
  if (/official|app|sleep|alarm|tracker/i.test(`${candidate.title} ${candidate.query}`)) score += 1;
  return score;
}

function ignoredInstagramPath(path) {
  return ["p", "reel", "reels", "stories", "explore", "accounts", "about", "developer", "privacy", "terms"].includes(path.toLowerCase());
}

function ignoredFacebookPath(path) {
  return [
    "ads",
    "business",
    "events",
    "groups",
    "help",
    "login",
    "marketplace",
    "pages",
    "permalink.php",
    "photo",
    "plugins",
    "reel",
    "share",
    "story.php",
    "watch"
  ].includes(path.toLowerCase());
}

function tokenSet(value) {
  return new Set(
    String(value || "")
      .toLowerCase()
      .split(/[^a-z0-9]+/)
      .filter(Boolean)
  );
}

function compact(value) {
  return String(value || "")
    .toLowerCase()
    .replace(/[^a-z0-9]/g, "");
}

function stripHtml(value) {
  return decodeHtml(String(value || "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim());
}

function decodeHtml(value) {
  return String(value || "")
    .replace(/&amp;/g, "&")
    .replace(/&quot;/g, '"')
    .replace(/&#x27;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">");
}

function quote(value) {
  return `"${String(value || "").replace(/"/g, "")}"`;
}

function dedupeByUrl(items) {
  const seen = new Set();
  return items.filter(item => {
    if (!item?.url || seen.has(item.url)) return false;
    seen.add(item.url);
    return true;
  });
}

function unique(values) {
  return [...new Set(values.filter(Boolean))];
}
