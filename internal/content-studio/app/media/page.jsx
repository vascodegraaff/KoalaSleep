"use client";

import { useCallback, useEffect, useId, useMemo, useRef, useState } from "react";

const LIBRARIES = [
  { key: "meta", label: "Meta Ad Library" },
  { key: "social", label: "IG / TikTok Library" }
];

const SOCIAL_CHANNELS = [
  { key: "", label: "All social" },
  { key: "instagram", label: "Instagram" },
  { key: "tiktok", label: "TikTok" }
];

const SORTS = [
  ["winners", "Winners first"],
  ["recent", "Newest first"],
  ["views", "Most views"],
  ["likes", "Most likes"],
  ["engagement", "Top engagement"],
  ["running", "Longest running ads"]
];

const CHANNEL_LABELS = { "meta-ad": "Meta ad", instagram: "Instagram", tiktok: "TikTok" };
const MAX_SYNC_TARGETS = 20;
const MAX_SYNC_ITEMS = 100;

export default function MediaLibraryPage() {
  const [items, setItems] = useState([]);
  const [total, setTotal] = useState(0);
  const [stats, setStats] = useState(null);
  const [loading, setLoading] = useState(true);
  const [library, setLibrary] = useState("meta");
  const [channel, setChannel] = useState("");
  const [trendingOnly, setTrendingOnly] = useState(false);
  const [competitorId, setCompetitorId] = useState("");
  const [sort, setSort] = useState("winners");
  const [winnersOnly, setWinnersOnly] = useState(false);
  const [q, setQ] = useState("");
  const [debouncedQ, setDebouncedQ] = useState("");
  const [selected, setSelected] = useState(null);
  const [competitors, setCompetitors] = useState([]);
  const [savedIdeaIds, setSavedIdeaIds] = useState(() => new Set());
  const [syncOpen, setSyncOpen] = useState(false);
  const [syncMode, setSyncMode] = useState("competitors");
  const [syncTarget, setSyncTarget] = useState("sources");
  const [syncChannels, setSyncChannels] = useState({ metaAds: true, instagram: true, tiktok: true });
  const [trendQueries, setTrendQueries] = useState("");
  const [trendPlatforms, setTrendPlatforms] = useState({ instagram: true, tiktok: true });
  const [syncLimit, setSyncLimit] = useState(20);
  const [syncing, setSyncing] = useState(false);
  const [syncResults, setSyncResults] = useState([]);
  const [syncSummary, setSyncSummary] = useState("");
  const [syncStartedAt, setSyncStartedAt] = useState(null);
  const [syncNow, setSyncNow] = useState(Date.now());
  const [syncJob, setSyncJob] = useState(null);
  const [toast, setToast] = useState("");

  useEffect(() => {
    const timer = setTimeout(() => setDebouncedQ(q), 300);
    return () => clearTimeout(timer);
  }, [q]);

  const loadList = useCallback(async () => {
    setLoading(true);
    try {
      const params = new URLSearchParams({ library, sort, limit: "150" });
      if (library === "social" && channel) params.set("channel", channel);
      if (library === "social" && trendingOnly) params.set("trending", "1");
      if (competitorId) params.set("competitorId", competitorId);
      if (debouncedQ.trim()) params.set("q", debouncedQ.trim());
      if (library === "meta" && winnersOnly) params.set("winners", "1");
      const response = await fetch(`/api/media-library?${params}`);
      const data = await response.json();
      if (data.ok) {
        setItems(data.items || []);
        setTotal(data.total || 0);
        setStats(data.stats || null);
      } else {
        setToast(data.error || "Media library load failed.");
      }
    } catch {
      setToast("Media library load failed.");
    } finally {
      setLoading(false);
    }
  }, [channel, competitorId, debouncedQ, library, sort, trendingOnly, winnersOnly]);

  useEffect(() => {
    loadList();
  }, [loadList]);

  useEffect(() => {
    fetch("/api/competitors")
      .then(response => response.json())
      .then(data => {
        const list = (data.competitors || []).map(entry => ({
          id: entry.id,
          appId: entry.appId,
          name: entry.name,
          iconUrl: entry.iconUrl || entry.appIconUrl || "",
          hasInstagram: Boolean(entry.social?.instagramUrl),
          hasTiktok: Boolean(entry.social?.tiktokUrl)
        }));
        setCompetitors(list);
      })
      .catch(() => {});
  }, []);

  // Which library items already live in the swipe file: ideas promoted from
  // discovered content carry their source_content_id.
  useEffect(() => {
    fetch("/api/ideas")
      .then(response => response.json())
      .then(data => {
        if (!data.ok) return;
        const ids = (data.ideas || [])
          .map(idea => idea.sourceContentId || idea.source_content_id)
          .filter(Boolean);
        setSavedIdeaIds(new Set(ids));
      })
      .catch(() => {});
  }, []);

  useEffect(() => {
    if (!toast) return undefined;
    const timer = setTimeout(() => setToast(""), 4200);
    return () => clearTimeout(timer);
  }, [toast]);

  useEffect(() => {
    if (!syncing) return undefined;
    const timer = setInterval(() => setSyncNow(Date.now()), 1000);
    return () => clearInterval(timer);
  }, [syncing]);

  const applySyncJob = useCallback((job, { showToast = false } = {}) => {
    if (!job) return;
    setSyncJob(job);
    setSyncing(job.status === "running");
    setSyncStartedAt(job.startedAt ? new Date(job.startedAt).getTime() : null);
    setSyncResults(job.results || []);
    if (job.status === "running") {
      setSyncSummary("");
      return;
    }
    if (job.status === "complete") {
      setSyncSummary(syncResultSummary(job.results || []));
      if (showToast) setToast("Sync complete. Library refreshed.");
      loadList();
      return;
    }
    if (job.status === "failed") {
      setSyncSummary(job.error || "Sync failed.");
      if (showToast) setToast(job.error || "Sync failed.");
    }
  }, [loadList]);

  useEffect(() => {
    fetch("/api/media-library?syncJob=latest")
      .then(response => response.json())
      .then(data => {
        if (data.ok && data.job) {
          applySyncJob(data.job);
          if (data.job.status === "running") setSyncOpen(true);
        }
      })
      .catch(() => {});
  }, [applySyncJob]);

  useEffect(() => {
    if (!syncJob?.id || syncJob.status !== "running") return undefined;
    const timer = setInterval(() => {
      fetch(`/api/media-library?syncJob=${encodeURIComponent(syncJob.id)}`)
        .then(response => response.json())
        .then(data => {
          if (data.ok && data.job) applySyncJob(data.job, { showToast: data.job.status !== "running" });
        })
        .catch(() => {});
    }, 2000);
    return () => clearInterval(timer);
  }, [applySyncJob, syncJob?.id, syncJob?.status]);

  useEffect(() => {
    const onKey = event => {
      if (event.key === "Escape") setSelected(null);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  const runSync = async () => {
    setSyncing(true);
    setSyncResults([]);
    setSyncSummary("");
    setSyncStartedAt(Date.now());
    try {
      const payload =
        syncMode === "trending"
          ? {
              action: "sync-trending",
              queries: trendQueries.split(",").map(value => value.trim()).filter(Boolean).slice(0, 3),
              platforms: trendPlatforms,
              limit: syncLimit
            }
          : {
              action: "sync",
              competitorIds: syncTarget === "sources" ? [] : [syncTarget],
              channels: syncChannels,
              limit: syncLimit
            };
      const response = await fetch("/api/media-library", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload)
      });
      const data = await response.json();
      if (data.ok) {
        applySyncJob(data.job, { showToast: false });
        setToast(data.job?.status === "running" ? "Sync started. Progress will update here." : "Sync complete.");
      } else {
        setSyncing(false);
        setSyncStartedAt(null);
        setSyncSummary(data.error || "Sync failed.");
        setToast(data.error || "Sync failed.");
      }
    } catch {
      setSyncing(false);
      setSyncStartedAt(null);
      setSyncSummary("Sync failed. Check the server log for the route error.");
      setToast("Sync failed.");
    }
  };

  const runReindex = async () => {
    try {
      const response = await fetch("/api/media-library", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "reindex" })
      });
      const data = await response.json();
      setToast(data.ok ? `Reindexed ${data.indexed} items from competitor records.` : data.error || "Reindex failed.");
      if (data.ok) loadList();
    } catch {
      setToast("Reindex failed.");
    }
  };

  const saveToSwipe = async item => {
    try {
      const response = await fetch("/api/ideas", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "createFromSourceContent", sourceContentId: item.id })
      });
      const data = await response.json();
      if (data.ok) {
        setSavedIdeaIds(current => new Set(current).add(item.id));
        setToast(data.existing ? "Already in swipe file" : "Saved to swipe file → /ideas");
      } else {
        setToast(data.error || "Save to swipe file failed.");
      }
    } catch {
      setToast("Save to swipe file failed.");
    }
  };

  const copyText = async (text, label) => {
    try {
      await navigator.clipboard.writeText(text);
      setToast(`${label} copied.`);
    } catch {
      setToast("Copy failed.");
    }
  };

  const competitorOptions = useMemo(() => {
    const withContent = new Map((stats?.competitors || []).map(entry => [entry.id, entry.count]));
    return competitors
      .slice()
      .sort((a, b) => (withContent.get(b.id) || 0) - (withContent.get(a.id) || 0) || a.name.localeCompare(b.name));
  }, [competitors, stats]);
  const filterCompetitorOptions = useMemo(() => {
    const profilesById = new Map(competitors.flatMap(entry => [[entry.id, entry], ...(entry.appId ? [[entry.appId, entry]] : [])]));
    return [
      {
        id: "",
        name: loading && !stats ? "Loading competitors…" : "All competitors",
        count: stats?.total,
        allSources: true
      },
      ...(stats?.competitors || []).map(entry => ({
        id: entry.id,
        name: entry.name,
        count: entry.count,
        iconUrl: profilesById.get(entry.id)?.iconUrl || ""
      }))
    ];
  }, [competitors, loading, stats]);

  const activeLibraryLabel = library === "meta" ? "Meta Ad Library" : "Instagram and TikTok";
  const metaCount = stats?.channels["meta-ad"] || 0;
  const socialCount = (stats?.channels.instagram || 0) + (stats?.channels.tiktok || 0);
  const selectedChannelLabels = [
    syncChannels.metaAds ? "Meta ads" : "",
    syncChannels.instagram ? "Instagram" : "",
    syncChannels.tiktok ? "TikTok" : ""
  ].filter(Boolean);
  const syncTargetCount =
    syncTarget === "sources"
      ? Math.min(MAX_SYNC_TARGETS, competitors.filter(entry => entry.hasInstagram || entry.hasTiktok).length)
      : 1;
  const trendQueryList = trendQueries.split(",").map(value => value.trim()).filter(Boolean).slice(0, 3);
  const trendPlatformLabels = [
    trendPlatforms.instagram ? "Instagram" : "",
    trendPlatforms.tiktok ? "TikTok" : ""
  ].filter(Boolean);
  const trendingMode = syncMode === "trending";
  const idleSyncChannels = trendingMode ? trendPlatformLabels : selectedChannelLabels;
  const idleSyncTarget = trendingMode
    ? trendQueryList.length
      ? `${trendQueryList.length} trending quer${trendQueryList.length === 1 ? "y" : "ies"}`
      : "No trending queries yet"
    : `${syncTargetCount || 0} target${syncTargetCount === 1 ? "" : "s"}`;
  const activeSyncChannels = syncing && syncJob?.request?.channels?.length ? syncJob.request.channels : idleSyncChannels;
  const activeSyncTarget = syncing && syncJob?.request?.target ? syncJob.request.target : idleSyncTarget;
  const activeSyncLimit = syncing && syncJob?.request?.limit ? syncJob.request.limit : syncLimit;
  const syncCompleted = syncing ? Number(syncJob?.progress?.completed || syncResults.length || 0) : syncResults.length;
  const syncTotal = syncing
    ? Number(syncJob?.progress?.total || (trendingMode ? trendQueryList.length : syncTargetCount) || 0)
    : syncResults.length;
  const syncActiveNames = syncing && Array.isArray(syncJob?.progress?.active) ? syncJob.progress.active : [];
  const syncProgressPercent = syncTotal ? Math.min(100, Math.round((syncCompleted / syncTotal) * 100)) : 0;
  const syncStatusText = syncing
    ? syncActiveNames.length
      ? `Fetching ${formatNameList(syncActiveNames)}. You can close this panel while it continues.`
      : "Preparing sources and starting the first scrape…"
    : syncSummary || (trendingMode ? "Ready to search trending posts by keyword." : "Ready to fetch fresh competitor creatives.");
  const canRunSync = trendingMode
    ? trendQueryList.length > 0 && trendPlatformLabels.length > 0
    : selectedChannelLabels.length > 0 && syncTargetCount > 0;
  const selectLibrary = key => {
    setLibrary(key);
    setChannel("");
    setTrendingOnly(false);
    setWinnersOnly(false);
    setSort(key === "meta" ? "winners" : "recent");
  };

  return (
    <main className="mediaShell">
      <header className="mediaHead">
        <div>
          <h1>Media library</h1>
          <p className="mediaSub">
            Browse competitor creatives by source. Meta ads use run length as the paid-performance signal; Instagram and
            TikTok keep each channel's organic metrics separate.
          </p>
        </div>
        <div className="mediaHeadActions">
          <button className="btnGhost" onClick={runReindex} title="Re-extract from stored competitor records">
            Reindex
          </button>
          <button className="btnPrimary" onClick={() => setSyncOpen(open => !open)}>
            {syncOpen ? "Close sync" : "Sync fresh content"}
          </button>
        </div>
      </header>

      {syncOpen ? (
        <section className="syncPanel">
          <div className={`syncStatus${syncing ? " running" : syncSummary ? " done" : ""}`} aria-live="polite">
            <div className="syncStatusMain">
              <div className="syncStatusHeading">
                {syncing ? <span className="syncSpinner" aria-hidden="true" /> : syncSummary ? <span className="syncDoneIcon">✓</span> : null}
                <strong>{syncing ? "Sync in progress" : syncSummary ? "Last sync complete" : "Sync setup"}</strong>
                {syncing && syncTotal ? <span className="syncCount">{syncCompleted} / {syncTotal} targets</span> : null}
              </div>
              <span>{syncStatusText}</span>
              {syncing ? (
                <div className={`syncProgress${syncTotal ? "" : " indeterminate"}`} aria-label={`${syncProgressPercent}% complete`}>
                  <span style={syncTotal ? { width: `${syncProgressPercent}%` } : undefined} />
                </div>
              ) : null}
            </div>
            <div className="syncStatusAside">
              {syncing && syncStartedAt ? <strong>{formatElapsed(syncNow - syncStartedAt)}</strong> : null}
              {syncing ? <span className="syncPulse">Live</span> : stats?.latestSeenAt ? <span>Last fetch {formatDate(stats.latestSeenAt)}</span> : null}
            </div>
          </div>

          <div className="syncModes" role="group" aria-label="Sync mode">
            {[
              ["competitors", "Competitors"],
              ["trending", "Trending"]
            ].map(([key, label]) => (
              <button
                key={key}
                className={`syncModeBtn${syncMode === key ? " active" : ""}`}
                onClick={() => setSyncMode(key)}
                disabled={syncing}
              >
                {label}
              </button>
            ))}
          </div>

          <div className="syncControls">
            {trendingMode ? (
              <>
                <label className="syncField">
                  <span>Search queries (comma-separated, max 3)</span>
                  <input
                    type="text"
                    placeholder="sleep hacks, bedtime routine"
                    value={trendQueries}
                    onChange={event => setTrendQueries(event.target.value)}
                    disabled={syncing}
                  />
                </label>
                <fieldset className="syncChannels" disabled={syncing}>
                  <legend>Platforms</legend>
                  {[
                    ["instagram", "Instagram"],
                    ["tiktok", "TikTok"]
                  ].map(([key, label]) => (
                    <label key={key} className="syncCheck">
                      <input
                        type="checkbox"
                        checked={trendPlatforms[key]}
                        onChange={event => setTrendPlatforms(current => ({ ...current, [key]: event.target.checked }))}
                      />
                      <span className="syncBox" aria-hidden="true" />
                      <span>{label}</span>
                    </label>
                  ))}
                </fieldset>
              </>
            ) : (
              <>
                <div className="syncField">
                  <span>Target</span>
                  <SyncTargetPicker
                    value={syncTarget}
                    options={competitorOptions}
                    onChange={setSyncTarget}
                    disabled={syncing}
                    maxTargets={MAX_SYNC_TARGETS}
                  />
                </div>
                <fieldset className="syncChannels" disabled={syncing}>
                  <legend>Channels</legend>
                  {[
                    ["metaAds", "Meta ads"],
                    ["instagram", "Instagram"],
                    ["tiktok", "TikTok"]
                  ].map(([key, label]) => (
                    <label key={key} className="syncCheck">
                      <input
                        type="checkbox"
                        checked={syncChannels[key]}
                        onChange={event => setSyncChannels(current => ({ ...current, [key]: event.target.checked }))}
                      />
                      <span className="syncBox" aria-hidden="true" />
                      <span>{label}</span>
                    </label>
                  ))}
                </fieldset>
              </>
            )}
            <label className="syncField syncLimit">
              <span>Items / channel (max {MAX_SYNC_ITEMS})</span>
              <input
                type="number"
                min="1"
                max={MAX_SYNC_ITEMS}
                value={syncLimit}
                onChange={event => setSyncLimit(Math.min(MAX_SYNC_ITEMS, Number(event.target.value) || 20))}
                disabled={syncing}
              />
            </label>
            <button className="btnPrimary" onClick={runSync} disabled={syncing || !canRunSync}>
              {syncing ? "Syncing…" : "Run sync"}
            </button>
          </div>
          <div className="syncNotes">
            <span>{syncing ? activeSyncTarget : idleSyncTarget}</span>
            <span>{activeSyncChannels.length ? activeSyncChannels.join(" + ") : "No channels selected"}</span>
            <span>{activeSyncLimit} items per channel</span>
          </div>
          {syncResults.length > 0 ? (
            <ul className="syncResults">
              {syncResults.map(result => (
                <li key={result.id}>
                  <span className={`syncResultIcon${result.warnings.length ? " warn" : ""}`}>{result.warnings.length ? "!" : "✓"}</span>
                  <span>
                    <strong>{result.name}</strong>{" "}
                    {result.synced.length ? result.synced.join(" · ") : "nothing fetched"}
                    {result.warnings.length ? <span className="syncWarn"> — {result.warnings.join(" / ")}</span> : null}
                  </span>
                </li>
              ))}
            </ul>
          ) : null}
        </section>
      ) : null}

      <section className="mediaStats" aria-label="Library at a glance">
        {[
          ["Items", stats ? stats.total : "–"],
          ["Meta ads", stats ? stats.channels["meta-ad"] : "–"],
          ["Instagram", stats ? stats.channels.instagram : "–"],
          ["TikTok", stats ? stats.channels.tiktok : "–"],
          ["Proven winners", stats ? stats.winners?.total || 0 : "–"],
          ["Last fetch", stats?.latestSeenAt ? formatDate(stats.latestSeenAt) : "–"]
        ].map(([label, value]) => (
          <div key={label} className="mediaStat">
            <strong>{value}</strong>
            <span>{label}</span>
          </div>
        ))}
      </section>

      <section className="libraryTabs" aria-label="Discovery library">
        {LIBRARIES.map(entry => (
          <button
            key={entry.key}
            className={`libraryTab${library === entry.key ? " active" : ""}`}
            onClick={() => selectLibrary(entry.key)}
          >
            <span>{entry.label}</span>
            <strong>{entry.key === "meta" ? metaCount : socialCount}</strong>
          </button>
        ))}
      </section>

      <section className="mediaFilters">
        {library === "social" ? (
          <div className="channelPills">
            {SOCIAL_CHANNELS.map(entry => (
              <button
                key={entry.key || "social-all"}
                className={`channelPill${channel === entry.key ? " active" : ""}`}
                onClick={() => setChannel(entry.key)}
              >
                {entry.label}
                {stats ? (
                  <span className="pillCount">
                    {entry.key ? stats.channels[entry.key] : socialCount}
                  </span>
                ) : null}
              </button>
            ))}
            <button
              className={`channelPill trendPill${trendingOnly ? " active" : ""}`}
              onClick={() => setTrendingOnly(value => !value)}
              title="Show posts discovered via trending keyword searches"
            >
              Trending
              {stats ? <span className="pillCount">{stats.trending || 0}</span> : null}
            </button>
          </div>
        ) : (
          <button
            className={`winnerToggle${winnersOnly ? " active" : ""}`}
            onClick={() => setWinnersOnly(value => !value)}
            title="Show Meta ads that have run for at least 90 days"
          >
            Proven winners
            <span>{stats?.winners?.total || 0}</span>
          </button>
        )}
        <CompetitorFilterPicker
          value={competitorId}
          options={filterCompetitorOptions}
          onChange={setCompetitorId}
          disabled={loading && !stats}
          loading={loading && !stats}
        />
        <select value={sort} onChange={event => setSort(event.target.value)}>
          {SORTS.filter(([key]) => library === "meta" || key !== "winners").map(([key, label]) => (
            <option key={key} value={key}>
              {label}
            </option>
          ))}
        </select>
        <input
          className="mediaSearch"
          placeholder={`Search ${activeLibraryLabel.toLowerCase()} hooks, captions, competitors…`}
          value={q}
          onChange={event => setQ(event.target.value)}
        />
      </section>

      {library === "meta" ? (
        <p className="winnerHint">
          Ads running 90+ days are marked as proven winners. Use the competitor filter with Winners first to see each
          competitor's strongest paid creatives first.
        </p>
      ) : null}

      {loading && !items.length ? (
        <div className="mediaEmpty">Loading library…</div>
      ) : items.length ? (
        <section className="mediaGrid">
          {items.map(item => (
            <ContentCard
              key={item.id}
              item={item}
              onSelect={setSelected}
              saved={savedIdeaIds.has(item.id)}
              onSave={saveToSwipe}
            />
          ))}
        </section>
      ) : (
        <div className="mediaEmpty">
          <h2>No creatives here yet</h2>
          <p>
            The {activeLibraryLabel} view fills up from competitor fetches. Hit <strong>Sync fresh content</strong>{" "}
            above to pull fresh creatives, or fetch per-competitor from the Growth page — everything lands here
            automatically.
          </p>
        </div>
      )}

      {total > items.length ? (
        <p className="mediaFoot">
          Showing {items.length} of {total} — narrow with filters or search.
        </p>
      ) : null}

      {selected ? (
        <>
          <div className="detailScrim" onClick={() => setSelected(null)} />
          <aside className="detailPanel" aria-label="Creative detail">
            <header className="detailHead">
              <span className={`chPill ${selected.channel}`}>{CHANNEL_LABELS[selected.channel]}</span>
              <strong>{selected.competitorName}</strong>
              <button className="detailClose" onClick={() => setSelected(null)} aria-label="Close">
                ×
              </button>
            </header>
            <DetailMedia item={selected} />
            {selected.hook ? <h3 className="detailHook">“{selected.hook}”</h3> : null}
            {selected.caption && selected.caption !== selected.hook ? (
              <p className="detailCaption">{selected.caption}</p>
            ) : null}
            <dl className="detailMetrics">
              {detailMetricRows(selected).map(([label, value]) => (
                <div key={label}>
                  <dt>{label}</dt>
                  <dd>{value}</dd>
                </div>
              ))}
            </dl>
            {selected.extra?.hashtags?.length ? (
              <div className="detailTags">
                {selected.extra.hashtags.map(tag => (
                  <span key={tag}>#{tag}</span>
                ))}
              </div>
            ) : null}
            <div className="detailActions">
              <button
                className={savedIdeaIds.has(selected.id) ? "btnGhost swipeSavedBtn" : "btnPrimary"}
                onClick={() => saveToSwipe(selected)}
              >
                {savedIdeaIds.has(selected.id) ? "✓ In swipe file" : "Save to swipe file"}
              </button>
              {selected.url ? (
                <a className="btnPrimary" href={selected.url} target="_blank" rel="noreferrer">
                  Open original ↗
                </a>
              ) : null}
              {selected.hook ? (
                <button className="btnGhost" onClick={() => copyText(selected.hook, "Hook")}>
                  Copy hook
                </button>
              ) : null}
              {selected.caption ? (
                <button className="btnGhost" onClick={() => copyText(selected.caption, "Caption")}>
                  Copy caption
                </button>
              ) : null}
              <a className="btnGhost" href="/growth">
                Competitor profile →
              </a>
            </div>
          </aside>
        </>
      ) : null}

      {toast ? <div className="mediaToast">{toast}</div> : null}

      <style>{mediaCss}</style>
    </main>
  );
}

