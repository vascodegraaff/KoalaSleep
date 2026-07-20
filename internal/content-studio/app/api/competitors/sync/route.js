import { listCompetitors, upsertCompetitor } from "../../../../lib/competitor-db";
import { fetchAppStoreSnapshot } from "../../../../lib/appstore-tracker";
import { fetchMetaAds } from "../../../../lib/meta-ads";

export async function POST(request) {
  try {
    const body = await request.json();
    const competitorId = String(body?.competitorId || "").trim();
    if (!competitorId) {
      return Response.json({ ok: false, error: "competitorId is required." }, { status: 400 });
    }

    const competitors = await listCompetitors();
    const competitor = competitors.find(entry => entry.id === competitorId || entry.appId === competitorId);
    if (!competitor) {
      return Response.json({ ok: false, error: `Competitor ${competitorId} not found.` }, { status: 404 });
    }

    const include = body?.include && typeof body.include === "object" ? body.include : {};
    const includeAppStore = include.appstore !== false;
    const includeMetaAds = include.metaAds !== false;
    const adsLimit = clampInteger(body?.adsLimit, 15, 1, 50);

    const warnings = [];
    const synced = [];
    let record = { ...competitor };

    if (includeAppStore && (record.appId || record.sourceUrl)) {
      try {
        const snapshot = await fetchAppStoreSnapshot({
          url: record.sourceUrl,
          appId: record.appId,
          country: record.country || "US"
        });
        record = mergeAppStoreSnapshot(record, snapshot);
        synced.push("appstore");
        warnings.push(...(snapshot.warnings || []).map(warning => `App Store Tracker: ${warning}`));
      } catch (error) {
        warnings.push(`App Store Tracker: ${error instanceof Error ? error.message : "fetch failed"}`);
      }
    }

    if (includeMetaAds) {
      const ads = record.ads || {};
      try {
        const result = await fetchMetaAds({
          searchTerm: ads.metaSearchTerm || record.name,
          pageIds: ads.metaPageIds || "",
          country: record.country || "US",
          activeStatus: ads.activeStatus || "ACTIVE",
          mediaType: ads.mediaType || "ALL",
          publisherPlatforms: ads.publisherPlatforms || "facebook,instagram",
          limit: adsLimit,
          matchPageName: record.name
        });
        record = mergeMetaAdsSnapshot(record, result);
        synced.push(`meta-ads:${result.provider}`);
      } catch (error) {
        warnings.push(`Meta Ad Library: ${error instanceof Error ? error.message : "fetch failed"}`);
      }
    }

    if (!synced.length) {
      return Response.json(
        { ok: false, error: warnings[0] || "Nothing could be synced for this competitor.", warnings },
        { status: 502 }
      );
    }

    const saved = await upsertCompetitor(record);

    return Response.json({
      ok: true,
      competitor: saved,
      synced,
      warnings
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Competitor sync failed."
      },
      { status: 500 }
    );
  }
}

function mergeAppStoreSnapshot(competitor, snapshot = {}) {
  return {
    ...competitor,
    appId: snapshot.appId || competitor.appId,
    sourceUrl: competitor.sourceUrl || snapshot.sourceUrl || snapshot.trackerUrl,
    trackerUrl: snapshot.trackerUrl || competitor.trackerUrl,
    appStoreUrl: snapshot.appStoreUrl || competitor.appStoreUrl,
    name: snapshot.name || competitor.name,
    developer: snapshot.developer || competitor.developer,
    developerId: snapshot.developerId || competitor.developerId,
    iconUrl: snapshot.iconUrl || competitor.iconUrl,
    category: snapshot.category || competitor.category,
    categoryId: snapshot.categoryId || competitor.categoryId,
    genres: snapshot.genres?.length ? snapshot.genres : competitor.genres,
    formattedPrice: snapshot.formattedPrice || competitor.formattedPrice,
    minimumOsVersion: snapshot.minimumOsVersion || competitor.minimumOsVersion,
    contentRating: snapshot.contentRating || competitor.contentRating,
    fileSizeBytes: snapshot.fileSizeBytes || competitor.fileSizeBytes,
    releaseDate: snapshot.releaseDate || competitor.releaseDate,
    currentVersionReleaseDate: snapshot.currentVersionReleaseDate || competitor.currentVersionReleaseDate,
    releaseNotes: snapshot.releaseNotes || competitor.releaseNotes,
    screenshots: snapshot.screenshots?.length ? snapshot.screenshots : competitor.screenshots,
    metrics: {
      ...(competitor.metrics || {}),
      ...(snapshot.metrics || {})
    },
    topCountries: snapshot.topCountries?.length ? snapshot.topCountries : competitor.topCountries,
    fetchedAt: snapshot.fetchedAt || competitor.fetchedAt,
    warnings: snapshot.warnings || []
  };
}

function mergeMetaAdsSnapshot(competitor, data = {}) {
  const items = Array.isArray(data.ads) ? data.ads : [];
  const count = Number.isFinite(Number(data.summary?.activeCount)) ? Number(data.summary.activeCount) : items.length;
  const marketing = { ...(competitor.marketing || {}) };
  if (count > 0 && marketing.paidAds !== "Strong channel") {
    marketing.paidAds = "Confirmed active";
  } else if (count === 0 && ["Unknown", "Needs review", "", undefined].includes(marketing.paidAds)) {
    marketing.paidAds = "No evidence";
  }
  marketing.evidenceUrls = mergeLines(
    marketing.evidenceUrls,
    items.slice(0, 6).map(item => item.snapshotUrl).filter(Boolean)
  );

  return {
    ...competitor,
    ads: {
      ...(competitor.ads || {}),
      provider: data.provider || "apify",
      actorId: data.actorId || "",
      fetchedAt: data.fetchedAt || new Date().toISOString(),
      country: data.country || competitor.country,
      count,
      items,
      summary: data.summary || {},
      warnings: data.warnings || []
    },
    marketing
  };
}

function mergeLines(existing, additions) {
  const current = String(existing || "")
    .split(/\n+/)
    .map(line => line.trim())
    .filter(Boolean);
  const merged = [...current];
  for (const addition of additions) {
    if (!merged.includes(addition)) merged.push(addition);
  }
  return merged.slice(0, 12).join("\n");
}

function clampInteger(value, fallback, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, Math.round(number)));
}
