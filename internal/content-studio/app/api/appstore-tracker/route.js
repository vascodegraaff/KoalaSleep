const REQUEST_TIMEOUT_MS = 12000;
const APPSTORE_TRACKER_ORIGIN = "https://www.appstoretracker.com";

export async function POST(request) {
  try {
    const body = await request.json();
    const input = String(body?.url || body?.appId || "").trim();
    const appId = parseAppId(input);
    const country = normalizeCountry(body?.country || "US");

    if (!appId) {
      return Response.json(
        { ok: false, error: "Paste an App Store Tracker app URL or numeric App Store ID." },
        { status: 400 }
      );
    }

    const warnings = [];
    const [coreResult, itunesResult, countryRankingsResult] = await Promise.allSettled([
      fetchAppStoreTrackerJson(`/api/app-detail/core?appId=${appId}&country=${country}`, warnings),
      fetchAppStoreTrackerJson(`/api/app-detail/itunes?appId=${appId}&country=${country}`, warnings),
      fetchAppStoreTrackerJson(`/api/app-country-rankings?appId=${appId}`, warnings)
    ]);

    const core = unwrapSettled(coreResult, warnings, "Core metrics");
    const itunes = unwrapSettled(itunesResult, warnings, "iTunes metadata");
    const countryRankings = unwrapSettled(countryRankingsResult, warnings, "Country rankings");

    if (!core && !itunes && !countryRankings) {
      return Response.json(
        { ok: false, error: warnings[0] || "App Store Tracker fetch failed." },
        { status: 502 }
      );
    }

    return Response.json({
      ok: true,
      app: normalizeCompetitorSnapshot({
        appId,
        country,
        input,
        core,
        itunes,
        countryRankings,
        warnings
      })
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "App Store Tracker fetch failed."
      },
      { status: 500 }
    );
  }
}

function parseAppId(value) {
  const raw = String(value || "").trim();
  if (!raw) return "";
  const directId = raw.match(/^\d{8,}$/)?.[0];
  if (directId) return directId;

  const withProtocol = raw.startsWith("http://") || raw.startsWith("https://") ? raw : `https://${raw}`;
  try {
    const url = new URL(withProtocol);
    const host = url.hostname.replace(/^www\./, "").toLowerCase();
    if (!["appstoretracker.com", "apps.apple.com"].some(allowed => host === allowed || host.endsWith(`.${allowed}`))) {
      return "";
    }
    return url.pathname.match(/(\d{8,})(?:\/)?$/)?.[1] || url.pathname.match(/id(\d{8,})/)?.[1] || "";
  } catch {
    return raw.match(/(\d{8,})/)?.[1] || "";
  }
}

function normalizeCountry(value) {
  return String(value || "US")
    .trim()
    .slice(0, 2)
    .toUpperCase()
    .replace(/[^A-Z]/g, "") || "US";
}

async function fetchAppStoreTrackerJson(path, warnings) {
  const response = await fetchWithTimeout(`${APPSTORE_TRACKER_ORIGIN}${path}`, {
    headers: {
      Accept: "application/json",
      "Accept-Language": "en-US,en;q=0.9",
      "User-Agent":
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
    }
  });

  if (!response.ok) {
    warnings.push(`${path} returned ${response.status}.`);
    return null;
  }

  const contentType = response.headers.get("content-type") || "";
  if (!contentType.includes("application/json")) {
    warnings.push(`${path} returned ${contentType || "non-JSON content"}.`);
    return null;
  }

  return response.json();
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

function unwrapSettled(result, warnings, label) {
  if (result.status === "fulfilled") return result.value;
  warnings.push(`${label} failed: ${result.reason?.message || "unknown error"}`);
  return null;
}

function normalizeCompetitorSnapshot({ appId, country, input, core, itunes, countryRankings, warnings }) {
  const countryRows = Array.isArray(countryRankings?.items) ? countryRankings.items : [];
  const topCountries = countryRows
    .filter(row => Number.isFinite(Number(row?.ranking_position)))
    .sort((a, b) => Number(a.ranking_position) - Number(b.ranking_position))
    .slice(0, 12)
    .map(row => ({
      countryCode: String(row.country_code || "").toUpperCase(),
      rank: toNumber(row.ranking_position),
      previousRank: toNumber(row.previous_ranking_position),
      change: computeRankChange(row.ranking_position, row.previous_ranking_position),
      ratingCount: toNumber(row.rating_count),
      rankingCreatedAt: row.ranking_created_at || ""
    }));

  return compactObject({
    appId,
    country,
    input,
    sourceUrl: appStoreTrackerUrl(appId),
    trackerUrl: appStoreTrackerUrl(appId),
    appStoreUrl: core?.URL || itunes?.trackViewUrl || "",
    bundleId: itunes?.bundleId || "",
    name: core?.Name || itunes?.trackName || itunes?.trackCensoredName || "",
    developer: core?.["Developer Name"] || itunes?.artistName || itunes?.sellerName || "",
    developerId: itunes?.artistId ? String(itunes.artistId) : "",
    iconUrl: core?.["Icon URL"] || itunes?.artworkUrl512 || itunes?.artworkUrl100 || "",
    category: itunes?.primaryGenreName || core?.category_id || "",
    categoryId: String(itunes?.primaryGenreId || core?.category_id || ""),
    genres: Array.isArray(itunes?.genres) ? itunes.genres : [],
    formattedPrice: itunes?.formattedPrice || "",
    minimumOsVersion: itunes?.minimumOsVersion || "",
    contentRating: itunes?.trackContentRating || itunes?.contentAdvisoryRating || "",
    fileSizeBytes: itunes?.fileSizeBytes || "",
    releaseDate: itunes?.releaseDate || "",
    currentVersionReleaseDate: itunes?.currentVersionReleaseDate || "",
    releaseNotes: itunes?.releaseNotes || "",
    screenshots: normalizeScreenshots(itunes),
    metrics: compactObject({
      rank: toNumber(core?.ranking_position),
      previousRank: toNumber(core?.previous_ranking_position),
      rankChange: computeRankChange(core?.ranking_position, core?.previous_ranking_position),
      rankingType: core?.ranking_type || "",
      rankingCreatedAt: core?.ranking_created_at || "",
      rating: toNumber(core?.average_rating ?? itunes?.averageUserRatingForCurrentVersion),
      ratingCount: toNumber(core?.rating_count ?? itunes?.userRatingCountForCurrentVersion),
      ratingsCreatedAt: core?.ratings_created_at || "",
      revenueEstimate: toNumber(core?.revenue_estimate),
      downloadsEstimate: toNumber(core?.downloads_estimate),
      revenueCurrency: core?.revenue_currency || "USD",
      revenueCreatedAt: core?.revenue_created_at || ""
    }),
    topCountries,
    fetchedAt: new Date().toISOString(),
    warnings
  });
}

function appStoreTrackerUrl(appId) {
  return `${APPSTORE_TRACKER_ORIGIN}/app/app-${appId}`;
}

function normalizeScreenshots(itunes) {
  const screenshots = itunes?.screenshotUrls || itunes?.["Screenshot URLs"] || [];
  return Array.isArray(screenshots) ? screenshots.slice(0, 8) : [];
}

function computeRankChange(rank, previousRank) {
  const current = toNumber(rank);
  const previous = toNumber(previousRank);
  if (current === null || previous === null) return null;
  return previous - current;
}

function toNumber(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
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