function CompetitorFilterPicker({ value, options, onChange, disabled, loading }) {
  return (
    <SyncTargetPicker
      value={value}
      options={[]}
      pickerOptions={options}
      onChange={onChange}
      disabled={disabled}
      loading={loading}
      ariaLabel="Filter by competitor"
      compact
    />
  );
}

function SyncTargetPicker({
  value,
  options = [],
  pickerOptions: providedOptions,
  onChange,
  disabled,
  loading = false,
  maxTargets,
  ariaLabel = "Sync target",
  compact = false
}) {
  const [open, setOpen] = useState(false);
  const [activeIndex, setActiveIndex] = useState(0);
  const rootRef = useRef(null);
  const buttonRef = useRef(null);
  const optionRefs = useRef([]);
  const listboxId = useId();
  const defaultOptions = useMemo(
    () => [
      {
        id: "sources",
        name: "All apps with social sources",
        detail: `Up to ${maxTargets} apps with Instagram or TikTok`,
        allSources: true
      },
      ...options.map(entry => ({
        ...entry,
        detail: [entry.hasInstagram ? "Instagram" : "", entry.hasTiktok ? "TikTok" : ""].filter(Boolean).join(" + ") || "Meta ads only"
      }))
    ],
    [maxTargets, options]
  );
  const pickerOptions = providedOptions || defaultOptions;
  const selectedIndex = Math.max(0, pickerOptions.findIndex(entry => entry.id === value));
  const selected = pickerOptions[selectedIndex];

  useEffect(() => {
    if (!open) return undefined;
    const handleOutsidePress = event => {
      if (!rootRef.current?.contains(event.target)) setOpen(false);
    };
    document.addEventListener("pointerdown", handleOutsidePress);
    return () => document.removeEventListener("pointerdown", handleOutsidePress);
  }, [open]);

  useEffect(() => {
    if (disabled) setOpen(false);
  }, [disabled]);

  useEffect(() => {
    if (open) optionRefs.current[activeIndex]?.focus();
  }, [activeIndex, open]);

  const openPicker = (index = selectedIndex) => {
    if (disabled) return;
    setActiveIndex(index);
    setOpen(true);
  };

  const closePicker = ({ restoreFocus = false } = {}) => {
    setOpen(false);
    if (restoreFocus) requestAnimationFrame(() => buttonRef.current?.focus());
  };

  const choose = entry => {
    onChange(entry.id);
    closePicker({ restoreFocus: true });
  };

  const moveActive = offset => {
    setActiveIndex(current => (current + offset + pickerOptions.length) % pickerOptions.length);
  };

  const handleButtonKeyDown = event => {
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      openPicker(selectedIndex);
      return;
    }
    if ((event.key === "Enter" || event.key === " ") && !open) {
      event.preventDefault();
      openPicker();
      return;
    }
    if (event.key === "Escape" && open) {
      event.preventDefault();
      closePicker();
    }
  };

  const handleOptionKeyDown = (event, entry) => {
    if (event.key === "ArrowDown") {
      event.preventDefault();
      moveActive(1);
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      moveActive(-1);
    } else if (event.key === "Home") {
      event.preventDefault();
      setActiveIndex(0);
    } else if (event.key === "End") {
      event.preventDefault();
      setActiveIndex(pickerOptions.length - 1);
    } else if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      choose(entry);
    } else if (event.key === "Escape") {
      event.preventDefault();
      closePicker({ restoreFocus: true });
    } else if (event.key === "Tab") {
      setOpen(false);
    }
  };

  return (
    <div className={`syncTargetPicker${open ? " open" : ""}${compact ? " compact" : ""}`} ref={rootRef}>
      <button
        ref={buttonRef}
        type="button"
        className="syncTargetTrigger"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listboxId : undefined}
        aria-label={`${ariaLabel}: ${selected.name}`}
        aria-busy={loading || undefined}
        disabled={disabled}
        onClick={() => (open ? closePicker() : openPicker())}
        onKeyDown={handleButtonKeyDown}
      >
        <SyncTargetIcon entry={selected} />
        <span className="syncTargetCopy">
          <strong>{selected.name}</strong>
          <small>{selected.detail}</small>
        </span>
        {selected.count !== null && selected.count !== undefined ? <span className="syncTargetItemCount">{selected.count}</span> : null}
        <span className="syncTargetChevron" aria-hidden="true" />
      </button>
      {open ? (
        <div className="syncTargetMenu" id={listboxId} role="listbox" aria-label={ariaLabel}>
          {pickerOptions.map((entry, index) => (
            <button
              key={entry.id}
              ref={element => { optionRefs.current[index] = element; }}
              type="button"
              role="option"
              aria-selected={entry.id === value}
              tabIndex={-1}
              className={`syncTargetOption${entry.id === value ? " selected" : ""}${index === activeIndex ? " active" : ""}`}
              onClick={() => choose(entry)}
              onFocus={() => setActiveIndex(index)}
              onMouseMove={() => setActiveIndex(index)}
              onKeyDown={event => handleOptionKeyDown(event, entry)}
            >
              <SyncTargetIcon entry={entry} />
              <span className="syncTargetCopy">
                <strong>{entry.name}</strong>
                <small>{entry.detail}</small>
              </span>
              {entry.count !== null && entry.count !== undefined ? <span className="syncTargetItemCount">{entry.count}</span> : null}
              {entry.id === value ? <span className="syncTargetCheck" aria-hidden="true">✓</span> : null}
            </button>
          ))}
        </div>
      ) : null}
    </div>
  );
}

function SyncTargetIcon({ entry }) {
  const [failedUrl, setFailedUrl] = useState("");

  if (entry.allSources) {
    return (
      <span className="syncTargetAllIcon" aria-hidden="true">
        <i /><i /><i /><i />
      </span>
    );
  }
  if (entry.iconUrl && entry.iconUrl !== failedUrl) {
    return <img className="syncTargetIcon" src={entry.iconUrl} alt="" referrerPolicy="no-referrer" onError={() => setFailedUrl(entry.iconUrl)} />;
  }
  return <span className="syncTargetIcon fallback" aria-hidden="true">{appInitials(entry.name)}</span>;
}

function ContentCard({ item, onSelect, saved, onSave }) {
  const [thumbFailed, setThumbFailed] = useState(false);
  const hasImage = !thumbFailed && (item.thumbFile || item.thumbnailUrl);
  const hasMedia = hasImage || (!thumbFailed && item.videoUrl);
  const showWinner = item.channel === "meta-ad" && item.provenWinner;

  return (
    <button className="card" onClick={() => onSelect(item)}>
      {/* The card itself is a button, so the swipe action is a clickable span. */}
      <span
        className={`swipeBtn${saved ? " saved" : ""}`}
        role="button"
        tabIndex={0}
        title={saved ? "Already in swipe file" : "Save to swipe file"}
        onClick={event => {
          event.stopPropagation();
          if (!saved) onSave(item);
        }}
        onKeyDown={event => {
          if (event.key === "Enter" || event.key === " ") {
            event.preventDefault();
            event.stopPropagation();
            if (!saved) onSave(item);
          }
        }}
      >
        {saved ? "✓ Saved" : "+ Swipe"}
      </span>
      {hasMedia ? (
        <div className="thumbWrap">
          {hasImage ? (
            <img
              src={`/api/media-library/${encodeURIComponent(item.id)}/thumb`}
              alt=""
              loading="lazy"
              onError={() => setThumbFailed(true)}
            />
          ) : (
            <video src={item.videoUrl} muted playsInline preload="metadata" onError={() => setThumbFailed(true)} />
          )}
          <span className={`chPill onMedia ${item.channel}`}>{CHANNEL_LABELS[item.channel]}</span>
          {showWinner ? <span className="winnerBadge onMedia">Proven winner</span> : null}
          {item.videoUrl ? (
            <span className="playBadge" aria-hidden="true">
              ▶
            </span>
          ) : null}
        </div>
      ) : (
        <div className={`textTile ${item.channel}`}>
          <div className="tileBadges">
            <span className={`chPill ${item.channel}`}>{CHANNEL_LABELS[item.channel]}</span>
            {showWinner ? <span className="winnerBadge">Proven winner</span> : null}
          </div>
          <p>{item.hook || item.caption || item.extra?.pageName || "Untitled creative"}</p>
        </div>
      )}
      <div className="cardBody">
        <div className="cardMetaRow">
          <span className="cardCompetitor">{item.competitorName}</span>
          <span>{formatDate(item.postedAt || item.startAt)}</span>
        </div>
        {hasMedia && (item.hook || item.caption) ? <p className="cardHook">{item.hook || item.caption}</p> : null}
        <div className="cardMetrics">{metricsLine(item)}</div>
      </div>
    </button>
  );
}

function DetailMedia({ item }) {
  const [videoFailed, setVideoFailed] = useState(false);
  const [thumbFailed, setThumbFailed] = useState(false);
  const thumbSrc = `/api/media-library/${encodeURIComponent(item.id)}/thumb`;
  const hasThumb = (item.thumbFile || item.thumbnailUrl) && !thumbFailed;

  if (item.videoUrl && !videoFailed) {
    return (
      <video
        className="detailMedia"
        src={item.videoUrl}
        poster={hasThumb ? thumbSrc : undefined}
        controls
        playsInline
        preload="metadata"
        onError={() => setVideoFailed(true)}
      />
    );
  }
  if (hasThumb) {
    return <img className="detailMedia" src={thumbSrc} alt="" onError={() => setThumbFailed(true)} />;
  }
  return null;
}

function metricsLine(item) {
  if (item.channel === "meta-ad") {
    const parts = [];
    if (item.provenWinner) parts.push("Proven winner");
    if (item.daysActive) parts.push(`Active ${item.daysActive}d`);
    const platforms = item.extra?.platforms || [];
    if (platforms.length) {
      const shown = platforms.slice(0, 2).map(platformShort).join(" · ");
      parts.push(platforms.length > 2 ? `${shown} +${platforms.length - 2}` : shown);
    }
    return parts.length ? parts.join(" · ") : "Run data unavailable";
  }
  const parts = [];
  if (item.views !== null && item.views !== undefined) parts.push(`${formatCompact(item.views)} views`);
  if (item.likes !== null && item.likes !== undefined) parts.push(`${formatCompact(item.likes)} likes`);
  if (item.comments !== null && item.comments !== undefined) parts.push(`${formatCompact(item.comments)} comments`);
  return parts.length ? parts.join(" · ") : "No metrics captured";
}

function detailMetricRows(item) {
  if (item.channel === "meta-ad") {
    return [
      ["Signal", item.provenWinner ? "Proven winner" : item.daysActive ? "Testing" : "–"],
      ["Page", item.extra?.pageName || "–"],
      ["Started", formatDate(item.startAt, true)],
      ["Last seen running", item.stopAt ? formatDate(item.stopAt, true) : "Still active"],
      ["Days active", item.daysActive ? `${item.daysActive}` : "–"],
      ["Placements", (item.extra?.platforms || []).map(platformShort).join(", ") || "–"]
    ];
  }
  return [
    ["Creator", item.extra?.ownerUsername ? `@${item.extra.ownerUsername}` : "–"],
    ["Posted", formatDate(item.postedAt, true)],
    ["Format", item.format || "–"],
    ["Views", item.views === null || item.views === undefined ? "–" : formatCompact(item.views)],
    ["Likes", item.likes === null || item.likes === undefined ? "–" : formatCompact(item.likes)],
    ["Comments", item.comments === null || item.comments === undefined ? "–" : formatCompact(item.comments)],
    ["Shares", item.shares === null || item.shares === undefined ? "–" : formatCompact(item.shares)]
  ];
}

function platformShort(value) {
  const map = {
    facebook: "FB",
    instagram: "IG",
    audience_network: "AN",
    messenger: "MSG",
    threads: "TH"
  };
  return map[value] || value;
}

function formatCompact(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) return "–";
  if (number >= 1e6) return `${(number / 1e6).toFixed(number >= 1e7 ? 0 : 1)}m`;
  if (number >= 1e3) return `${(number / 1e3).toFixed(number >= 1e4 ? 0 : 1)}k`;
  return String(number);
}

function formatDate(value, long = false) {
  if (!value) return "–";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "–";
  const sameYear = date.getFullYear() === new Date().getFullYear();
  return date.toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    ...(long || !sameYear ? { year: "numeric" } : {})
  });
}

function formatElapsed(ms) {
  const seconds = Math.max(0, Math.floor(ms / 1000));
  const minutes = Math.floor(seconds / 60);
  const remainder = seconds % 60;
  return minutes ? `${minutes}m ${String(remainder).padStart(2, "0")}s` : `${remainder}s`;
}

function formatNameList(names) {
  const visible = names.filter(Boolean).slice(0, 3);
  if (!visible.length) return "sources";
  if (visible.length === 1) return visible[0];
  if (visible.length === 2) return `${visible[0]} and ${visible[1]}`;
  return `${visible[0]}, ${visible[1]}, and ${visible[2]}`;
}

function appInitials(name) {
  return String(name || "App")
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(part => part[0]?.toUpperCase())
    .join("") || "A";
}

function syncResultSummary(results) {
  const synced = results.reduce((sum, result) => sum + (result.synced?.length || 0), 0);
  const warnings = results.reduce((sum, result) => sum + (result.warnings?.length || 0), 0);
  const empty = results.filter(result => !(result.synced?.length)).length;
  if (!results.length) return "Sync finished, but no targets were returned.";
  return [
    `${results.length} target${results.length === 1 ? "" : "s"} checked`,
    `${synced} channel update${synced === 1 ? "" : "s"}`,
    warnings ? `${warnings} warning${warnings === 1 ? "" : "s"}` : "",
    empty ? `${empty} with no new fetch` : ""
  ]
    .filter(Boolean)
    .join(" · ");
}

const mediaCss = `
.mediaShell { width: min(1280px, calc(100% - 48px)); margin: 0 auto; padding: 36px 0 90px; }
.mediaHead { display: flex; justify-content: space-between; align-items: flex-end; gap: 18px; margin-bottom: 22px; flex-wrap: wrap; }
.mediaHead h1 { font-size: clamp(26px, 3.4vw, 34px); letter-spacing: -0.02em; }
.mediaSub { margin-top: 7px; color: var(--muted); font-size: 14px; line-height: 1.55; max-width: 560px; }
.mediaHeadActions { display: flex; gap: 9px; }

.btnPrimary { padding: 9px 15px; border: 1px solid var(--ink); border-radius: 9px; background: var(--ink); color: #fff; font-size: 13px; font-weight: 600; text-decoration: none; }
.btnPrimary:hover { background: #2a2c33; }
.btnPrimary:disabled { opacity: 0.55; cursor: default; }
.btnGhost { padding: 9px 14px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); color: var(--ink); font-size: 13px; font-weight: 600; text-decoration: none; }
.btnGhost:hover { border-color: var(--ink); }

.syncPanel { border: 1px solid var(--line); border-radius: 12px; background: var(--surface); padding: 14px; margin-bottom: 22px; display: grid; gap: 12px; box-shadow: 0 1px 0 rgba(19,20,23,0.03); }
.syncStatus { display: flex; justify-content: space-between; align-items: center; gap: 18px; padding: 12px 14px; border: 1px solid var(--line); border-radius: 10px; background: var(--surface-soft); color: var(--muted); font-size: 12px; }
.syncStatusMain { flex: 1; min-width: 0; display: grid; gap: 5px; }
.syncStatusHeading { display: flex; align-items: center; gap: 7px; }
.syncStatus strong { color: var(--ink); font-size: 12.5px; }
.syncStatus span { line-height: 1.35; }
.syncStatus.running { border-color: #93b7ff; background: #f2f7ff; color: #395a88; }
.syncStatus.done { border-color: #b8d8c1; background: #f2faf4; color: #3f6d4b; }
.syncStatusAside { display: flex; align-items: center; gap: 9px; flex: 0 0 auto; }
.syncStatusAside > strong { font-family: var(--font-mono); font-size: 12px; font-weight: 550; color: #395a88; }
.syncSpinner { width: 14px; height: 14px; flex: 0 0 14px; border: 2px solid #bad0f7; border-top-color: #0f6fff; border-radius: 999px; animation: syncSpin 750ms linear infinite; }
.syncDoneIcon { width: 17px; height: 17px; display: grid; place-items: center; border-radius: 999px; background: #3f8a55; color: #fff; font-size: 10px; font-weight: 800; }
.syncCount { margin-left: 3px; padding: 2px 7px; border-radius: 999px; background: rgba(15, 111, 255, 0.1); color: #255d9b; font-family: var(--font-mono); font-size: 10.5px; }
.syncProgress { position: relative; height: 5px; margin-top: 3px; overflow: hidden; border-radius: 999px; background: #dbe7f8; }
.syncProgress > span { display: block; width: 0; height: 100%; border-radius: inherit; background: #0f6fff; transition: width 280ms ease; }
.syncProgress.indeterminate > span { position: absolute; width: 34%; animation: syncIndeterminate 1.15s ease-in-out infinite; }
.syncPulse { padding: 4px 8px; border-radius: 999px; background: #0f6fff; color: #fff; font-family: var(--font-mono); font-size: 10.5px; text-transform: uppercase; }
@keyframes syncSpin { to { transform: rotate(360deg); } }
@keyframes syncIndeterminate { from { left: -35%; } to { left: 105%; } }
.syncControls { display: grid; grid-template-columns: minmax(260px, 1.6fr) minmax(270px, 1.05fr) 132px auto; gap: 12px; align-items: end; }
.syncField { display: grid; gap: 5px; font-size: 12px; color: var(--muted); font-weight: 600; }
.syncField select, .syncField input { width: 100%; padding: 8px 10px; border: 1px solid var(--line-strong); border-radius: 8px; background: var(--surface); font-size: 13px; min-height: 38px; }
.syncTargetPicker { position: relative; min-width: 0; }
.syncTargetTrigger, .syncTargetOption { width: 100%; display: flex; align-items: center; gap: 10px; border: 0; background: transparent; color: var(--ink); text-align: left; }
.syncTargetTrigger { min-height: 48px; padding: 7px 10px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); transition: border-color 120ms ease, box-shadow 120ms ease; }
.syncTargetTrigger:hover:not(:disabled), .syncTargetPicker.open .syncTargetTrigger { border-color: var(--ink); }
.syncTargetTrigger:focus-visible { outline: 2px solid rgba(15, 111, 255, 0.28); outline-offset: 2px; border-color: #0f6fff; }
.syncTargetTrigger:disabled { opacity: 0.62; cursor: not-allowed; }
.syncTargetIcon, .syncTargetAllIcon { width: 32px; height: 32px; flex: 0 0 32px; border: 1px solid var(--line); border-radius: 8px; background: var(--surface-soft); }
.syncTargetIcon { display: block; object-fit: cover; }
.syncTargetIcon.fallback { display: grid; place-items: center; background: #ecebe7; color: #595b62; font-family: var(--font-mono); font-size: 10.5px; font-weight: 700; letter-spacing: -0.02em; }
.syncTargetAllIcon { display: grid; grid-template-columns: repeat(2, 6px); grid-auto-rows: 6px; place-content: center; gap: 3px; background: var(--ink); border-color: var(--ink); }
.syncTargetAllIcon i { display: block; border-radius: 2px; background: #fff; opacity: 0.94; }
.syncTargetCopy { min-width: 0; display: grid; gap: 2px; flex: 1; }
.syncTargetCopy strong, .syncTargetCopy small { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.syncTargetCopy strong { color: var(--ink); font-size: 12.5px; font-weight: 680; }
.syncTargetCopy small { color: var(--muted); font-size: 10.5px; font-weight: 500; }
.syncTargetChevron { width: 8px; height: 8px; flex: 0 0 8px; margin: 0 3px 4px 4px; border-right: 1.5px solid currentColor; border-bottom: 1.5px solid currentColor; transform: rotate(45deg); color: var(--muted); transition: transform 120ms ease, margin 120ms ease; }
.syncTargetPicker.open .syncTargetChevron { margin-top: 5px; margin-bottom: 0; transform: rotate(225deg); }
.syncTargetMenu { position: absolute; top: calc(100% + 6px); left: 0; z-index: 35; width: 100%; max-height: min(340px, 52vh); overflow-y: auto; padding: 5px; border: 1px solid var(--line-strong); border-radius: 11px; background: var(--surface); box-shadow: 0 16px 34px rgba(19, 20, 23, 0.14); }
.syncTargetOption { min-height: 48px; padding: 7px 8px; border-radius: 7px; cursor: pointer; }
.syncTargetOption.active { background: var(--surface-soft); }
.syncTargetOption.selected .syncTargetCopy strong { font-weight: 750; }
.syncTargetOption:focus { outline: none; }
.syncTargetOption:focus-visible { box-shadow: inset 0 0 0 2px rgba(15, 111, 255, 0.36); }
.syncTargetCheck { width: 19px; height: 19px; flex: 0 0 19px; display: grid; place-items: center; border-radius: 999px; background: var(--ink); color: #fff; font-size: 10px; font-weight: 800; }
.syncTargetItemCount { flex: 0 0 auto; min-width: 24px; padding: 3px 6px; border-radius: 999px; background: var(--surface-soft); color: var(--muted); font-family: var(--font-mono); font-size: 10.5px; font-weight: 550; text-align: center; }
.syncTargetPicker.compact { flex: 0 1 250px; width: 250px; min-width: 190px; }
.syncTargetPicker.compact .syncTargetTrigger { min-height: 38px; padding: 5px 8px; }
.syncTargetPicker.compact .syncTargetIcon, .syncTargetPicker.compact .syncTargetAllIcon { width: 27px; height: 27px; flex-basis: 27px; border-radius: 7px; }
.syncTargetPicker.compact .syncTargetCopy small { display: none; }
.syncTargetPicker.compact .syncTargetMenu { width: max(100%, 270px); }
.syncTargetPicker.compact .syncTargetOption { min-height: 42px; padding: 6px 7px; }
.syncTargetPicker.compact .syncTargetCheck { width: 17px; height: 17px; flex-basis: 17px; }
.syncLimit input { font-family: var(--font-mono); font-size: 13px; }
.syncControls > .btnPrimary { min-height: 38px; white-space: nowrap; }
.syncChannels { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 7px; margin: 0; padding: 0; border: 0; min-width: 0; }
.syncChannels legend { grid-column: 1 / -1; margin-bottom: -2px; color: var(--muted); font-size: 12px; font-weight: 600; }
.syncCheck { display: flex; gap: 7px; align-items: center; min-height: 38px; padding: 8px 10px; border: 1px solid var(--line-strong); border-radius: 8px; background: var(--surface); color: var(--ink); font-size: 12.5px; font-weight: 650; white-space: nowrap; }
.syncCheck input { position: absolute; opacity: 0; pointer-events: none; }
.syncBox { width: 16px; height: 16px; flex: 0 0 16px; border: 1.5px solid var(--line-strong); border-radius: 4px; background: var(--surface); }
.syncCheck input:checked + .syncBox { border-color: var(--ink); background: var(--ink); box-shadow: inset 0 0 0 3px var(--surface); }
.syncModes button:disabled, .syncField input:disabled, .syncField select:disabled, .syncChannels:disabled .syncCheck { opacity: 0.62; cursor: not-allowed; }
.syncNotes { display: flex; flex-wrap: wrap; gap: 7px; }
.syncNotes span { padding: 4px 8px; border-radius: 999px; background: var(--surface-soft); color: var(--muted); font-size: 11.5px; font-weight: 600; }
.syncResults { margin: 0; padding: 0; display: grid; gap: 7px; font-size: 12.5px; list-style: none; }
.syncResults li { display: flex; align-items: flex-start; gap: 8px; padding: 8px 10px; border: 1px solid var(--line); border-radius: 8px; background: var(--surface-soft); }
.syncResultIcon { width: 18px; height: 18px; flex: 0 0 18px; display: grid; place-items: center; border-radius: 999px; background: #dcefe1; color: #317246; font-size: 10px; font-weight: 800; }
.syncResultIcon.warn { background: #fff0e8; color: var(--coral); }
.syncWarn { color: var(--coral); }
.syncModes { display: flex; gap: 6px; }
.syncModeBtn { padding: 7px 14px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--muted); font-size: 12.5px; font-weight: 650; }
.syncModeBtn.active { border-color: var(--ink); background: var(--ink); color: #fff; }

.mediaStats { display: grid; grid-template-columns: repeat(6, minmax(0, 1fr)); gap: 10px; margin-bottom: 20px; }
.mediaStat { border: 1px solid var(--line); border-radius: var(--radius); background: var(--surface); padding: 12px 14px; }
.mediaStat strong { display: block; font-family: var(--font-mono); font-size: 19px; font-weight: 500; }
.mediaStat span { display: block; margin-top: 4px; color: var(--muted); font-size: 11.5px; }

.libraryTabs { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; margin-bottom: 14px; }
.libraryTab { display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 12px 14px; border: 1px solid var(--line-strong); border-radius: 12px; background: var(--surface); color: var(--ink); text-align: left; }
.libraryTab span { font-size: 13px; font-weight: 650; }
.libraryTab strong { font-family: var(--font-mono); font-size: 13px; font-weight: 500; color: var(--muted); }
.libraryTab.active { border-color: var(--ink); background: var(--ink); color: #fff; }
.libraryTab.active strong { color: rgba(255, 255, 255, 0.72); }

.mediaFilters { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; margin-bottom: 18px; }
.mediaFilters select { padding: 8px 11px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); font-size: 13px; max-width: 230px; }
.mediaSearch { flex: 1; min-width: 220px; padding: 8px 12px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); font-size: 13px; }
.channelPills { display: flex; gap: 6px; }
.channelPill { display: flex; gap: 7px; align-items: center; padding: 7px 12px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--muted); font-size: 12.5px; font-weight: 600; }
.channelPill.active { border-color: var(--ink); background: var(--ink); color: #fff; }
.channelPill .pillCount { font-family: var(--font-mono); font-size: 11px; opacity: 0.75; }
.winnerToggle { display: flex; gap: 8px; align-items: center; padding: 8px 12px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--muted); font-size: 12.5px; font-weight: 650; }
.winnerToggle span { font-family: var(--font-mono); font-size: 11px; opacity: 0.8; }
.winnerToggle.active { border-color: #96713f; background: #fff4d8; color: #6d4d1f; }
.winnerHint { margin: -6px 0 16px; color: var(--muted); font-size: 12.5px; line-height: 1.45; }

.mediaGrid { display: grid; grid-template-columns: repeat(auto-fill, minmax(212px, 1fr)); gap: 14px; }
.card { position: relative; display: grid; align-content: start; text-align: left; padding: 0; border: 1px solid var(--line); border-radius: 14px; background: var(--surface); overflow: hidden; transition: border-color 130ms ease, box-shadow 130ms ease, transform 130ms ease; }
.card:hover { border-color: var(--ink); box-shadow: var(--shadow); transform: translateY(-2px); }

.swipeBtn { position: absolute; top: 9px; right: 9px; z-index: 2; padding: 4px 9px; border-radius: 999px; background: rgba(19, 20, 23, 0.78); color: #fff; font-size: 10.5px; font-weight: 650; letter-spacing: 0.02em; opacity: 0; transition: opacity 120ms ease; cursor: pointer; }
.card:hover .swipeBtn, .swipeBtn:focus-visible { opacity: 1; }
.swipeBtn.saved { opacity: 1; background: #f2faf4; color: #3f6d4b; border: 1px solid #b8d8c1; cursor: default; }

.thumbWrap { position: relative; aspect-ratio: 3 / 4; background: var(--surface-soft); }
.thumbWrap img, .thumbWrap video { width: 100%; height: 100%; object-fit: cover; display: block; }
.playBadge { position: absolute; right: 9px; bottom: 9px; width: 26px; height: 26px; display: grid; place-items: center; border-radius: 999px; background: rgba(19, 20, 23, 0.72); color: #fff; font-size: 10px; }

.chPill { width: fit-content; padding: 3px 9px; border-radius: 999px; font-size: 10.5px; font-weight: 650; letter-spacing: 0.05em; text-transform: uppercase; }
.chPill.onMedia { position: absolute; top: 9px; left: 9px; }
.chPill.meta-ad { background: #e8eef7; color: #3a5a86; }
.chPill.instagram { background: #fbeae6; color: #a44a3a; }
.chPill.tiktok { background: #1d1f24; color: #fff; }
.winnerBadge { width: fit-content; padding: 3px 8px; border-radius: 999px; background: #fff4d8; color: #6d4d1f; font-size: 10px; font-weight: 750; letter-spacing: 0.04em; text-transform: uppercase; }
.winnerBadge.onMedia { position: absolute; left: 9px; bottom: 9px; }

.textTile { display: grid; gap: 10px; align-content: start; aspect-ratio: 3 / 4; padding: 14px; background: var(--surface-warm); border-bottom: 1px solid var(--line); }
.tileBadges { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
.textTile p { font-family: var(--font-display); font-size: 16.5px; line-height: 1.4; font-style: italic; color: var(--ink); display: -webkit-box; -webkit-line-clamp: 8; -webkit-box-orient: vertical; overflow: hidden; }

.cardBody { display: grid; gap: 7px; padding: 11px 13px 13px; }
.cardMetaRow { display: flex; justify-content: space-between; gap: 8px; color: var(--muted); font-size: 11.5px; }
.cardCompetitor { font-weight: 650; color: var(--ink); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.cardHook { font-size: 12.5px; line-height: 1.45; color: var(--ink); display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.cardMetrics { font-family: var(--font-mono); font-size: 11px; color: var(--muted); }

.mediaEmpty { border: 1px dashed var(--line-strong); border-radius: 14px; background: var(--surface); padding: 44px 28px; text-align: center; color: var(--muted); display: grid; gap: 9px; justify-items: center; }
.mediaEmpty h2 { color: var(--ink); font-size: 18px; }
.mediaEmpty p { max-width: 520px; font-size: 13.5px; line-height: 1.6; }
.mediaFoot { margin-top: 16px; color: var(--muted); font-size: 12.5px; text-align: center; }

.detailScrim { position: fixed; inset: var(--nav-h) 0 0 0; background: rgba(19, 20, 23, 0.28); z-index: 55; }
.detailPanel { position: fixed; top: var(--nav-h); right: 0; bottom: 0; width: min(430px, 94vw); background: var(--surface); border-left: 1px solid var(--line); z-index: 56; overflow-y: auto; padding: 18px 20px 28px; display: grid; gap: 14px; align-content: start; }
.detailHead { display: flex; align-items: center; gap: 10px; }
.detailHead strong { font-size: 14.5px; }
.detailClose { margin-left: auto; width: 30px; height: 30px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); font-size: 16px; line-height: 1; }
.detailClose:hover { border-color: var(--ink); }
.detailMedia { width: 100%; max-height: 54vh; object-fit: contain; border-radius: 12px; border: 1px solid var(--line); background: var(--surface-soft); }
.detailHook { font-family: var(--font-display); font-style: italic; font-size: 19px; line-height: 1.35; font-weight: 400; }
.detailCaption { color: var(--muted); font-size: 13px; line-height: 1.6; white-space: pre-wrap; }
.detailMetrics { display: grid; grid-template-columns: 1fr 1fr; gap: 8px 14px; margin: 0; }
.detailMetrics div { border: 1px solid var(--line); border-radius: 9px; padding: 8px 10px; }
.detailMetrics dt { color: var(--muted); font-size: 11px; }
.detailMetrics dd { margin: 3px 0 0; font-family: var(--font-mono); font-size: 13px; }
.detailTags { display: flex; flex-wrap: wrap; gap: 6px; }
.detailTags span { padding: 3px 9px; border: 1px solid var(--line); border-radius: 999px; font-size: 11.5px; color: var(--muted); }
.detailActions { display: flex; flex-wrap: wrap; gap: 8px; }

.mediaToast { position: fixed; bottom: 22px; left: 50%; transform: translateX(-50%); padding: 10px 16px; border-radius: 10px; background: var(--ink); color: #fff; font-size: 13px; z-index: 80; box-shadow: var(--shadow); }

@media (max-width: 980px) {
  .mediaStats { grid-template-columns: repeat(3, 1fr); }
  .syncControls { grid-template-columns: minmax(260px, 1fr) minmax(260px, 1fr) 132px auto; }
  .syncChannels { grid-template-columns: repeat(3, 1fr); }
}
@media (max-width: 820px) {
  .syncControls { grid-template-columns: 1fr 1fr; }
  .syncLimit { max-width: 150px; }
}
@media (max-width: 640px) {
  .mediaStats { grid-template-columns: repeat(2, 1fr); }
  .libraryTabs { grid-template-columns: 1fr; }
  .mediaGrid { grid-template-columns: repeat(auto-fill, minmax(160px, 1fr)); }
  .syncControls { grid-template-columns: 1fr; }
  .syncChannels { grid-template-columns: 1fr; }
  .syncStatus { align-items: flex-start; flex-direction: column; }
  .mediaFilters .syncTargetPicker.compact { flex: 1 1 100%; width: 100%; }
  .syncTargetPicker.compact .syncTargetMenu { width: 100%; }
}
`;
