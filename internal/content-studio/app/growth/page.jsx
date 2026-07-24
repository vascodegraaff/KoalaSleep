"use client";

import { useEffect, useMemo, useState } from "react";
import { seedCompetitorInputs } from "@/lib/competitor-seeds";

const STORAGE_KEY = "koala.contentStudio.v1";
const COMPETITOR_STORAGE_KEY = "koala.competitorTracker.v1";

const statuses = [
  "Inbox",
  "Adapted",
  "Scripted",
  "Needs app capture",
  "Ready to film",
  "Ready to edit",
  "Scheduled",
  "Posted",
  "Repeat",
  "Kill"
];

const formats = [
  "POV",
  "Text-on-screen confession",
  "Founder build",
  "App screen recording",
  "Before/after",
  "Routine montage",
  "Green screen / stitch",
  "Trend sound",
  "Comment reply",
  "Myth/reframe",
  "Challenge",
  "Other"
];

const marketingStatuses = [
  "Unknown",
  "Needs review",
  "No evidence",
  "Possible",
  "Confirmed active",
  "Strong channel"
];

const defaultCompetitorFilters = {
  country: "All",
  rank: "All",
  data: "All",
  channel: "All"
};

const seedCompetitors = seedCompetitorInputs.map((competitor, index) => normalizeCompetitor({ ...competitor, order: index }));

const seedIdeas = [
  {
    id: "sample-1",
    sourceUrl: "https://www.tiktok.com/@sleepcreator/video/0000000000000000000",
    platform: "TikTok",
    title: "Doomscroll confession",
    creator: "@sleepcreator",
    hook: "I said I was going to bed 47 minutes ago.",
    format: "Text-on-screen confession",
    angle: "Show the gap between bedtime intention and the phone loop, then make Koala the small reset.",
    cta: "Try one tiny bedtime win tonight.",
    status: "Adapted",
    description: "Reference structure: confession first frame, quick self-recognition, then a small practical reset.",
    notes: "Opening shot: dark room, phone brightness high. Cut to Koala plan screen with one wind-down action.",
    hashtags: ["#sleep", "#doomscrolling"],
    x: 64,
    y: 92,
    createdAt: "2026-06-23T00:00:00.000Z",
    updatedAt: "2026-06-23T00:00:00.000Z"
  },
  {
    id: "sample-2",
    sourceUrl: "https://www.instagram.com/reel/00000000000/",
    platform: "Instagram Reel",
    title: "Phone across room routine",
    creator: "",
    hook: "The lowest-effort way I stopped snoozing three alarms.",
    format: "Routine montage",
    angle: "Turn a practical sleep habit into a quiet before-bed ritual with Koala as the reminder.",
    cta: "Set your wake window before you start Sleep Mode.",
    status: "Scripted",
    description: "Reference structure: physical routine montage, one simple habit, clear morning payoff.",
    notes: "Shots: charger across room, lights dim, Sleep Mode starts, morning score.",
    hashtags: ["#morningroutine"],
    x: 360,
    y: 132,
    createdAt: "2026-06-23T00:00:00.000Z",
    updatedAt: "2026-06-23T00:00:00.000Z"
  },
  {
    id: "sample-3",
    sourceUrl: "",
    platform: "Web",
    title: "Private by design",
    creator: "",
    hook: "A sleep app should not make you feel watched.",
    format: "Myth/reframe",
    angle: "Reframe privacy anxiety into a product reason to try Koala.",
    cta: "Start a local sleep session tonight.",
    status: "Needs app capture",
    description: "",
    notes: "Use product capture of sleep session start and gentle morning review. Say Koala does not save raw audio.",
    hashtags: [],
    x: 660,
    y: 92,
    createdAt: "2026-06-23T00:00:00.000Z",
    updatedAt: "2026-06-23T00:00:00.000Z"
  }
];

export default function ContentStudio() {
  const [activeView, setActiveView] = useState("competitors");
  const [ideas, setIdeas] = useState(seedIdeas);
  const [selectedId, setSelectedId] = useState(seedIdeas[0].id);
  const [statusFilter, setStatusFilter] = useState("All");
  const [searchQuery, setSearchQuery] = useState("");
  const [sourceUrl, setSourceUrl] = useState("");
  const [quickHook, setQuickHook] = useState("");
  const [toast, setToast] = useState("");
  const [isExtracting, setIsExtracting] = useState(false);
  const [dragState, setDragState] = useState(null);

  useEffect(() => {
    try {
      const raw = window.localStorage.getItem(STORAGE_KEY);
      if (!raw) return;
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length > 0) {
        setIdeas(parsed.map(normalizeIdea));
        setSelectedId(parsed[0].id);
      }
    } catch {
      showToast("Saved browser data could not be loaded.");
    }
  }, []);

  useEffect(() => {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(ideas));
    } catch {
      showToast("Browser storage is unavailable.");
    }
  }, [ideas]);

  const selectedIdea = useMemo(
    () => ideas.find(idea => idea.id === selectedId) || null,
    [ideas, selectedId]
  );

  const visibleIdeas = useMemo(
    () => ideas.filter(idea => matchesFilters(idea, statusFilter, searchQuery)),
    [ideas, statusFilter, searchQuery]
  );

  const stats = useMemo(
    () => ({
      total: ideas.length,
      ready: ideas.filter(idea => ["Ready to film", "Ready to edit", "Scheduled"].includes(idea.status)).length,
      posted: ideas.filter(idea => ["Posted", "Repeat"].includes(idea.status)).length,
      withMeta: ideas.filter(idea => idea.metadataSource && idea.metadataSource !== "manual").length
    }),
    [ideas]
  );

  async function handleAddIdea(event) {
    event.preventDefault();
    const cleanUrl = sourceUrl.trim();
    const cleanHook = quickHook.trim();
    if (!cleanUrl && !cleanHook) {
      showToast("Add a link or hook first.");
      return;
    }

    setIsExtracting(Boolean(cleanUrl));
    const metadata = cleanUrl ? await extractMetadata(cleanUrl) : null;
    const idea = createIdea({ sourceUrl: cleanUrl, hook: cleanHook, metadata, count: ideas.length });
    setIdeas(current => [...current, idea]);
    setSelectedId(idea.id);
    setSourceUrl("");
    setQuickHook("");
    setIsExtracting(false);
    showToast(metadata ? "Idea added with metadata." : "Idea added.");
  }

  function handleBlankIdea() {
    const idea = createIdea({ count: ideas.length });
    idea.title = "Untitled Koala idea";
    setIdeas(current => [...current, idea]);
    setSelectedId(idea.id);
    showToast("Blank idea added.");
  }

  async function refreshSelectedMetadata() {
    if (!selectedIdea?.sourceUrl) {
      showToast("Selected idea has no source URL.");
      return;
    }
    setIsExtracting(true);
    const metadata = await extractMetadata(selectedIdea.sourceUrl);
    setIsExtracting(false);
    if (!metadata) return;
    updateIdea(selectedIdea.id, idea => applyMetadataToIdea(idea, metadata, { keepManualHook: true }));
    showToast("Metadata refreshed.");
  }

  async function extractMetadata(url) {
    try {
      const response = await fetch("/api/video-metadata", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ url })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        showToast(data.error || "Metadata extraction failed.");
        return null;
      }
      if (data.metadata?.warnings?.length) {
        showToast(data.metadata.warnings[0]);
      }
      return data.metadata;
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Metadata extraction failed.");
      return null;
    }
  }

  function updateIdea(id, updater) {
    setIdeas(current =>
      current.map(idea => {
        if (idea.id !== id) return idea;
        const next = typeof updater === "function" ? updater({ ...idea }) : { ...idea, ...updater };
        return { ...next, updatedAt: new Date().toISOString() };
      })
    );
  }

  function handleFieldChange(field, value) {
    if (!selectedIdea) return;
    updateIdea(selectedIdea.id, { [field]: value });
  }

  function duplicateSelected() {
    if (!selectedIdea) return;
    const { id: _id, title: _title, status: _status, createdAt: _createdAt, updatedAt: _updatedAt, ...fields } = selectedIdea;
    const duplicate = {
      ...fields,
      id: makeId(),
      title: `${selectedIdea.title || "Untitled idea"} copy`,
      status: "Inbox",
      x: Math.min(1410, selectedIdea.x + 34),
      y: Math.min(780, selectedIdea.y + 34),
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString()
    };
    setIdeas(current => [...current, duplicate]);
    setSelectedId(duplicate.id);
    showToast("Idea duplicated.");
  }

  function deleteSelected() {
    if (!selectedIdea) return;
    const confirmed = window.confirm("Delete this idea from local storage?");
    if (!confirmed) return;
    const remaining = ideas.filter(idea => idea.id !== selectedIdea.id);
    setIdeas(remaining);
    setSelectedId(remaining[0]?.id || null);
    showToast("Idea deleted.");
  }

  function tidyBoard() {
    const lanes = ["Inbox", "Adapted", "Scripted", "Needs app capture", "Ready to film", "Ready to edit"];
    const visible = ideas.filter(idea => matchesFilters(idea, statusFilter, searchQuery));
    const visibleIds = new Set(visible.map(idea => idea.id));
    const positions = new Map();
    visible.forEach((idea, index) => {
      const laneIndex = lanes.includes(idea.status) ? lanes.indexOf(idea.status) : index % lanes.length;
      const row = Math.floor(index / lanes.length);
      positions.set(idea.id, {
        x: 48 + laneIndex * 270,
        y: 86 + row * 196
      });
    });
    setIdeas(current =>
      current.map(idea => (visibleIds.has(idea.id) ? { ...idea, ...positions.get(idea.id) } : idea))
    );
    showToast("Board tidied.");
  }

  function handlePointerDown(event, idea) {
    const card = event.currentTarget;
    const cardRect = card.getBoundingClientRect();
    const canvasRect = card.parentElement.getBoundingClientRect();
    setSelectedId(idea.id);
    setDragState({
      id: idea.id,
      pointerId: event.pointerId,
      offsetX: event.clientX - cardRect.left,
      offsetY: event.clientY - cardRect.top,
      canvasLeft: canvasRect.left,
      canvasTop: canvasRect.top,
      moved: false
    });
    card.setPointerCapture(event.pointerId);
  }

  function handlePointerMove(event) {
    if (!dragState) return;
    const nextX = event.clientX - dragState.canvasLeft - dragState.offsetX;
    const nextY = event.clientY - dragState.canvasTop - dragState.offsetY;
    const position = {
      x: Math.max(12, Math.min(1410, Math.round(nextX / 8) * 8)),
      y: Math.max(54, Math.min(780, Math.round(nextY / 8) * 8))
    };
    setDragState(current => (current ? { ...current, moved: true } : current));
    setIdeas(current =>
      current.map(idea => (idea.id === dragState.id ? { ...idea, ...position } : idea))
    );
  }

  function handlePointerUp(event) {
    if (!dragState) return;
    try {
      event.currentTarget.releasePointerCapture(dragState.pointerId);
    } catch {
      // Pointer capture may already be released.
    }
    if (dragState.moved) {
      updateIdea(dragState.id, idea => idea);
    }
    setDragState(null);
  }

  function copySelectedBrief() {
    if (!selectedIdea) {
      showToast("Select an idea first.");
      return;
    }
    copyText(buildBrief(selectedIdea), "Brief copied.");
  }

  function copyAllBriefs() {
    copyText(ideas.map(buildBrief).join("\n\n---\n\n"), "All briefs copied.");
  }

  function downloadJson() {
    const data = JSON.stringify({ exportedAt: new Date().toISOString(), ideas }, null, 2);
    const blob = new Blob([data], { type: "application/json" });
    const link = document.createElement("a");
    link.href = URL.createObjectURL(blob);
    link.download = "koala-content-studio.json";
    link.click();
    URL.revokeObjectURL(link.href);
    showToast("JSON downloaded.");
  }

  async function copyText(text, message) {
    try {
      await navigator.clipboard.writeText(text);
      showToast(message);
    } catch {
      const fallback = document.createElement("textarea");
      fallback.value = text;
      fallback.setAttribute("readonly", "");
      fallback.style.position = "fixed";
      fallback.style.left = "-9999px";
      document.body.appendChild(fallback);
      fallback.select();
      document.execCommand("copy");
      fallback.remove();
      showToast(message);
    }
  }

  function showToast(message) {
    if (!message) return;
    setToast(message);
    window.clearTimeout(showToast.timer);
    showToast.timer = window.setTimeout(() => setToast(""), 2800);
  }

  return (
    <main className="appShell">
      <header className="topbar">
        <section className="titleBlock">
          <h1>Koala Growth Studio</h1>
          <p className="subtitle">
            Track competitor app momentum, campaign evidence, and short-form references that can become Koala growth tests.
          </p>
          <div className="toolSwitch" aria-label="Workspace switcher">
            <button
              className={`switchButton${activeView === "competitors" ? " active" : ""}`}
              type="button"
              onClick={() => setActiveView("competitors")}
            >
              Competitors
            </button>
            <a className="switchButton" href="/ideas">
              Content ideas →
            </a>
          </div>
        </section>
        <section className="stats" aria-label="Library stats">
          {activeView === "ideas" ? (
            <>
              <Stat value={stats.total} label="Total ideas" />
              <Stat value={stats.ready} label="Ready queue" />
              <Stat value={stats.posted} label="Posted or repeat" />
              <Stat value={stats.withMeta} label="With metadata" />
            </>
          ) : (
            <>
              <Stat value={seedCompetitors.length} label="Seed apps" />
              <Stat value="US" label="Default market" />
              <Stat value="AST" label="Data source" />
              <Stat value="JSON" label="Export ready" />
            </>
          )}
        </section>
      </header>

      {activeView === "ideas" ? (
        <>
          <form className="intake" onSubmit={handleAddIdea}>
            <div className="field">
              <label htmlFor="sourceUrl">Source link</label>
              <input
                id="sourceUrl"
                type="url"
                placeholder="https://www.instagram.com/reel/... or https://www.tiktok.com/..."
                value={sourceUrl}
                onChange={event => setSourceUrl(event.target.value)}
                autoComplete="off"
              />
            </div>
            <div className="field">
              <label htmlFor="quickHook">Hook override</label>
              <input
                id="quickHook"
                type="text"
                placeholder="Optional first line"
                value={quickHook}
                onChange={event => setQuickHook(event.target.value)}
              />
            </div>
            <button className="button primary" type="submit" disabled={isExtracting}>
              {isExtracting ? "Extracting..." : "Add idea"}
            </button>
            <button className="button" type="button" onClick={handleBlankIdea}>
              New blank
            </button>
          </form>

          <section className="workspace">
            <section className="boardPane" aria-label="Ideas board">
              <div className="boardTools">
                <div className="filters" aria-label="Status filters">
                  {[
                    "All",
                    "Inbox",
                    "Adapted",
                    "Scripted",
                    "Needs app capture",
                    "Ready to film",
                    "Ready to edit",
                    "Posted",
                    "Repeat"
                  ].map(option => (
                    <button
                      key={option}
                      className={`filterButton${statusFilter === option ? " active" : ""}`}
                      type="button"
                      onClick={() => setStatusFilter(option)}
                    >
                      {option}
                    </button>
                  ))}
                </div>
                <div className="searchWrap">
                  <input
                    type="search"
                    placeholder="Search ideas"
                    value={searchQuery}
                    onChange={event => setSearchQuery(event.target.value)}
                  />
                  <button className="button" type="button" onClick={tidyBoard}>
                    Tidy board
                  </button>
                </div>
              </div>

              <div className="canvasViewport">
                <div className="canvas" onPointerMove={handlePointerMove}>
                  {["Inbox", "Adapted", "Scripted", "Needs app capture", "Ready to film", "Ready to edit"].map((lane, index) => (
                    <div key={lane} className="laneLabel" style={{ left: 48 + index * 270 }}>
                      {lane}
                    </div>
                  ))}

                  {ideas.map(idea => {
                    const hidden = !visibleIdeas.some(item => item.id === idea.id);
                    return (
                      <article
                        key={idea.id}
                        className={`ideaCard${idea.id === selectedId ? " selected" : ""}${hidden ? " hidden" : ""}${
                          dragState?.id === idea.id ? " dragging" : ""
                        }`}
                        style={{ left: idea.x, top: idea.y }}
                        onPointerDown={event => handlePointerDown(event, idea)}
                        onPointerUp={handlePointerUp}
                        onPointerCancel={handlePointerUp}
                      >
                        <div className="cardTop">
                          <span className={`pill ${platformClass(idea.platform)}`}>{idea.platform || "Web"}</span>
                          <span className={`pill statusPill status-${slugify(idea.status)}`}>{idea.status || "Inbox"}</span>
                        </div>
                        {idea.thumbnailUrl ? (
                          <img className="thumb" src={idea.thumbnailUrl} alt="" loading="lazy" referrerPolicy="no-referrer" />
                        ) : null}
                        <h3>{idea.title || "Untitled idea"}</h3>
                        <p className="cardHook">{idea.hook || "Hook TBD"}</p>
                        <div className="cardMeta">
                          <span>{idea.format || "Format TBD"}</span>
                          <span>{idea.creator || "Creator TBD"}</span>
                        </div>
                      </article>
                    );
                  })}
                </div>
              </div>
            </section>

            <aside className="editor" aria-label="Selected idea editor">
              <div className="editorHead">
                <h2>{selectedIdea ? selectedIdea.title || "Untitled idea" : "Idea details"}</h2>
                <div className="editorActions">
                  <button className="button dark" type="button" onClick={copySelectedBrief}>
                    Copy brief
                  </button>
                  <button className="button" type="button" onClick={copyAllBriefs}>
                    Copy all
                  </button>
                  <button className="button" type="button" onClick={downloadJson}>
                    Download JSON
                  </button>
                </div>
                <div className="toast" role="status" aria-live="polite">
                  {toast}
                </div>
              </div>

              {selectedIdea ? (
                <div className="editorBody">
                  <div className="metadataPreview">
                    {selectedIdea.thumbnailUrl ? (
                      <img src={selectedIdea.thumbnailUrl} alt="" referrerPolicy="no-referrer" />
                    ) : (
                      <div className="emptyThumb">No thumbnail</div>
                    )}
                    <div>
                      <strong>{selectedIdea.metadataSource || "manual"}</strong>
                      <span>{selectedIdea.creator || selectedIdea.platform || "No creator yet"}</span>
                      <button className="inlineButton" type="button" onClick={refreshSelectedMetadata} disabled={isExtracting}>
                        {isExtracting ? "Fetching..." : "Refresh metadata"}
                      </button>
                    </div>
                  </div>

                  <Field label="Title">
                    <input value={selectedIdea.title || ""} onChange={event => handleFieldChange("title", event.target.value)} />
                  </Field>
                  <Field label="Source URL">
                    <input value={selectedIdea.sourceUrl || ""} onChange={event => handleFieldChange("sourceUrl", event.target.value)} />
                  </Field>
                  <div className="twoCol">
                    <Field label="Platform">
                      <select value={selectedIdea.platform || "Web"} onChange={event => handleFieldChange("platform", event.target.value)}>
                        {["Instagram Reel", "Instagram", "TikTok", "YouTube", "Web"].map(option => (
                          <option key={option}>{option}</option>
                        ))}
                      </select>
                    </Field>
                    <Field label="Status">
                      <select value={selectedIdea.status || "Inbox"} onChange={event => handleFieldChange("status", event.target.value)}>
                        {statuses.map(option => (
                          <option key={option}>{option}</option>
                        ))}
                      </select>
                    </Field>
                  </div>
                  <div className="twoCol">
                    <Field label="Format">
                      <select value={selectedIdea.format || "POV"} onChange={event => handleFieldChange("format", event.target.value)}>
                        {formats.map(option => (
                          <option key={option}>{option}</option>
                        ))}
                      </select>
                    </Field>
                    <Field label="Creator">
                      <input value={selectedIdea.creator || ""} onChange={event => handleFieldChange("creator", event.target.value)} />
                    </Field>
                  </div>
                  <Field label="Hook">
                    <textarea value={selectedIdea.hook || ""} onChange={event => handleFieldChange("hook", event.target.value)} />
                  </Field>
                  <Field label="Original description">
                    <textarea value={selectedIdea.description || ""} onChange={event => handleFieldChange("description", event.target.value)} />
                  </Field>
                  <Field label="Koala angle">
                    <textarea value={selectedIdea.angle || ""} onChange={event => handleFieldChange("angle", event.target.value)} />
                  </Field>
                  <Field label="CTA">
                    <textarea value={selectedIdea.cta || ""} onChange={event => handleFieldChange("cta", event.target.value)} />
                  </Field>
                  <Field label="Recreation notes">
                    <textarea value={selectedIdea.notes || ""} onChange={event => handleFieldChange("notes", event.target.value)} />
                  </Field>
                  <div className="twoCol">
                    <Field label="Hashtags">
                      <input
                        value={(selectedIdea.hashtags || []).join(" ")}
                        onChange={event => handleFieldChange("hashtags", splitTags(event.target.value))}
                      />
                    </Field>
                    <Field label="Sound/music">
                      <input value={selectedIdea.musicTitle || ""} onChange={event => handleFieldChange("musicTitle", event.target.value)} />
                    </Field>
                  </div>

                  {selectedIdea.metadataWarnings?.length ? (
                    <div className="warningBox">
                      {selectedIdea.metadataWarnings.map(warning => (
                        <p key={warning}>{warning}</p>
                      ))}
                    </div>
                  ) : null}

                  <div className="editorActions">
                    <button className="button" type="button" onClick={duplicateSelected}>
                      Duplicate
                    </button>
                    <button className="button warn" type="button" onClick={deleteSelected}>
                      Delete
                    </button>
                  </div>

                  <Field label="Structured brief">
                    <textarea className="brief" readOnly value={buildBrief(selectedIdea)} />
                  </Field>
                </div>
              ) : (
                <div className="emptyState">Select an idea card or add a source link.</div>
              )}
            </aside>
          </section>
        </>
      ) : (
        <CompetitorTracker />
      )}
    </main>
  );
}

function CompetitorTracker() {
  const [competitors, setCompetitors] = useState([]);
  const [selectedCompetitorId, setSelectedCompetitorId] = useState(null);
  const [competitorSource, setCompetitorSource] = useState("");
  const [competitorCountry, setCompetitorCountry] = useState("US");
  const [competitorSearch, setCompetitorSearch] = useState("");
  const [competitorFilters, setCompetitorFilters] = useState(defaultCompetitorFilters);
  const [competitorSort, setCompetitorSort] = useState({ key: "rank", direction: "asc" });
  const [competitorView, setCompetitorView] = useState("dashboard");
  const [refreshingIds, setRefreshingIds] = useState([]);
  const [intelligenceIds, setIntelligenceIds] = useState([]);
  const [discoveringIds, setDiscoveringIds] = useState([]);
  const [isRefreshingAll, setIsRefreshingAll] = useState(false);
  const [competitorDbLoaded, setCompetitorDbLoaded] = useState(false);
  const [competitorDbStatus, setCompetitorDbStatus] = useState("Loading SQLite...");
  const [competitorDbPath, setCompetitorDbPath] = useState("");
  const [toast, setToast] = useState("");

  useEffect(() => {
    let cancelled = false;

    async function loadCompetitorDatabase() {
      const localCompetitors = loadLocalCompetitors();
      try {
        const response = await fetch("/api/competitors");
        const data = await response.json();
        if (!response.ok || !data.ok) {
          throw new Error(data.error || "Competitor database could not be loaded.");
        }

        const dbCompetitors = Array.isArray(data.competitors) ? data.competitors.map(normalizeCompetitor) : [];
        const merged = mergeCompetitorSources(dbCompetitors, localCompetitors);
        const nextCompetitors = merged.length ? merged : seedCompetitors;
        if (cancelled) return;
        setCompetitors(nextCompetitors);
        setSelectedCompetitorId(nextCompetitors[0]?.id || null);
        setCompetitorDbPath(data.storage?.path || "");
        setCompetitorDbStatus(localCompetitors.length ? "SQLite loaded; browser backup merged" : "SQLite loaded");
        setCompetitorDbLoaded(true);
      } catch (error) {
        if (cancelled) return;
        const fallback = localCompetitors.length ? localCompetitors : seedCompetitors;
        setCompetitors(fallback);
        setSelectedCompetitorId(fallback[0]?.id || null);
        setCompetitorDbStatus("Browser backup only");
        setCompetitorDbLoaded(true);
        showToast(error instanceof Error ? error.message : "SQLite unavailable; using browser backup.");
      }
    }

    loadCompetitorDatabase();
    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    if (!competitorDbLoaded) return;
    try {
      window.localStorage.setItem(COMPETITOR_STORAGE_KEY, JSON.stringify(competitors));
    } catch {
      showToast("Browser storage is unavailable.");
    }

    const timeout = window.setTimeout(async () => {
      try {
        const response = await fetch("/api/competitors", {
          method: "PUT",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ competitors })
        });
        const data = await response.json();
        if (!response.ok || !data.ok) {
          throw new Error(data.error || "Competitor database save failed.");
        }
        setCompetitorDbPath(data.storage?.path || competitorDbPath);
        setCompetitorDbStatus("SQLite saved");
      } catch (error) {
        setCompetitorDbStatus("SQLite save failed");
        showToast(error instanceof Error ? error.message : "Competitor database save failed.");
      }
    }, 600);

    return () => window.clearTimeout(timeout);
  }, [competitors, competitorDbLoaded]);

  const selectedCompetitor = useMemo(
    () => competitors.find(competitor => competitor.id === selectedCompetitorId) || null,
    [competitors, selectedCompetitorId]
  );

  const visibleCompetitors = useMemo(
    () =>
      competitors
        .filter(competitor => matchesCompetitor(competitor, competitorSearch))
        .filter(competitor => matchesCompetitorFilters(competitor, competitorFilters))
        .sort((a, b) => compareCompetitors(a, b, competitorSort)),
    [competitors, competitorSearch, competitorFilters, competitorSort]
  );

  const competitorFilterOptions = useMemo(
    () => ({
      countries: unique(competitors.map(competitor => competitor.country).filter(Boolean)).sort()
    }),
    [competitors]
  );

  const competitorStats = useMemo(
    () => ({
      total: competitors.length,
      visible: visibleCompetitors.length,
      refreshed: competitors.filter(competitor => competitor.fetchedAt).length,
      ranked: competitors.filter(competitor => toNullableNumber(competitor.metrics?.rank) !== null).length,
      withChannelIntel: competitors.filter(hasChannelIntel).length
    }),
    [competitors, visibleCompetitors]
  );

  function handleAddCompetitor(event) {
    event.preventDefault();
    const source = competitorSource.trim();
    if (!source) {
      showToast("Add an App Store Tracker link or app ID first.");
      return;
    }

    const appId = parseCompetitorAppId(source);
    if (!appId) {
      showToast("That does not look like an App Store app ID.");
      return;
    }

    const existing = competitors.find(competitor => competitor.appId === appId);
    if (existing) {
      setSelectedCompetitorId(existing.id);
      setCompetitorSource("");
      showToast("Competitor already exists.");
      return;
    }

    const competitor = normalizeCompetitor({
      sourceUrl: normalizeCompetitorSourceUrl(source),
      appId,
      country: competitorCountry,
      name: inferCompetitorName(source),
      order: competitors.length
    });
    setCompetitors(current => [...current, competitor]);
    setSelectedCompetitorId(competitor.id);
    setCompetitorView("profile");
    setCompetitorSource("");
    showToast("Competitor added.");
  }

  function handleBlankCompetitor() {
    const competitor = normalizeCompetitor({
      name: "Untitled competitor",
      country: competitorCountry,
      order: competitors.length
    });
    setCompetitors(current => [...current, competitor]);
    setSelectedCompetitorId(competitor.id);
    setCompetitorView("profile");
    showToast("Blank competitor added.");
  }

  function updateCompetitor(id, updater) {
    setCompetitors(current =>
      current.map(competitor => {
        if (competitor.id !== id) return competitor;
        const next = typeof updater === "function" ? updater({ ...competitor }) : { ...competitor, ...updater };
        return normalizeCompetitor({ ...next, updatedAt: new Date().toISOString() });
      })
    );
  }

  function updateSelectedCompetitorField(field, value) {
    if (!selectedCompetitor) return;
    updateCompetitor(selectedCompetitor.id, { [field]: value });
  }

  function updateSelectedMarketingField(field, value) {
    if (!selectedCompetitor) return;
    updateCompetitor(selectedCompetitor.id, competitor => ({
      ...competitor,
      marketing: {
        ...competitor.marketing,
        [field]: value
      }
    }));
  }

  function updateSelectedAdsField(field, value) {
    if (!selectedCompetitor) return;
    updateCompetitor(selectedCompetitor.id, competitor => ({
      ...competitor,
      ads: {
        ...competitor.ads,
        [field]: value
      }
    }));
  }

  function updateSelectedSocialField(field, value) {
    if (!selectedCompetitor) return;
    updateCompetitor(selectedCompetitor.id, competitor => ({
      ...competitor,
      social: {
        ...competitor.social,
        [field]: value
      }
    }));
  }

  async function refreshSelectedCompetitor() {
    if (!selectedCompetitor) return;
    await refreshCompetitorSnapshot(selectedCompetitor);
  }

  async function refreshAllCompetitors() {
    setIsRefreshingAll(true);
    for (const competitor of competitors) {
      await refreshCompetitorSnapshot(competitor);
    }
    setIsRefreshingAll(false);
    showToast("Competitor stats refreshed.");
  }

  async function refreshCompetitorSnapshot(competitor) {
    const input = competitor.sourceUrl || competitor.appId;
    const appId = parseCompetitorAppId(input);
    if (!appId) {
      showToast("Add an app ID before refreshing.");
      return;
    }

    setRefreshingIds(current => unique([...current, competitor.id]));
    try {
      const response = await fetch("/api/appstore-tracker", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          url: input,
          appId,
          country: competitor.country || competitorCountry
        })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        showToast(data.error || "App Store Tracker refresh failed.");
        return;
      }

      updateCompetitor(competitor.id, current => applyCompetitorSnapshot(current, data.app));
      if (data.app?.warnings?.length) {
        showToast(data.app.warnings[0]);
      } else {
        showToast("Stats refreshed.");
      }
    } catch (error) {
      showToast(error instanceof Error ? error.message : "App Store Tracker refresh failed.");
    } finally {
      setRefreshingIds(current => current.filter(id => id !== competitor.id));
    }
  }

  async function fetchSelectedMetaAds() {
    if (!selectedCompetitor) return;
    const ads = selectedCompetitor.ads || {};
    const searchTerm = ads.metaSearchTerm || selectedCompetitor.name;
    const pageIds = ads.metaPageIds || "";
    if (!searchTerm && !pageIds) {
      showToast("Add a Meta search term or Page ID first.");
      return;
    }

    setIntelligenceIds(current => unique([...current, selectedCompetitor.id]));
    try {
      const response = await fetch("/api/meta-ads", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          searchTerm,
          pageIds,
          country: selectedCompetitor.country || competitorCountry,
          activeStatus: ads.activeStatus || "ACTIVE",
          mediaType: ads.mediaType || "ALL",
          publisherPlatforms: ads.publisherPlatforms || "facebook,instagram"
        })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        showToast(data.error || "Meta ads fetch failed.");
        return;
      }
      updateCompetitor(selectedCompetitor.id, competitor => applyMetaAdsSnapshot(competitor, data));
      showToast(data.ads?.length ? `Fetched ${data.ads.length} Meta ads.` : "No active Meta ads found.");
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Meta ads fetch failed.");
    } finally {
      setIntelligenceIds(current => current.filter(id => id !== selectedCompetitor.id));
    }
  }

  async function fetchSelectedSocial(platform) {
    if (!selectedCompetitor) return;
    const social = selectedCompetitor.social || {};
    const prefix = platform === "tiktok" ? "tiktok" : "instagram";
    let profileUrl = social[`${prefix}Url`] || "";
    const actorId = social[`${prefix}ActorId`] || "";
    const inputJson = social[`${prefix}InputJson`] || "";
    if (!profileUrl && !inputJson) {
      setDiscoveringIds(current => unique([...current, selectedCompetitor.id]));
      try {
        const discovery = await requestSourceDiscovery(selectedCompetitor);
        profileUrl = discovery[prefix]?.url || "";
        updateCompetitor(selectedCompetitor.id, competitor => applySourceDiscovery(competitor, discovery));
      } catch (error) {
        showToast(error instanceof Error ? error.message : "Source discovery failed.");
        return;
      } finally {
        setDiscoveringIds(current => current.filter(id => id !== selectedCompetitor.id));
      }

      if (!profileUrl) {
        showToast(`Source agent could not find a ${prefix === "tiktok" ? "TikTok" : "Instagram"} profile.`);
        return;
      }
    }

    setIntelligenceIds(current => unique([...current, selectedCompetitor.id]));
    try {
      const response = await fetch("/api/apify-social", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          platform: prefix,
          profileUrl,
          actorId,
          inputJson,
          limit: 30
        })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        showToast(data.error || "Apify social fetch failed.");
        return;
      }
      updateCompetitor(selectedCompetitor.id, competitor => applySocialSnapshot(competitor, data, prefix));
      showToast(data.count ? `Fetched ${data.count} ${prefix} posts.` : `No ${prefix} posts found.`);
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Apify social fetch failed.");
    } finally {
      setIntelligenceIds(current => current.filter(id => id !== selectedCompetitor.id));
    }
  }

  async function discoverSelectedSources() {
    if (!selectedCompetitor) return;

    setDiscoveringIds(current => unique([...current, selectedCompetitor.id]));
    try {
      const data = await requestSourceDiscovery(selectedCompetitor);
      updateCompetitor(selectedCompetitor.id, competitor => applySourceDiscovery(competitor, data));
      showToast(sourceDiscoveryMessage(data));
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Source discovery failed.");
    } finally {
      setDiscoveringIds(current => current.filter(id => id !== selectedCompetitor.id));
    }
  }

  async function requestSourceDiscovery(competitor) {
    const response = await fetch("/api/source-discovery", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        name: competitor.name,
        developer: competitor.developer,
        appId: competitor.appId,
        category: competitor.category || competitor.niche
      })
    });
    const data = await response.json();
    if (!response.ok || !data.ok) {
      throw new Error(data.error || "Source discovery failed.");
    }
    return data;
  }

  function duplicateSelectedCompetitor() {
    if (!selectedCompetitor) return;
    const duplicate = normalizeCompetitor({
      ...selectedCompetitor,
      id: makeId(),
      appId: "",
      name: `${selectedCompetitor.name || "Untitled competitor"} copy`,
      sourceUrl: "",
      trackerUrl: "",
      appStoreUrl: "",
      fetchedAt: "",
      metrics: {},
      topCountries: [],
      screenshots: [],
      ads: {},
      social: {},
      order: competitors.length,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString()
    });
    setCompetitors(current => [...current, duplicate]);
    setSelectedCompetitorId(duplicate.id);
    showToast("Competitor duplicated.");
  }

  function deleteSelectedCompetitor() {
    if (!selectedCompetitor) return;
    const confirmed = window.confirm("Delete this competitor from local storage?");
    if (!confirmed) return;
    const remaining = competitors.filter(competitor => competitor.id !== selectedCompetitor.id);
    setCompetitors(remaining);
    setSelectedCompetitorId(remaining[0]?.id || null);
    setCompetitorView("dashboard");
    showToast("Competitor deleted.");
  }

  function resetSeedCompetitors() {
    const confirmed = window.confirm("Replace the competitor tracker with the seeded niche list?");
    if (!confirmed) return;
    setCompetitors(seedCompetitors);
    setSelectedCompetitorId(seedCompetitors[0]?.id || null);
    setCompetitorView("dashboard");
    showToast("Seed list restored.");
  }

  function downloadCompetitorsJson() {
    const data = JSON.stringify(
      { exportedAt: new Date().toISOString(), filters: competitorFilters, sort: competitorSort, competitors: visibleCompetitors },
      null,
      2
    );
    downloadText("koala-competitor-tracker.json", data, "application/json");
    showToast("JSON downloaded.");
  }

  function downloadCompetitorsCsv() {
    downloadText("koala-competitor-tracker.csv", buildCompetitorCsv(visibleCompetitors), "text/csv");
    showToast("CSV downloaded.");
  }

  function copySelectedCompetitorBrief() {
    if (!selectedCompetitor) {
      showToast("Select a competitor first.");
      return;
    }
    copyCompetitorText(buildCompetitorBrief(selectedCompetitor), "Competitor brief copied.");
  }

  function copyAllCompetitorBriefs() {
    copyCompetitorText(visibleCompetitors.map(buildCompetitorBrief).join("\n\n---\n\n"), "Visible competitor briefs copied.");
  }

  async function copyCompetitorText(text, message) {
    try {
      await navigator.clipboard.writeText(text);
      showToast(message);
    } catch {
      const fallback = document.createElement("textarea");
      fallback.value = text;
      fallback.setAttribute("readonly", "");
      fallback.style.position = "fixed";
      fallback.style.left = "-9999px";
      document.body.appendChild(fallback);
      fallback.select();
      document.execCommand("copy");
      fallback.remove();
      showToast(message);
    }
  }

  function showToast(message) {
    if (!message) return;
    setToast(message);
    window.clearTimeout(showToast.timer);
    showToast.timer = window.setTimeout(() => setToast(""), 2800);
  }

  function updateCompetitorFilter(field, value) {
    setCompetitorFilters(current => ({ ...current, [field]: value }));
  }

  function resetCompetitorFilters() {
    setCompetitorSearch("");
    setCompetitorFilters(defaultCompetitorFilters);
    setCompetitorSort({ key: "rank", direction: "asc" });
  }

  function handleCompetitorSort(key) {
    setCompetitorSort(current => {
      if (current.key === key) {
        return { key, direction: current.direction === "asc" ? "desc" : "asc" };
      }
      return { key, direction: defaultSortDirection(key) };
    });
  }

  const selectedRefreshing = selectedCompetitor ? refreshingIds.includes(selectedCompetitor.id) : false;
  const selectedIntelligenceLoading = selectedCompetitor ? intelligenceIds.includes(selectedCompetitor.id) : false;
  const selectedDiscovering = selectedCompetitor ? discoveringIds.includes(selectedCompetitor.id) : false;

  const competitorIntake = (
      <form className="competitorIntake" onSubmit={handleAddCompetitor}>
        <div className="field">
          <label htmlFor="competitorSource">App Store Tracker link or app ID</label>
          <input
            id="competitorSource"
            type="text"
            placeholder="https://www.appstoretracker.com/app/... or 6758021281"
            value={competitorSource}
            onChange={event => setCompetitorSource(event.target.value)}
            autoComplete="off"
          />
        </div>
        <div className="field countryField">
          <label htmlFor="competitorCountry">Market</label>
          <input
            id="competitorCountry"
            value={competitorCountry}
            onChange={event => setCompetitorCountry(event.target.value.toUpperCase().slice(0, 2))}
            maxLength={2}
          />
        </div>
        <button className="button primary" type="submit">
          Add app
        </button>
        <button className="button" type="button" onClick={handleBlankCompetitor}>
          New blank
        </button>
        <button className="button dark" type="button" onClick={refreshAllCompetitors} disabled={isRefreshingAll}>
          {isRefreshingAll ? "Refreshing..." : "Refresh all"}
        </button>
      </form>
  );

  if (competitorView === "profile" && selectedCompetitor) {
    return (
      <>
        <CompetitorProfilePage
          competitor={selectedCompetitor}
          selectedRefreshing={selectedRefreshing}
          selectedIntelligenceLoading={selectedIntelligenceLoading}
          selectedDiscovering={selectedDiscovering}
          onBack={() => setCompetitorView("dashboard")}
          onRefresh={refreshSelectedCompetitor}
          onDiscoverSources={discoverSelectedSources}
          onCopyBrief={copySelectedCompetitorBrief}
          onDuplicate={duplicateSelectedCompetitor}
          onDelete={deleteSelectedCompetitor}
          onResetSeeds={resetSeedCompetitors}
          onFetchMeta={fetchSelectedMetaAds}
          onFetchSocial={fetchSelectedSocial}
          onUpdateField={updateSelectedCompetitorField}
          onUpdateMarketing={updateSelectedMarketingField}
          onUpdateAds={updateSelectedAdsField}
          onUpdateSocial={updateSelectedSocialField}
        />
        <div className="toast floatingToast" role="status" aria-live="polite">
          {toast}
        </div>
      </>
    );
  }

  return (
    <>
      {competitorIntake}

      <section className="workspace competitorWorkspace">
        <section className="competitorPane" aria-label="Competitor tracker">
          <div className="boardTools competitorTools">
            <div className="trackerStats">
              <Stat value={competitorStats.total} label="Apps" />
              <Stat value={competitorStats.visible} label="Showing" />
              <Stat value={competitorStats.refreshed} label="With stats" />
              <Stat value={competitorStats.ranked} label="Cat. ranked" />
              <Stat value={competitorStats.withChannelIntel} label="Channel intel" />
              <Stat value={competitorDbStatus.includes("SQLite") ? "SQLite" : "Local"} label={competitorDbLoaded ? "Storage" : "Loading"} />
            </div>
            <div className="searchWrap competitorSearch">
              <input
                type="search"
                placeholder="Search competitors"
                value={competitorSearch}
                onChange={event => setCompetitorSearch(event.target.value)}
              />
              <button className="button" type="button" onClick={downloadCompetitorsCsv}>
                CSV
              </button>
              <button className="button" type="button" onClick={downloadCompetitorsJson}>
                JSON
              </button>
              <button className="button" type="button" onClick={copyAllCompetitorBriefs}>
                Copy briefs
              </button>
            </div>
          </div>

          <div className="competitorFilterBar" aria-label="Competitor filters">
            <Field label="Market">
              <select value={competitorFilters.country} onChange={event => updateCompetitorFilter("country", event.target.value)}>
                <option>All</option>
                {competitorFilterOptions.countries.map(country => (
                  <option key={country}>{country}</option>
                ))}
              </select>
            </Field>
            <Field label="Category rank">
              <select value={competitorFilters.rank} onChange={event => updateCompetitorFilter("rank", event.target.value)}>
                <option value="All">All category ranks</option>
                <option value="top-100">Top 100</option>
                <option value="top-200">Top 200</option>
                <option value="top-500">Top 500</option>
                <option value="unranked">No category rank</option>
              </select>
            </Field>
            <Field label="Data">
              <select value={competitorFilters.data} onChange={event => updateCompetitorFilter("data", event.target.value)}>
                <option value="All">All data</option>
                <option value="with-stats">With stats</option>
                <option value="missing-stats">Missing stats</option>
                <option value="unresolved">Unresolved ID</option>
              </select>
            </Field>
            <Field label="Channel">
              <select value={competitorFilters.channel} onChange={event => updateCompetitorFilter("channel", event.target.value)}>
                <option value="All">All channels</option>
                <option value="confirmed">Any signal</option>
                <option value="paid-ads">Paid ads</option>
                <option value="organic">Organic social</option>
                <option value="ugc">UGC / creators</option>
                <option value="needs-review">Needs review</option>
                <option value="no-evidence">No evidence</option>
              </select>
            </Field>
            <Field label="Order by">
              <select
                value={`${competitorSort.key}:${competitorSort.direction}`}
                onChange={event => {
                  const [key, direction] = event.target.value.split(":");
                  setCompetitorSort({ key, direction });
                }}
              >
                <option value="rank:asc">Category rank, high to low</option>
                <option value="rank:desc">Category rank, low to high</option>
                <option value="revenue:desc">Revenue est.</option>
                <option value="downloads:desc">Downloads est.</option>
                <option value="rating:desc">Rating</option>
                <option value="reviews:desc">Reviews</option>
                <option value="rankChange:desc">Category rank change</option>
                <option value="fetched:desc">Recently fetched</option>
                <option value="app:asc">App name</option>
              </select>
            </Field>
            <button className="button" type="button" onClick={resetCompetitorFilters}>
              Reset
            </button>
          </div>

          <div className="competitorTableWrap">
            <table className="competitorTable">
              <thead>
                <tr>
                  <SortableTh columnKey="app" label="App" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="country" label="Market" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="rank" label="Cat. rank" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="rankChange" label="Cat. chg" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="revenue" label="Revenue est." sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="downloads" label="DL est." sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="rating" label="Rating" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="channels" label="Channels" sort={competitorSort} onSort={handleCompetitorSort} />
                  <SortableTh columnKey="fetched" label="Fetched" sort={competitorSort} onSort={handleCompetitorSort} />
                </tr>
              </thead>
              <tbody>
                {visibleCompetitors.map(competitor => (
                  <tr
                    key={competitor.id}
                    className={competitor.id === selectedCompetitorId ? "selected" : ""}
                    onClick={() => setSelectedCompetitorId(competitor.id)}
                  >
                    <td>
                      <div className="appCell">
                        {competitor.iconUrl ? (
                          <img src={competitor.iconUrl} alt="" referrerPolicy="no-referrer" />
                        ) : (
                          <span className="appIconFallback">{appInitials(competitor.name)}</span>
                        )}
                        <div>
                          <strong>{competitor.name || "Untitled competitor"}</strong>
                          <span>{competitor.developer || competitor.niche || competitor.appId || "Developer TBD"}</span>
                        </div>
                      </div>
                    </td>
                    <td>{competitor.country || competitorCountry}</td>
                    <td>{formatRank(competitor.metrics.rank)}</td>
                    <td className={rankChangeClass(competitor.metrics.rankChange)}>{formatRankChange(competitor.metrics.rankChange)}</td>
                    <td>{formatCurrencyEstimate(competitor.metrics.revenueEstimate, competitor.metrics.revenueCurrency)}</td>
                    <td>{formatCountEstimate(competitor.metrics.downloadsEstimate)}</td>
                    <td>
                      <span className="ratingCell">
                        {formatRating(competitor.metrics.rating)}
                        <small>{formatCompact(competitor.metrics.ratingCount)}</small>
                      </span>
                    </td>
                    <td>
                      <ChannelTags marketing={competitor.marketing} />
                    </td>
                    <td>{formatShortDate(competitor.fetchedAt)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>

        <aside className="editor competitorEditor" aria-label="Selected competitor editor">
          <div className="editorHead">
            <h2>{selectedCompetitor ? selectedCompetitor.name || "Untitled competitor" : "Competitor details"}</h2>
            <div className="editorActions">
              <button className="button dark" type="button" onClick={refreshSelectedCompetitor} disabled={!selectedCompetitor || selectedRefreshing}>
                {selectedRefreshing ? "Fetching..." : "Refresh stats"}
              </button>
              <button className="button" type="button" onClick={copySelectedCompetitorBrief}>
                Copy brief
              </button>
              <button className="button" type="button" onClick={resetSeedCompetitors}>
                Reset seeds
              </button>
            </div>
            <div className="toast" role="status" aria-live="polite">
              {toast}
            </div>
          </div>

          <CompetitorOutlinePanel
            competitor={selectedCompetitor}
            dbStatus={competitorDbStatus}
            onOpenProfile={() => setCompetitorView("profile")}
            onRefresh={refreshSelectedCompetitor}
            onCopyBrief={copySelectedCompetitorBrief}
            selectedRefreshing={selectedRefreshing}
          />

          {selectedCompetitor ? (
            <div className="editorBody">
              <div className="metadataPreview competitorPreview">
                {selectedCompetitor.iconUrl ? (
                  <img src={selectedCompetitor.iconUrl} alt="" referrerPolicy="no-referrer" />
                ) : (
                  <div className="emptyThumb">{appInitials(selectedCompetitor.name)}</div>
                )}
                <div>
                  <strong>{selectedCompetitor.developer || "Developer TBD"}</strong>
                  <span>{selectedCompetitor.category || selectedCompetitor.niche || "Category TBD"}</span>
                  <div className="linkActions">
                    {selectedCompetitor.trackerUrl || selectedCompetitor.sourceUrl ? (
                      <a className="inlineButton" href={selectedCompetitor.trackerUrl || selectedCompetitor.sourceUrl} target="_blank" rel="noreferrer">
                        App Store Tracker
                      </a>
                    ) : null}
                    {selectedCompetitor.appStoreUrl ? (
                      <a className="inlineButton" href={selectedCompetitor.appStoreUrl} target="_blank" rel="noreferrer">
                        App Store
                      </a>
                    ) : null}
                  </div>
                </div>
              </div>

              <div className="metricGrid">
                <Metric value={formatRank(selectedCompetitor.metrics.rank)} label={`${selectedCompetitor.country || "US"} category rank`} />
                <Metric value={formatRankChange(selectedCompetitor.metrics.rankChange)} label="Category rank change" tone={rankTone(selectedCompetitor.metrics.rankChange)} />
                <Metric
                  value={formatCurrencyEstimate(selectedCompetitor.metrics.revenueEstimate, selectedCompetitor.metrics.revenueCurrency)}
                  label="Revenue est."
                />
                <Metric value={formatCountEstimate(selectedCompetitor.metrics.downloadsEstimate)} label="DL est." />
                <Metric value={formatRating(selectedCompetitor.metrics.rating)} label="Rating" />
                <Metric value={formatCompact(selectedCompetitor.metrics.ratingCount)} label="Reviews" />
                <Metric value={formatCompact(selectedCompetitor.ads.count)} label="Meta ads" />
                <Metric value={formatCompact(selectedCompetitor.social.instagram.count)} label="IG posts" />
                <Metric value={formatCompact(selectedCompetitor.social.tiktok.count)} label="TikTok posts" />
              </div>

              <Field label="Name">
                <input value={selectedCompetitor.name || ""} onChange={event => updateSelectedCompetitorField("name", event.target.value)} />
              </Field>
              <div className="twoCol">
                <Field label="App Store ID">
                  <input value={selectedCompetitor.appId || ""} onChange={event => updateSelectedCompetitorField("appId", event.target.value)} />
                </Field>
                <Field label="Market">
                  <input
                    value={selectedCompetitor.country || ""}
                    onChange={event => updateSelectedCompetitorField("country", event.target.value.toUpperCase().slice(0, 2))}
                    maxLength={2}
                  />
                </Field>
              </div>
              <Field label="App Store Tracker URL">
                <input value={selectedCompetitor.sourceUrl || ""} onChange={event => updateSelectedCompetitorField("sourceUrl", event.target.value)} />
              </Field>
              <Field label="Niche">
                <input value={selectedCompetitor.niche || ""} onChange={event => updateSelectedCompetitorField("niche", event.target.value)} />
              </Field>

              <div className="threeCol">
                <Field label="Paid ads">
                  <select value={selectedCompetitor.marketing.paidAds} onChange={event => updateSelectedMarketingField("paidAds", event.target.value)}>
                    {marketingStatuses.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="Organic">
                  <select
                    value={selectedCompetitor.marketing.organicSocial}
                    onChange={event => updateSelectedMarketingField("organicSocial", event.target.value)}
                  >
                    {marketingStatuses.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="UGC">
                  <select value={selectedCompetitor.marketing.ugcCreators} onChange={event => updateSelectedMarketingField("ugcCreators", event.target.value)}>
                    {marketingStatuses.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
              </div>

              <section className="intelligenceBlock">
                <div className="sectionLabel">Campaign intelligence</div>
                <div className="twoCol">
                  <Field label="Meta search term">
                    <input
                      value={selectedCompetitor.ads.metaSearchTerm || ""}
                      onChange={event => updateSelectedAdsField("metaSearchTerm", event.target.value)}
                    />
                  </Field>
                  <Field label="Meta Page IDs">
                    <input
                      value={selectedCompetitor.ads.metaPageIds || ""}
                      onChange={event => updateSelectedAdsField("metaPageIds", event.target.value)}
                      placeholder="Comma-separated Facebook Page IDs"
                    />
                  </Field>
                </div>
                <div className="threeCol">
                  <Field label="Ad status">
                    <select value={selectedCompetitor.ads.activeStatus || "ACTIVE"} onChange={event => updateSelectedAdsField("activeStatus", event.target.value)}>
                      {["ACTIVE", "ALL", "INACTIVE"].map(option => (
                        <option key={option}>{option}</option>
                      ))}
                    </select>
                  </Field>
                  <Field label="Media">
                    <select value={selectedCompetitor.ads.mediaType || "ALL"} onChange={event => updateSelectedAdsField("mediaType", event.target.value)}>
                      {["ALL", "IMAGE", "VIDEO", "MEME", "NONE"].map(option => (
                        <option key={option}>{option}</option>
                      ))}
                    </select>
                  </Field>
                  <Field label="Platforms">
                    <input
                      value={selectedCompetitor.ads.publisherPlatforms || ""}
                      onChange={event => updateSelectedAdsField("publisherPlatforms", event.target.value)}
                    />
                  </Field>
                </div>
                <div className="editorActions">
                  <button className="button dark" type="button" onClick={fetchSelectedMetaAds} disabled={selectedIntelligenceLoading}>
                    {selectedIntelligenceLoading ? "Fetching..." : "Fetch Meta"}
                  </button>
                </div>

                <div className="twoCol">
                  <Field label="Instagram profile URL">
                    <input
                      value={selectedCompetitor.social.instagramUrl || ""}
                      onChange={event => updateSelectedSocialField("instagramUrl", event.target.value)}
                      placeholder="https://www.instagram.com/..."
                    />
                  </Field>
                  <Field label="TikTok profile URL">
                    <input
                      value={selectedCompetitor.social.tiktokUrl || ""}
                      onChange={event => updateSelectedSocialField("tiktokUrl", event.target.value)}
                      placeholder="https://www.tiktok.com/@..."
                    />
                  </Field>
                </div>
                <div className="twoCol">
                  <Field label="Instagram actor ID">
                    <input
                      value={selectedCompetitor.social.instagramActorId || ""}
                      onChange={event => updateSelectedSocialField("instagramActorId", event.target.value)}
                      placeholder="Override APIFY_INSTAGRAM_ACTOR_ID"
                    />
                  </Field>
                  <Field label="TikTok actor ID">
                    <input
                      value={selectedCompetitor.social.tiktokActorId || ""}
                      onChange={event => updateSelectedSocialField("tiktokActorId", event.target.value)}
                      placeholder="Override APIFY_TIKTOK_ACTOR_ID"
                    />
                  </Field>
                </div>
                <div className="twoCol">
                  <Field label="Instagram input JSON">
                    <textarea
                      className="compactTextarea"
                      value={selectedCompetitor.social.instagramInputJson || ""}
                      onChange={event => updateSelectedSocialField("instagramInputJson", event.target.value)}
                    />
                  </Field>
                  <Field label="TikTok input JSON">
                    <textarea
                      className="compactTextarea"
                      value={selectedCompetitor.social.tiktokInputJson || ""}
                      onChange={event => updateSelectedSocialField("tiktokInputJson", event.target.value)}
                    />
                  </Field>
                </div>
                <div className="editorActions">
                  <button className="button" type="button" onClick={() => fetchSelectedSocial("instagram")} disabled={selectedIntelligenceLoading}>
                    {selectedIntelligenceLoading ? "Fetching..." : "Fetch IG"}
                  </button>
                  <button className="button" type="button" onClick={() => fetchSelectedSocial("tiktok")} disabled={selectedIntelligenceLoading}>
                    {selectedIntelligenceLoading ? "Fetching..." : "Fetch TikTok"}
                  </button>
                </div>

                <IntelligenceCards competitor={selectedCompetitor} />
              </section>

              <Field label="Evidence URLs">
                <textarea
                  value={selectedCompetitor.marketing.evidenceUrls || ""}
                  onChange={event => updateSelectedMarketingField("evidenceUrls", event.target.value)}
                />
              </Field>
              <Field label="Marketing notes">
                <textarea
                  value={selectedCompetitor.marketing.notes || ""}
                  onChange={event => updateSelectedMarketingField("notes", event.target.value)}
                />
              </Field>
              <Field label="Positioning notes">
                <textarea value={selectedCompetitor.positioningNotes || ""} onChange={event => updateSelectedCompetitorField("positioningNotes", event.target.value)} />
              </Field>
              <Field label="Koala opportunity">
                <textarea value={selectedCompetitor.koalaOpportunity || ""} onChange={event => updateSelectedCompetitorField("koalaOpportunity", event.target.value)} />
              </Field>

              {selectedCompetitor.topCountries?.length ? (
                <div className="countryRanks">
                  <span>Top category ranks by country</span>
                  <div>
                    {selectedCompetitor.topCountries.slice(0, 8).map(country => (
                      <strong key={`${country.countryCode}-${country.rank}`}>
                        {country.countryCode} {formatRank(country.rank)}
                      </strong>
                    ))}
                  </div>
                </div>
              ) : null}

              {selectedCompetitor.screenshots?.length ? (
                <div className="screenshotStrip">
                  {selectedCompetitor.screenshots.slice(0, 5).map(url => (
                    <img key={url} src={url} alt="" referrerPolicy="no-referrer" loading="lazy" />
                  ))}
                </div>
              ) : null}

              {selectedCompetitor.warnings?.length ? (
                <div className="warningBox">
                  {selectedCompetitor.warnings.map(warning => (
                    <p key={warning}>{warning}</p>
                  ))}
                </div>
              ) : null}

              <div className="editorActions">
                <button className="button" type="button" onClick={duplicateSelectedCompetitor}>
                  Duplicate
                </button>
                <button className="button warn" type="button" onClick={deleteSelectedCompetitor}>
                  Delete
                </button>
              </div>

              <Field label="Structured competitor brief">
                <textarea className="brief" readOnly value={buildCompetitorBrief(selectedCompetitor)} />
              </Field>
            </div>
          ) : (
            <div className="emptyState">Select a competitor or add an app.</div>
          )}
        </aside>
      </section>
    </>
  );
}

function SortableTh({ columnKey, label, sort, onSort }) {
  const active = sort.key === columnKey;
  return (
    <th aria-sort={active ? (sort.direction === "asc" ? "ascending" : "descending") : "none"}>
      <button className={`sortHeader${active ? " active" : ""}`} type="button" onClick={() => onSort(columnKey)}>
        <span>{label}</span>
        <span className="sortMark" aria-hidden="true">
          {active ? (sort.direction === "asc" ? "^" : "v") : ""}
        </span>
      </button>
    </th>
  );
}

function CompetitorOutlinePanel({ competitor, dbStatus, onOpenProfile, onRefresh, onCopyBrief, selectedRefreshing }) {
  if (!competitor) {
    return <div className="outlinePanel emptyState">Select a competitor to see its profile outline.</div>;
  }

  const metrics = competitor.metrics || {};
  const outlineItems = [
    {
      title: "Overview",
      meta: competitor.developer || competitor.niche || competitor.category || "Needs profile context",
      body: competitor.positioningNotes || "Positioning notes are empty."
    },
    {
      title: "App Store category momentum",
      meta: `Category ${formatRank(metrics.rank)} ${formatRankChange(metrics.rankChange)}`,
      body: `${formatCurrencyEstimate(metrics.revenueEstimate, metrics.revenueCurrency)} revenue est. | ${formatCountEstimate(metrics.downloadsEstimate)} downloads est.`
    },
    {
      title: "Campaign intelligence",
      meta: `${formatCompact(competitor.ads?.count)} Meta | ${formatCompact(competitor.social?.instagram?.count)} IG | ${formatCompact(competitor.social?.tiktok?.count)} TT`,
      body: firstAvailable([
        formatList(competitor.ads?.summary?.hooks, 2),
        formatList(competitor.social?.instagram?.summary?.topHooks, 2),
        formatList(competitor.social?.tiktok?.summary?.topHooks, 2),
        "No fetched hooks yet."
      ])
    },
    {
      title: "Koala opportunity",
      meta: competitor.marketing?.paidAds || "Unknown channel read",
      body: competitor.koalaOpportunity || "Opportunity notes are empty."
    }
  ];

  return (
    <div className="outlinePanel">
      <div className="outlineHeader">
        <div>
          <span>Profile outline</span>
          <strong>{competitor.name || "Untitled competitor"}</strong>
        </div>
        <ChannelTags marketing={competitor.marketing} />
      </div>
      <div className="outlineActions">
        <button className="button dark" type="button" onClick={onOpenProfile}>
          Open profile
        </button>
        <button className="button" type="button" onClick={onRefresh} disabled={selectedRefreshing}>
          {selectedRefreshing ? "Fetching..." : "Refresh"}
        </button>
        <button className="button" type="button" onClick={onCopyBrief}>
          Copy brief
        </button>
      </div>
      <div className="outlineList">
        {outlineItems.map(item => (
          <article key={item.title}>
            <span>{item.title}</span>
            <strong>{item.meta}</strong>
            <p>{item.body}</p>
          </article>
        ))}
      </div>
      <div className="outlineFooter">
        <span>{dbStatus}</span>
        <span>{formatShortDate(competitor.updatedAt)} updated</span>
      </div>
    </div>
  );
}

function CompetitorProfilePage({
  competitor,
  selectedRefreshing,
  selectedIntelligenceLoading,
  selectedDiscovering,
  onBack,
  onRefresh,
  onDiscoverSources,
  onCopyBrief,
  onDuplicate,
  onDelete,
  onResetSeeds,
  onFetchMeta,
  onFetchSocial,
  onUpdateField,
  onUpdateMarketing,
  onUpdateAds,
  onUpdateSocial
}) {
  const metrics = competitor.metrics || {};
  return (
    <section className="competitorProfile">
      <div className="profileTopbar">
        <button className="button" type="button" onClick={onBack}>
          Back to dashboard
        </button>
        <div className="editorActions">
          <button className="button dark" type="button" onClick={onRefresh} disabled={selectedRefreshing}>
            {selectedRefreshing ? "Fetching..." : "Refresh stats"}
          </button>
          <button className="button" type="button" onClick={onDiscoverSources} disabled={selectedDiscovering}>
            {selectedDiscovering ? "Searching..." : "Discover sources"}
          </button>
          <button className="button" type="button" onClick={onCopyBrief}>
            Copy brief
          </button>
          <button className="button" type="button" onClick={onResetSeeds}>
            Reset seeds
          </button>
        </div>
      </div>

      <header className="profileHero">
        {competitor.iconUrl ? (
          <img src={competitor.iconUrl} alt="" referrerPolicy="no-referrer" />
        ) : (
          <div className="profileIconFallback">{appInitials(competitor.name)}</div>
        )}
        <div>
          <div className="profileEyebrow">{competitor.developer || competitor.category || competitor.niche || "Competitor profile"}</div>
          <h2>{competitor.name || "Untitled competitor"}</h2>
          <div className="profileMetaRow">
            <span>{competitor.niche || "Niche TBD"}</span>
            <span>{competitor.country || "US"}</span>
            <span>{formatShortDate(competitor.fetchedAt)} stats</span>
          </div>
          <div className="linkActions">
            {competitor.trackerUrl || competitor.sourceUrl ? (
              <a className="inlineButton" href={competitor.trackerUrl || competitor.sourceUrl} target="_blank" rel="noreferrer">
                App Store Tracker
              </a>
            ) : null}
            {competitor.appStoreUrl ? (
              <a className="inlineButton" href={competitor.appStoreUrl} target="_blank" rel="noreferrer">
                App Store
              </a>
            ) : null}
          </div>
        </div>
        <div className="profileChannelRead">
          <span>Channel read</span>
          <ChannelTags marketing={competitor.marketing} />
        </div>
      </header>

      <div className="metricGrid profileMetricGrid">
        <Metric value={formatRank(metrics.rank)} label={`${competitor.country || "US"} category rank`} />
        <Metric value={formatRankChange(metrics.rankChange)} label="Category rank change" tone={rankTone(metrics.rankChange)} />
        <Metric value={formatCurrencyEstimate(metrics.revenueEstimate, metrics.revenueCurrency)} label="Revenue est." />
        <Metric value={formatCountEstimate(metrics.downloadsEstimate)} label="DL est." />
        <Metric value={formatRating(metrics.rating)} label="Rating" />
        <Metric value={formatCompact(metrics.ratingCount)} label="Reviews" />
        <Metric value={formatCompact(competitor.ads.count)} label="Meta ads" />
        <Metric value={formatCompact(competitor.social.instagram.count)} label="IG posts" />
        <Metric value={formatCompact(competitor.social.tiktok.count)} label="TikTok posts" />
      </div>

      <section className="profileSection">
        <div className="profileSectionHead">
          <div>
            <span>Dashboard outline</span>
            <h3>What this profile is tracking</h3>
          </div>
        </div>
        <div className="profileOutlineGrid">
          <OutlineCard title="Overview" body={competitor.positioningNotes || "Positioning and audience notes."} />
          <OutlineCard title="App Store" body={`Category rank, estimated revenue, downloads, reviews, screenshots, and country-level category ranks.`} />
          <OutlineCard title="Paid ads" body={`${formatCompact(competitor.ads.count)} Meta ads fetched; hooks and snapshots live below.`} />
          <OutlineCard title="Organic social" body={`${formatCompact(competitor.social.instagram.count)} IG posts and ${formatCompact(competitor.social.tiktok.count)} TikTok posts sampled.`} />
          <OutlineCard title="Koala angle" body={competitor.koalaOpportunity || "Opportunity notes and scaling ideas."} />
        </div>
      </section>

      <div className="profileGrid">
        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>Record</span>
              <h3>App profile</h3>
            </div>
          </div>
          <div className="factGrid">
            <Fact label="App Store ID" value={competitor.appId || "TBD"} />
            <Fact label="Developer" value={competitor.developer || "TBD"} />
            <Fact label="Category" value={competitor.category || competitor.niche || "TBD"} />
            <Fact label="Market" value={competitor.country || "US"} />
            <Fact label="Content rating" value={competitor.contentRating || "TBD"} />
            <Fact label="Current version" value={formatShortDate(competitor.currentVersionReleaseDate)} />
          </div>
        </section>

        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>Automated read</span>
              <h3>Marketing channels</h3>
            </div>
          </div>
          <AutomatedChannelRead competitor={competitor} />
        </section>
      </div>

      <section className="profileSection">
        <div className="profileSectionHead">
          <div>
            <span>Campaign intelligence</span>
            <h3>Fetch setup</h3>
          </div>
          <div className="editorActions">
            <button className="button" type="button" onClick={onDiscoverSources} disabled={selectedDiscovering}>
              {selectedDiscovering ? "Searching..." : "Discover sources"}
            </button>
            <button className="button dark" type="button" onClick={onFetchMeta} disabled={selectedIntelligenceLoading}>
              {selectedIntelligenceLoading ? "Fetching..." : "Fetch Meta"}
            </button>
            <button className="button" type="button" onClick={() => onFetchSocial("instagram")} disabled={selectedIntelligenceLoading}>
              Fetch IG
            </button>
            <button className="button" type="button" onClick={() => onFetchSocial("tiktok")} disabled={selectedIntelligenceLoading}>
              Fetch TikTok
            </button>
          </div>
        </div>

        <div className="sourceStatusGrid">
          <SourceStatus
            title="Meta search"
            value={competitor.ads.metaSearchTerm || competitor.name}
            detail={firstAvailable([
              competitor.sourceDiscovery?.meta?.facebookUrl,
              formatList(competitor.ads.summary?.pageNames),
              "Searches by app name unless Page IDs are set."
            ])}
          />
          <SourceStatus
            title="Instagram source"
            value={competitor.social.instagramUrl || "No profile URL"}
            detail={sourceDetail(competitor.sourceDiscovery?.instagram, `${formatCompact(competitor.social.instagram.count)} posts fetched`)}
          />
          <SourceStatus
            title="TikTok source"
            value={competitor.social.tiktokUrl || "No profile URL"}
            detail={sourceDetail(competitor.sourceDiscovery?.tiktok, `${formatCompact(competitor.social.tiktok.count)} posts fetched`)}
          />
        </div>

        <details className="advancedSources">
          <summary>Advanced source overrides</summary>
          <div className="profileGrid">
            <div className="setupPanel">
              <div className="twoCol">
                <Field label="Meta search term">
                  <input value={competitor.ads.metaSearchTerm || ""} onChange={event => onUpdateAds("metaSearchTerm", event.target.value)} />
                </Field>
                <Field label="Meta Page IDs">
                  <input value={competitor.ads.metaPageIds || ""} onChange={event => onUpdateAds("metaPageIds", event.target.value)} />
                </Field>
              </div>
              <div className="threeCol">
                <Field label="Ad status">
                  <select value={competitor.ads.activeStatus || "ACTIVE"} onChange={event => onUpdateAds("activeStatus", event.target.value)}>
                    {["ACTIVE", "ALL", "INACTIVE"].map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="Media">
                  <select value={competitor.ads.mediaType || "ALL"} onChange={event => onUpdateAds("mediaType", event.target.value)}>
                    {["ALL", "IMAGE", "VIDEO", "MEME", "NONE"].map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="Platforms">
                  <input value={competitor.ads.publisherPlatforms || ""} onChange={event => onUpdateAds("publisherPlatforms", event.target.value)} />
                </Field>
              </div>
            </div>
            <div className="setupPanel">
              <div className="twoCol">
                <Field label="Instagram profile URL">
                  <input value={competitor.social.instagramUrl || ""} onChange={event => onUpdateSocial("instagramUrl", event.target.value)} />
                </Field>
                <Field label="TikTok profile URL">
                  <input value={competitor.social.tiktokUrl || ""} onChange={event => onUpdateSocial("tiktokUrl", event.target.value)} />
                </Field>
              </div>
              <div className="twoCol">
                <Field label="Instagram actor ID">
                  <input value={competitor.social.instagramActorId || ""} onChange={event => onUpdateSocial("instagramActorId", event.target.value)} />
                </Field>
                <Field label="TikTok actor ID">
                  <input value={competitor.social.tiktokActorId || ""} onChange={event => onUpdateSocial("tiktokActorId", event.target.value)} />
                </Field>
              </div>
              <div className="twoCol">
                <Field label="Instagram input JSON">
                  <textarea className="compactTextarea" value={competitor.social.instagramInputJson || ""} onChange={event => onUpdateSocial("instagramInputJson", event.target.value)} />
                </Field>
                <Field label="TikTok input JSON">
                  <textarea className="compactTextarea" value={competitor.social.tiktokInputJson || ""} onChange={event => onUpdateSocial("tiktokInputJson", event.target.value)} />
                </Field>
              </div>
            </div>
          </div>
        </details>
      </section>

      <section className="profileSection">
        <div className="profileSectionHead">
          <div>
            <span>Creative evidence</span>
            <h3>Ads, hooks, and post formats</h3>
          </div>
        </div>
        <IntelligenceCards competitor={competitor} />
        <EvidenceDeck competitor={competitor} />
      </section>

      <div className="profileGrid">
        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>Strategy</span>
              <h3>Koala notes</h3>
            </div>
          </div>
          <div className="readoutStack">
            <ReadoutCard title="Positioning" body={competitor.positioningNotes || "No positioning summary generated yet."} />
            <ReadoutCard title="Koala opportunity" body={competitor.koalaOpportunity || "No Koala opportunity summary generated yet."} />
            <ReadoutCard title="Evidence URLs" body={competitor.marketing.evidenceUrls || "Evidence links will be captured from fetched ads and posts."} />
          </div>
          <div className="editorActions">
            <button className="button" type="button" onClick={onDuplicate}>
              Duplicate
            </button>
            <button className="button warn" type="button" onClick={onDelete}>
              Delete
            </button>
          </div>
        </section>

        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>Export</span>
              <h3>Structured brief</h3>
            </div>
            <button className="button" type="button" onClick={onCopyBrief}>
              Copy brief
            </button>
          </div>
          <pre className="briefPreview">{buildCompetitorBrief(competitor)}</pre>
        </section>
      </div>

      {competitor.topCountries?.length ? (
        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>App Store</span>
              <h3>Top category ranks by country</h3>
            </div>
          </div>
          <div className="countryRanks profileCountryRanks">
            <div>
              {competitor.topCountries.slice(0, 12).map(country => (
                <strong key={`${country.countryCode}-${country.rank}`}>
                  {country.countryCode} {formatRank(country.rank)}
                </strong>
              ))}
            </div>
          </div>
        </section>
      ) : null}

      {competitor.screenshots?.length ? (
        <section className="profileSection">
          <div className="profileSectionHead">
            <div>
              <span>App Store</span>
              <h3>Screenshots</h3>
            </div>
          </div>
          <div className="screenshotStrip profileScreenshotStrip">
            {competitor.screenshots.slice(0, 8).map(url => (
              <img key={url} src={url} alt="" referrerPolicy="no-referrer" loading="lazy" />
            ))}
          </div>
        </section>
      ) : null}
    </section>
  );
}

function OutlineCard({ title, body }) {
  return (
    <article className="outlineCard">
      <span>{title}</span>
      <p>{body}</p>
    </article>
  );
}

function Fact({ label, value }) {
  return (
    <article className="factItem">
      <span>{label}</span>
      <strong>{value || "TBD"}</strong>
    </article>
  );
}

function AutomatedChannelRead({ competitor }) {
  const rows = [
    {
      title: "Paid ads",
      status: competitor.marketing?.paidAds || "Unknown",
      detail: `${formatCompact(competitor.ads?.count)} active Meta ads fetched`
    },
    {
      title: "Organic social",
      status: competitor.marketing?.organicSocial || "Unknown",
      detail: `${formatCompact(competitor.social?.instagram?.count)} IG posts | ${formatCompact(competitor.social?.tiktok?.count)} TikTok posts`
    },
    {
      title: "UGC / creators",
      status: competitor.marketing?.ugcCreators || "Unknown",
      detail: creatorSignal(competitor)
    }
  ];

  return (
    <div className="autoReadGrid">
      {rows.map(row => (
        <article key={row.title} className="autoReadCard">
          <div>
            <span>{row.title}</span>
            <strong>{row.status}</strong>
          </div>
          <p>{row.detail}</p>
        </article>
      ))}
    </div>
  );
}

function SourceStatus({ title, value, detail }) {
  return (
    <article className="sourceStatusCard">
      <span>{title}</span>
      <strong>{value || "TBD"}</strong>
      <p>{detail || "Not fetched yet."}</p>
    </article>
  );
}

function ReadoutCard({ title, body }) {
  return (
    <article className="readoutCard">
      <span>{title}</span>
      <p>{body}</p>
    </article>
  );
}

function creatorSignal(competitor) {
  const hooks = [
    ...(competitor.social?.instagram?.summary?.topHooks || []),
    ...(competitor.social?.tiktok?.summary?.topHooks || [])
  ];
  if (!hooks.length) return "No creator-style samples fetched yet.";
  return "Derived from sampled organic hooks and formats.";
}

function EvidenceDeck({ competitor }) {
  return (
    <div className="evidenceDeck">
      <EvidenceColumn
        title="Meta ads"
        items={(competitor.ads?.items || []).slice(0, 8).map(ad => ({
          key: ad.id || ad.snapshotUrl,
          url: ad.snapshotUrl,
          label: ad.pageName || "Meta ad",
          meta: formatList(ad.platforms) || formatShortDate(ad.startAt),
          body: ad.hook || ad.title || ad.body || "Creative copy TBD"
        }))}
      />
      <EvidenceColumn title="Instagram" items={socialEvidenceItems(competitor.social?.instagram)} />
      <EvidenceColumn title="TikTok" items={socialEvidenceItems(competitor.social?.tiktok)} />
    </div>
  );
}

function EvidenceColumn({ title, items }) {
  return (
    <article className="evidenceColumn">
      <div className="intelCardHead">
        <h3>{title}</h3>
        <span>{items.length}</span>
      </div>
      <div className="evidenceList">
        {items.length ? (
          items.map(item => (
            <a key={item.key || item.url || item.body} href={item.url || "#"} target="_blank" rel="noreferrer">
              <span>{item.label}</span>
              <strong>{item.body}</strong>
              <small>{item.meta || "Details TBD"}</small>
            </a>
          ))
        ) : (
          <div className="emptyEvidence">No samples fetched yet.</div>
        )}
      </div>
    </article>
  );
}

function socialEvidenceItems(snapshot = {}) {
  return (snapshot.posts || []).slice(0, 8).map(post => ({
    key: post.id || post.url || post.caption,
    url: post.url,
    label: post.format || "post",
    meta: [
      toNullableNumber(post.views) !== null ? `${formatCompact(post.views)} views` : "",
      toNullableNumber(post.likes) !== null ? `${formatCompact(post.likes)} likes` : "",
      (post.hashtags || []).slice(0, 3).map(tag => `#${tag}`).join(" ")
    ]
      .filter(Boolean)
      .join(" | "),
    body: post.hook || post.caption || "Caption TBD"
  }));
}

function Metric({ value, label, tone = "" }) {
  return (
    <div className={`metric ${tone}`}>
      <strong>{value || "TBD"}</strong>
      <span>{label}</span>
    </div>
  );
}

function ChannelTags({ marketing }) {
  const channels = [
    ["Ads", marketing?.paidAds],
    ["Org", marketing?.organicSocial],
    ["UGC", marketing?.ugcCreators]
  ];
  return (
    <div className="channelTags">
      {channels.map(([label, status]) => (
        <span key={label} className={`channelTag ${channelClass(status)}`}>
          {label}
        </span>
      ))}
    </div>
  );
}

function IntelligenceCards({ competitor }) {
  const ads = competitor.ads || {};
  return (
    <div className="intelligenceGrid">
      <article className="intelCard">
        <div className="intelCardHead">
          <h3>Meta ads</h3>
          <span>{formatShortDate(ads.fetchedAt)}</span>
        </div>
        <strong>{formatCompact(ads.count)}</strong>
        <p>{formatList(ads.summary?.platforms) || "Platforms TBD"}</p>
        <TagList values={ads.summary?.hooks || []} />
        <div className="sourceList">
          {(ads.items || []).slice(0, 3).map(ad => (
            <a key={ad.id || ad.snapshotUrl} href={ad.snapshotUrl || "#"} target="_blank" rel="noreferrer">
              <span>{ad.pageName || "Meta ad"}</span>
              <small>{ad.hook || ad.title || ad.body || "Creative copy TBD"}</small>
            </a>
          ))}
        </div>
      </article>
      <SocialIntelCard title="Instagram" snapshot={competitor.social?.instagram} />
      <SocialIntelCard title="TikTok" snapshot={competitor.social?.tiktok} />
    </div>
  );
}

function SocialIntelCard({ title, snapshot = {} }) {
  return (
    <article className="intelCard">
      <div className="intelCardHead">
        <h3>{title}</h3>
        <span>{formatShortDate(snapshot.fetchedAt)}</span>
      </div>
      <strong>{formatCompact(snapshot.count)}</strong>
      <p>{formatFormatCounts(snapshot.summary?.formatCounts) || "Formats TBD"}</p>
      <TagList values={(snapshot.summary?.topHashtags || []).map(tag => `#${tag.label}`)} />
      <div className="sourceList">
        {(snapshot.posts || []).slice(0, 3).map(post => (
          <a key={post.id || post.url || post.caption} href={post.url || "#"} target="_blank" rel="noreferrer">
            <span>{post.format || "post"}</span>
            <small>{post.hook || post.caption || "Caption TBD"}</small>
          </a>
        ))}
      </div>
    </article>
  );
}

function TagList({ values = [] }) {
  const cleanValues = values.filter(Boolean).slice(0, 5);
  if (!cleanValues.length) return <div className="tagList empty">No sample yet</div>;
  return (
    <div className="tagList">
      {cleanValues.map(value => (
        <span key={value}>{value}</span>
      ))}
    </div>
  );
}

function Stat({ value, label }) {
  return (
    <div className="stat">
      <strong>{value}</strong>
      <span>{label}</span>
    </div>
  );
}

function Field({ label, children }) {
  return (
    <label className="field">
      <span>{label}</span>
      {children}
    </label>
  );
}

function createIdea({ sourceUrl = "", hook = "", metadata = null, count = 0 }) {
  const parsed = parseSource(sourceUrl);
  const idea = {
    id: makeId(),
    sourceUrl,
    platform: parsed.platform,
    title: parsed.title || `${parsed.platform} idea`,
    creator: "",
    hook,
    format: "POV",
    angle: "",
    cta: "",
    status: "Inbox",
    description: "",
    notes: "",
    thumbnailUrl: "",
    hashtags: [],
    musicTitle: "",
    metadataSource: "manual",
    metadataWarnings: [],
    x: 64 + (count % 4) * 290,
    y: 92 + Math.floor(count / 4) * 190,
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };

  return metadata ? applyMetadataToIdea(idea, metadata, { keepManualHook: Boolean(hook) }) : idea;
}

function applyMetadataToIdea(idea, metadata, { keepManualHook = false } = {}) {
  const title = metadata.title || metadata.description || idea.title;
  const hook = keepManualHook && idea.hook ? idea.hook : metadata.hookSuggestion || metadata.description || idea.hook;
  return {
    ...idea,
    platform: metadata.platform || idea.platform,
    title: title || idea.title,
    creator: metadata.authorName || idea.creator,
    hook,
    format: metadata.formatSuggestion || idea.format,
    description: metadata.description || idea.description,
    thumbnailUrl: metadata.thumbnailUrl || idea.thumbnailUrl,
    hashtags: metadata.hashtags?.length ? metadata.hashtags : idea.hashtags,
    musicTitle: metadata.musicTitle || idea.musicTitle,
    metadataSource: metadata.source || "metadata",
    metadataWarnings: metadata.warnings || [],
    angle:
      idea.angle ||
      (hook
        ? `Recreate this pattern around Koala's tiny bedtime win: ${hook}`
        : "Map the reference structure to Koala's tonight plan -> sleep mode -> morning review loop."),
    notes:
      idea.notes ||
      [
        metadata.authorName ? `Creator: ${metadata.authorName}` : "",
        metadata.providerName ? `Provider: ${metadata.providerName}` : "",
        metadata.musicTitle ? `Sound: ${metadata.musicTitle}` : ""
      ]
        .filter(Boolean)
        .join("\n")
  };
}

function normalizeIdea(idea, index) {
  return {
    id: idea.id || makeId(),
    sourceUrl: idea.sourceUrl || "",
    platform: idea.platform || "Web",
    title: idea.title || "Untitled idea",
    creator: idea.creator || "",
    hook: idea.hook || "",
    format: idea.format || "POV",
    angle: idea.angle || "",
    cta: idea.cta || "",
    status: idea.status || "Inbox",
    description: idea.description || "",
    notes: idea.notes || "",
    thumbnailUrl: idea.thumbnailUrl || "",
    hashtags: Array.isArray(idea.hashtags) ? idea.hashtags : splitTags(idea.hashtags),
    musicTitle: idea.musicTitle || "",
    metadataSource: idea.metadataSource || "manual",
    metadataWarnings: Array.isArray(idea.metadataWarnings) ? idea.metadataWarnings : [],
    x: Number.isFinite(idea.x) ? idea.x : 64 + (index % 4) * 290,
    y: Number.isFinite(idea.y) ? idea.y : 92 + Math.floor(index / 4) * 190,
    createdAt: idea.createdAt || new Date().toISOString(),
    updatedAt: idea.updatedAt || new Date().toISOString()
  };
}

function parseSource(value) {
  if (!value) return { platform: "Web", title: "" };
  try {
    const url = new URL(value);
    const host = url.hostname.replace(/^www\./, "");
    const path = url.pathname.toLowerCase();
    if (host.includes("tiktok.com")) {
      const handle = url.pathname.split("/").find(part => part.startsWith("@"));
      return { platform: "TikTok", title: handle ? `TikTok ${handle}` : "TikTok idea" };
    }
    if (host.includes("instagram.com")) {
      const kind = path.includes("/reel/") || path.includes("/reels/") ? "Instagram Reel" : "Instagram";
      return { platform: kind, title: `${kind} idea` };
    }
    if (host.includes("youtube.com") || host.includes("youtu.be")) {
      return { platform: "YouTube", title: "YouTube idea" };
    }
    return { platform: "Web", title: host || "Web idea" };
  } catch {
    return { platform: "Web", title: "Pasted idea" };
  }
}

function matchesFilters(idea, statusFilter, searchQuery) {
  const statusOk = statusFilter === "All" || idea.status === statusFilter;
  if (!statusOk) return false;
  if (!searchQuery) return true;
  const haystack = [
    idea.title,
    idea.sourceUrl,
    idea.platform,
    idea.creator,
    idea.hook,
    idea.format,
    idea.angle,
    idea.cta,
    idea.status,
    idea.description,
    idea.notes,
    ...(idea.hashtags || [])
  ]
    .join(" ")
    .toLowerCase();
  return haystack.includes(searchQuery.toLowerCase());
}

function buildBrief(idea) {
  return [
    `# ${idea.title || "Untitled idea"}`,
    "",
    `Source: ${idea.sourceUrl || "TBD"}`,
    `Metadata source: ${idea.metadataSource || "manual"}`,
    `Platform: ${idea.platform || "TBD"}`,
    `Creator: ${idea.creator || "TBD"}`,
    `Status: ${idea.status || "Inbox"}`,
    `Format: ${idea.format || "TBD"}`,
    "",
    `Original description: ${idea.description || "TBD"}`,
    `Hook: ${idea.hook || "TBD"}`,
    `Koala angle: ${idea.angle || "TBD"}`,
    `CTA: ${idea.cta || "TBD"}`,
    `Sound/music: ${idea.musicTitle || "TBD"}`,
    `Hashtags: ${(idea.hashtags || []).join(" ") || "TBD"}`,
    "",
    "Recreation notes:",
    idea.notes || "TBD",
    "",
    "Production guardrails:",
    "- Keep the first frame readable without sound.",
    "- Make Koala feel native to the idea, not pasted on as an ad.",
    "- Keep sleep claims wellness-safe and avoid diagnosis or clinical accuracy language."
  ].join("\n");
}

function normalizeCompetitor(competitor = {}, index = 0) {
  const sourceUrl = normalizeCompetitorSourceUrl(competitor.sourceUrl || competitor.trackerUrl || competitor.input || "");
  const appId = String(competitor.appId || parseCompetitorAppId(sourceUrl) || "").trim();
  const name = competitor.name || inferCompetitorName(sourceUrl) || "Untitled competitor";
  return {
    id: competitor.id || (appId ? `competitor-${appId}` : makeId()),
    appId,
    sourceUrl,
    trackerUrl: competitor.trackerUrl || (appId ? `https://www.appstoretracker.com/app/app-${appId}` : sourceUrl),
    appStoreUrl: competitor.appStoreUrl || "",
    name,
    developer: competitor.developer || "",
    developerId: competitor.developerId || "",
    iconUrl: competitor.iconUrl || "",
    category: competitor.category || "",
    categoryId: competitor.categoryId || "",
    genres: Array.isArray(competitor.genres) ? competitor.genres : [],
    niche: competitor.niche || "",
    country: normalizeCountryCode(competitor.country || "US"),
    formattedPrice: competitor.formattedPrice || "",
    minimumOsVersion: competitor.minimumOsVersion || "",
    contentRating: competitor.contentRating || "",
    fileSizeBytes: competitor.fileSizeBytes || "",
    releaseDate: competitor.releaseDate || "",
    currentVersionReleaseDate: competitor.currentVersionReleaseDate || "",
    releaseNotes: competitor.releaseNotes || "",
    screenshots: Array.isArray(competitor.screenshots) ? competitor.screenshots : [],
    metrics: normalizeCompetitorMetrics(competitor.metrics),
    topCountries: normalizeCountryRanks(competitor.topCountries),
    marketing: normalizeMarketing(competitor.marketing),
    ads: normalizeAds(competitor.ads, name),
    social: normalizeSocial(competitor.social),
    sourceDiscovery: normalizeSourceDiscovery(competitor.sourceDiscovery),
    positioningNotes: competitor.positioningNotes || "",
    koalaOpportunity: competitor.koalaOpportunity || "",
    fetchedAt: competitor.fetchedAt || "",
    warnings: Array.isArray(competitor.warnings) ? competitor.warnings : [],
    order: Number.isFinite(competitor.order) ? competitor.order : index,
    createdAt: competitor.createdAt || new Date().toISOString(),
    updatedAt: competitor.updatedAt || new Date().toISOString()
  };
}

function applyCompetitorSnapshot(competitor, snapshot = {}) {
  return normalizeCompetitor({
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
    country: snapshot.country || competitor.country,
    formattedPrice: snapshot.formattedPrice || competitor.formattedPrice,
    minimumOsVersion: snapshot.minimumOsVersion || competitor.minimumOsVersion,
    contentRating: snapshot.contentRating || competitor.contentRating,
    fileSizeBytes: snapshot.fileSizeBytes || competitor.fileSizeBytes,
    releaseDate: snapshot.releaseDate || competitor.releaseDate,
    currentVersionReleaseDate: snapshot.currentVersionReleaseDate || competitor.currentVersionReleaseDate,
    releaseNotes: snapshot.releaseNotes || competitor.releaseNotes,
    screenshots: snapshot.screenshots?.length ? snapshot.screenshots : competitor.screenshots,
    metrics: {
      ...competitor.metrics,
      ...(snapshot.metrics || {})
    },
    topCountries: snapshot.topCountries?.length ? snapshot.topCountries : competitor.topCountries,
    fetchedAt: snapshot.fetchedAt || competitor.fetchedAt,
    warnings: snapshot.warnings || [],
    updatedAt: new Date().toISOString()
  });
}

function applyMetaAdsSnapshot(competitor, data = {}) {
  const items = Array.isArray(data.ads) ? data.ads.map(normalizeMetaAdItem) : [];
  const count = toNullableNumber(data.summary?.activeCount ?? data.count) ?? items.length;
  const marketing = { ...(competitor.marketing || {}) };
  if (count > 0 && marketing.paidAds !== "Strong channel") {
    marketing.paidAds = "Confirmed active";
  } else if (count === 0 && ["Unknown", "Needs review"].includes(marketing.paidAds)) {
    marketing.paidAds = "No evidence";
  }
  marketing.evidenceUrls = mergeLines(
    marketing.evidenceUrls,
    items
      .slice(0, 6)
      .map(item => item.snapshotUrl)
      .filter(Boolean)
  );

  return normalizeCompetitor({
    ...competitor,
    ads: {
      ...competitor.ads,
      fetchedAt: data.fetchedAt || new Date().toISOString(),
      graphVersion: data.graphVersion || competitor.ads?.graphVersion || "",
      country: data.country || competitor.country,
      count,
      items,
      summary: data.summary || {},
      warnings: data.warnings || []
    },
    marketing,
    updatedAt: new Date().toISOString()
  });
}

function applySocialSnapshot(competitor, data = {}, platform = "instagram") {
  const social = normalizeSocial(competitor.social);
  const key = platform === "tiktok" ? "tiktok" : "instagram";
  const snapshot = normalizeSocialSnapshot({
    fetchedAt: data.fetchedAt || new Date().toISOString(),
    count: data.count,
    posts: data.posts,
    summary: data.summary,
    warnings: data.warnings || []
  });
  const marketing = { ...(competitor.marketing || {}) };
  if (snapshot.count > 0 && marketing.organicSocial !== "Strong channel") {
    marketing.organicSocial = "Confirmed active";
  } else if (snapshot.count === 0 && ["Unknown", "Needs review"].includes(marketing.organicSocial)) {
    marketing.organicSocial = "No evidence";
  }
  marketing.evidenceUrls = mergeLines(
    marketing.evidenceUrls,
    snapshot.posts
      .slice(0, 6)
      .map(post => post.url)
      .filter(Boolean)
  );

  return normalizeCompetitor({
    ...competitor,
    social: {
      ...social,
      [`${key}ActorId`]: social[`${key}ActorId`] || data.actorId || "",
      [key]: snapshot
    },
    marketing,
    updatedAt: new Date().toISOString()
  });
}

function applySourceDiscovery(competitor, data = {}) {
  const social = normalizeSocial(competitor.social);
  const ads = normalizeAds(competitor.ads, competitor.name);
  const discovery = normalizeSourceDiscovery(data);
  return normalizeCompetitor({
    ...competitor,
    ads: {
      ...ads,
      metaSearchTerm: ads.metaSearchTerm || data.meta?.searchTerm || competitor.name || "",
      facebookUrl: data.meta?.facebookUrl || ads.facebookUrl || ""
    },
    social: {
      ...social,
      instagramUrl: social.instagramUrl || data.instagram?.url || "",
      tiktokUrl: social.tiktokUrl || data.tiktok?.url || ""
    },
    sourceDiscovery: discovery,
    updatedAt: new Date().toISOString()
  });
}

function normalizeCompetitorMetrics(metrics = {}) {
  return {
    rank: toNullableNumber(metrics.rank),
    previousRank: toNullableNumber(metrics.previousRank),
    rankChange: toNullableNumber(metrics.rankChange),
    rankingType: metrics.rankingType || "",
    rankingCreatedAt: metrics.rankingCreatedAt || "",
    rating: toNullableNumber(metrics.rating),
    ratingCount: toNullableNumber(metrics.ratingCount),
    ratingsCreatedAt: metrics.ratingsCreatedAt || "",
    revenueEstimate: toNullableNumber(metrics.revenueEstimate),
    downloadsEstimate: toNullableNumber(metrics.downloadsEstimate),
    revenueCurrency: metrics.revenueCurrency || "USD",
    revenueCreatedAt: metrics.revenueCreatedAt || ""
  };
}

function normalizeCountryRanks(ranks = []) {
  if (!Array.isArray(ranks)) return [];
  return ranks
    .map(rank => ({
      countryCode: normalizeCountryCode(rank.countryCode || rank.country_code || ""),
      rank: toNullableNumber(rank.rank || rank.ranking_position),
      previousRank: toNullableNumber(rank.previousRank || rank.previous_ranking_position),
      change: toNullableNumber(rank.change),
      ratingCount: toNullableNumber(rank.ratingCount || rank.rating_count),
      rankingCreatedAt: rank.rankingCreatedAt || rank.ranking_created_at || ""
    }))
    .filter(rank => rank.countryCode || rank.rank !== null);
}

function normalizeMarketing(marketing = {}) {
  return {
    paidAds: marketing.paidAds || "Unknown",
    organicSocial: marketing.organicSocial || "Unknown",
    ugcCreators: marketing.ugcCreators || "Unknown",
    evidenceUrls: marketing.evidenceUrls || "",
    notes: marketing.notes || ""
  };
}

function loadLocalCompetitors() {
  try {
    const raw = window.localStorage.getItem(COMPETITOR_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? dedupeCompetitors(parsed.map(normalizeCompetitor)) : [];
  } catch {
    return [];
  }
}

function mergeCompetitorSources(primary = [], secondary = []) {
  const byKey = new Map();
  [...primary, ...secondary].forEach((competitor, index) => {
    const normalized = normalizeCompetitor({ ...competitor, order: index });
    const key = normalized.appId || normalized.sourceUrl || normalized.id;
    const existing = byKey.get(key);
    if (!existing || shouldPreferCompetitor(normalized, existing)) {
      byKey.set(key, normalized);
    }
  });

  return dedupeCompetitors([...byKey.values()].map((competitor, index) => normalizeCompetitor({ ...competitor, order: index })));
}

function shouldPreferCompetitor(candidate, existing) {
  const candidateWeight = competitorDataWeight(candidate);
  const existingWeight = competitorDataWeight(existing);
  if (candidateWeight !== existingWeight) return candidateWeight > existingWeight;
  return Date.parse(candidate.updatedAt || "") > Date.parse(existing.updatedAt || "");
}

function competitorDataWeight(competitor) {
  const metrics = competitor.metrics || {};
  const marketing = competitor.marketing || {};
  return [
    competitor.fetchedAt,
    metrics.rank,
    metrics.revenueEstimate,
    metrics.downloadsEstimate,
    marketing.evidenceUrls,
    marketing.notes,
    competitor.positioningNotes,
    competitor.koalaOpportunity,
    toNullableNumber(competitor.ads?.count) > 0,
    toNullableNumber(competitor.social?.instagram?.count) > 0,
    toNullableNumber(competitor.social?.tiktok?.count) > 0
  ].filter(Boolean).length;
}

function normalizeAds(ads = {}, competitorName = "") {
  const items = Array.isArray(ads.items) ? ads.items.map(normalizeMetaAdItem) : [];
  return {
    metaSearchTerm: ads.metaSearchTerm || competitorName || "",
    metaPageIds: ads.metaPageIds || "",
    activeStatus: ads.activeStatus || "ACTIVE",
    mediaType: ads.mediaType || "ALL",
    publisherPlatforms: ads.publisherPlatforms || "facebook,instagram",
    facebookUrl: ads.facebookUrl || "",
    graphVersion: ads.graphVersion || "",
    country: normalizeCountryCode(ads.country || "US"),
    fetchedAt: ads.fetchedAt || "",
    count: toNullableNumber(ads.count) ?? items.length,
    items,
    summary: ads.summary && typeof ads.summary === "object" ? ads.summary : {},
    warnings: Array.isArray(ads.warnings) ? ads.warnings : []
  };
}

function normalizeMetaAdItem(ad = {}) {
  return {
    id: String(ad.id || ""),
    pageId: String(ad.pageId || ""),
    pageName: ad.pageName || "",
    snapshotUrl: ad.snapshotUrl || "",
    platforms: Array.isArray(ad.platforms) ? ad.platforms : [],
    body: ad.body || "",
    title: ad.title || "",
    description: ad.description || "",
    caption: ad.caption || "",
    hook: ad.hook || extractHook(ad.body || ad.title || ad.description || ""),
    createdAt: ad.createdAt || "",
    startAt: ad.startAt || "",
    stopAt: ad.stopAt || ""
  };
}

function normalizeSocial(social = {}) {
  return {
    instagramUrl: social.instagramUrl || "",
    instagramActorId: social.instagramActorId || "",
    instagramInputJson: social.instagramInputJson || "",
    instagram: normalizeSocialSnapshot(social.instagram),
    tiktokUrl: social.tiktokUrl || "",
    tiktokActorId: social.tiktokActorId || "",
    tiktokInputJson: social.tiktokInputJson || "",
    tiktok: normalizeSocialSnapshot(social.tiktok)
  };
}

function normalizeSocialSnapshot(snapshot = {}) {
  const posts = Array.isArray(snapshot.posts) ? snapshot.posts.map(normalizeSocialPostItem) : [];
  return {
    fetchedAt: snapshot.fetchedAt || "",
    count: toNullableNumber(snapshot.count) ?? posts.length,
    posts,
    summary: snapshot.summary && typeof snapshot.summary === "object" ? snapshot.summary : {},
    warnings: Array.isArray(snapshot.warnings) ? snapshot.warnings : []
  };
}

function normalizeSocialPostItem(post = {}) {
  return {
    id: String(post.id || ""),
    platform: post.platform || "",
    url: post.url || "",
    caption: post.caption || "",
    hook: post.hook || extractHook(post.caption || ""),
    format: post.format || "post",
    timestamp: post.timestamp || "",
    likes: toNullableNumber(post.likes),
    comments: toNullableNumber(post.comments),
    shares: toNullableNumber(post.shares),
    views: toNullableNumber(post.views),
    engagement: toNullableNumber(post.engagement),
    videoUrl: post.videoUrl || "",
    thumbnailUrl: post.thumbnailUrl || "",
    imageUrl: post.imageUrl || "",
    images: Array.isArray(post.images) ? post.images : [],
    hashtags: Array.isArray(post.hashtags) ? post.hashtags : [],
    ownerUsername: post.ownerUsername || ""
  };
}

function normalizeSourceDiscovery(discovery = {}) {
  return {
    fetchedAt: discovery.fetchedAt || "",
    source: discovery.source || "",
    meta: {
      searchTerm: discovery.meta?.searchTerm || "",
      facebookUrl: discovery.meta?.facebookUrl || "",
      facebookCandidates: normalizeDiscoveryCandidates(discovery.meta?.facebookCandidates)
    },
    instagram: {
      url: discovery.instagram?.url || "",
      candidates: normalizeDiscoveryCandidates(discovery.instagram?.candidates)
    },
    tiktok: {
      url: discovery.tiktok?.url || "",
      candidates: normalizeDiscoveryCandidates(discovery.tiktok?.candidates)
    },
    warnings: Array.isArray(discovery.warnings) ? discovery.warnings : []
  };
}

function normalizeDiscoveryCandidates(candidates = []) {
  if (!Array.isArray(candidates)) return [];
  return candidates
    .map(candidate => ({
      url: candidate.url || "",
      title: candidate.title || "",
      score: toNullableNumber(candidate.score),
      query: candidate.query || ""
    }))
    .filter(candidate => candidate.url);
}

function dedupeCompetitors(competitors) {
  const seen = new Set();
  return competitors.filter(competitor => {
    const key = competitor.appId || competitor.sourceUrl || competitor.id;
    if (!key || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function parseCompetitorAppId(value) {
  const raw = String(value || "").trim();
  if (!raw) return "";
  const direct = raw.match(/^\d{8,}$/)?.[0];
  if (direct) return direct;
  return raw.match(/(?:id|\/|-)(\d{8,})(?:[/?#]|$)/)?.[1] || raw.match(/(\d{8,})/)?.[1] || "";
}

function normalizeCompetitorSourceUrl(value) {
  const raw = String(value || "").trim();
  if (!raw) return "";
  if (/^\d{8,}$/.test(raw)) return `https://www.appstoretracker.com/app/app-${raw}`;
  if (raw.startsWith("http://") || raw.startsWith("https://")) return raw;
  if (raw.startsWith("www.")) return `https://${raw}`;
  return raw;
}

function normalizeCountryCode(value) {
  return (
    String(value || "US")
      .trim()
      .slice(0, 2)
      .toUpperCase()
      .replace(/[^A-Z]/g, "") || "US"
  );
}

function inferCompetitorName(value) {
  try {
    const url = new URL(normalizeCompetitorSourceUrl(value));
    const slug = url.pathname
      .split("/")
      .filter(Boolean)
      .pop()
      ?.replace(/-\d+$/, "")
      .replace(/^app-/, "");
    if (!slug) return "";
    return slug
      .split("-")
      .filter(Boolean)
      .map(word => word.charAt(0).toUpperCase() + word.slice(1))
      .join(" ");
  } catch {
    return "";
  }
}

function matchesCompetitor(competitor, searchQuery) {
  if (!searchQuery) return true;
  const haystack = [
    competitor.name,
    competitor.developer,
    competitor.appId,
    competitor.sourceUrl,
    competitor.niche,
    competitor.category,
    competitor.country,
    competitor.marketing?.paidAds,
    competitor.marketing?.organicSocial,
    competitor.marketing?.ugcCreators,
    competitor.marketing?.notes,
    competitor.ads?.metaSearchTerm,
    competitor.ads?.metaPageIds,
    ...(competitor.ads?.summary?.pageNames || []),
    ...(competitor.ads?.summary?.platforms || []),
    ...(competitor.ads?.summary?.hooks || []),
    ...(competitor.ads?.items || []).flatMap(item => [item.pageName, item.body, item.title, item.hook]),
    competitor.social?.instagramUrl,
    competitor.social?.tiktokUrl,
    ...(competitor.social?.instagram?.summary?.topHooks || []),
    ...(competitor.social?.tiktok?.summary?.topHooks || []),
    ...(competitor.social?.instagram?.posts || []).flatMap(post => [post.caption, post.hook, post.format, ...(post.hashtags || [])]),
    ...(competitor.social?.tiktok?.posts || []).flatMap(post => [post.caption, post.hook, post.format, ...(post.hashtags || [])]),
    competitor.positioningNotes,
    competitor.koalaOpportunity
  ]
    .join(" ")
    .toLowerCase();
  return haystack.includes(searchQuery.toLowerCase());
}

function matchesCompetitorFilters(competitor, filters = defaultCompetitorFilters) {
  const country = competitor.country || "US";
  if (filters.country !== "All" && country !== filters.country) return false;
  if (!matchesRankFilter(competitor, filters.rank)) return false;
  if (!matchesDataFilter(competitor, filters.data)) return false;
  if (!matchesChannelFilter(competitor, filters.channel)) return false;
  return true;
}

function matchesRankFilter(competitor, filter) {
  if (!filter || filter === "All") return true;
  const rank = toNullableNumber(competitor.metrics?.rank);
  if (filter === "unranked") return rank === null;
  const limit = Number(String(filter).replace("top-", ""));
  return Number.isFinite(limit) && rank !== null && rank <= limit;
}

function matchesDataFilter(competitor, filter) {
  if (!filter || filter === "All") return true;
  if (filter === "with-stats") return Boolean(competitor.fetchedAt);
  if (filter === "missing-stats") return !competitor.fetchedAt;
  if (filter === "unresolved") return !competitor.appId;
  return true;
}

function matchesChannelFilter(competitor, filter) {
  if (!filter || filter === "All") return true;
  const marketing = competitor.marketing || {};
  if (filter === "confirmed") return hasChannelIntel(competitor);
  if (filter === "paid-ads") return hasMarketingSignal(marketing.paidAds) || toNullableNumber(competitor.ads?.count) > 0;
  if (filter === "organic") {
    return (
      hasMarketingSignal(marketing.organicSocial) ||
      toNullableNumber(competitor.social?.instagram?.count) > 0 ||
      toNullableNumber(competitor.social?.tiktok?.count) > 0
    );
  }
  if (filter === "ugc") return hasMarketingSignal(marketing.ugcCreators);
  if (filter === "needs-review") {
    return [marketing.paidAds, marketing.organicSocial, marketing.ugcCreators].some(status =>
      ["Unknown", "Needs review"].includes(status || "Unknown")
    );
  }
  if (filter === "no-evidence") {
    return [marketing.paidAds, marketing.organicSocial, marketing.ugcCreators].some(status => status === "No evidence");
  }
  return true;
}

function hasChannelIntel(competitor) {
  const marketing = competitor.marketing || {};
  return (
    [marketing.paidAds, marketing.organicSocial, marketing.ugcCreators].some(
      status => status && !["Unknown", "Needs review"].includes(status)
    ) ||
    toNullableNumber(competitor.ads?.count) > 0 ||
    toNullableNumber(competitor.social?.instagram?.count) > 0 ||
    toNullableNumber(competitor.social?.tiktok?.count) > 0 ||
    Boolean(marketing.evidenceUrls) ||
    Boolean(marketing.notes)
  );
}

function hasMarketingSignal(status) {
  return ["Possible", "Confirmed active", "Strong channel"].includes(status);
}

function compareCompetitors(a, b, sort = { key: "rank", direction: "asc" }) {
  const direction = sort.direction === "desc" ? "desc" : "asc";
  const primary = compareSortValues(competitorSortValue(a, sort.key), competitorSortValue(b, sort.key), direction);
  if (primary !== 0) return primary;
  if (sort.key !== "rank") {
    const rankTie = compareSortValues(competitorSortValue(a, "rank"), competitorSortValue(b, "rank"), "asc");
    if (rankTie !== 0) return rankTie;
  }
  return (a.name || "").localeCompare(b.name || "");
}

function competitorSortValue(competitor, key) {
  const metrics = competitor.metrics || {};
  switch (key) {
    case "app":
      return (competitor.name || "").toLowerCase();
    case "country":
      return competitor.country || "US";
    case "rank":
      return toNullableNumber(metrics.rank);
    case "rankChange":
      return toNullableNumber(metrics.rankChange);
    case "revenue":
      return toNullableNumber(metrics.revenueEstimate);
    case "downloads":
      return toNullableNumber(metrics.downloadsEstimate);
    case "rating":
      return toNullableNumber(metrics.rating);
    case "reviews":
      return toNullableNumber(metrics.ratingCount);
    case "channels":
      return channelScore(competitor);
    case "fetched":
      return competitor.fetchedAt ? Date.parse(competitor.fetchedAt) : null;
    default:
      return (competitor.name || "").toLowerCase();
  }
}

function compareSortValues(a, b, direction) {
  const aMissing = a === null || a === undefined || a === "" || Number.isNaN(a);
  const bMissing = b === null || b === undefined || b === "" || Number.isNaN(b);
  if (aMissing && bMissing) return 0;
  if (aMissing) return 1;
  if (bMissing) return -1;

  const comparison =
    typeof a === "string" || typeof b === "string"
      ? String(a).localeCompare(String(b))
      : Number(a) === Number(b)
        ? 0
        : Number(a) > Number(b)
          ? 1
          : -1;

  return direction === "desc" ? comparison * -1 : comparison;
}

function defaultSortDirection(key) {
  return ["app", "country", "rank"].includes(key) ? "asc" : "desc";
}

function channelScore(competitor) {
  const marketing = competitor.marketing || {};
  return (
    marketingStatusScore(marketing.paidAds) +
    marketingStatusScore(marketing.organicSocial) +
    marketingStatusScore(marketing.ugcCreators) +
    Math.min(3, toNullableNumber(competitor.ads?.count) || 0) +
    Math.min(3, toNullableNumber(competitor.social?.instagram?.count) || 0) +
    Math.min(3, toNullableNumber(competitor.social?.tiktok?.count) || 0)
  );
}

function marketingStatusScore(status) {
  if (status === "Strong channel") return 4;
  if (status === "Confirmed active") return 3;
  if (status === "Possible") return 2;
  if (status === "No evidence") return -1;
  return 0;
}

function buildCompetitorBrief(competitor) {
  const metrics = competitor.metrics || {};
  const ads = competitor.ads || {};
  const instagram = competitor.social?.instagram || {};
  const tiktok = competitor.social?.tiktok || {};
  return [
    `# ${competitor.name || "Untitled competitor"}`,
    "",
    `App Store ID: ${competitor.appId || "TBD"}`,
    `App Store Tracker: ${competitor.trackerUrl || competitor.sourceUrl || "TBD"}`,
    `App Store: ${competitor.appStoreUrl || "TBD"}`,
    `Developer: ${competitor.developer || "TBD"}`,
    `Niche: ${competitor.niche || "TBD"}`,
    `Category: ${competitor.category || "TBD"}`,
    `Market: ${competitor.country || "US"}`,
    `Fetched: ${formatDateTime(competitor.fetchedAt) || "TBD"}`,
    "",
    "Current App Store Tracker stats:",
    `- Category rank: ${formatRank(metrics.rank)} (${formatRankChange(metrics.rankChange)})`,
    `- Revenue estimate: ${formatCurrencyEstimate(metrics.revenueEstimate, metrics.revenueCurrency)}`,
    `- Download estimate: ${formatCountEstimate(metrics.downloadsEstimate)}`,
    `- Rating: ${formatRating(metrics.rating)} from ${formatCompact(metrics.ratingCount)} reviews`,
    `- Category ranking timestamp: ${formatDateTime(metrics.rankingCreatedAt) || "TBD"}`,
    "",
    "Marketing channel read:",
    `- Paid ads: ${competitor.marketing.paidAds}`,
    `- Organic social: ${competitor.marketing.organicSocial}`,
    `- UGC / creators: ${competitor.marketing.ugcCreators}`,
    `- Evidence URLs: ${competitor.marketing.evidenceUrls || "TBD"}`,
    "",
    "Fetched campaign intelligence:",
    `- Meta ads: ${formatCompact(ads.count)} (${formatDateTime(ads.fetchedAt) || "not fetched"})`,
    `- Meta pages: ${formatList(ads.summary?.pageNames) || "TBD"}`,
    `- Meta platforms: ${formatList(ads.summary?.platforms) || "TBD"}`,
    `- Meta hooks: ${formatList(ads.summary?.hooks, 5) || "TBD"}`,
    `- Instagram posts: ${formatCompact(instagram.count)}; formats: ${formatFormatCounts(instagram.summary?.formatCounts) || "TBD"}`,
    `- Instagram hooks: ${formatList(instagram.summary?.topHooks, 5) || "TBD"}`,
    `- TikTok posts: ${formatCompact(tiktok.count)}; formats: ${formatFormatCounts(tiktok.summary?.formatCounts) || "TBD"}`,
    `- TikTok hooks: ${formatList(tiktok.summary?.topHooks, 5) || "TBD"}`,
    "",
    `Marketing notes: ${competitor.marketing.notes || "TBD"}`,
    `Positioning notes: ${competitor.positioningNotes || "TBD"}`,
    `Koala opportunity: ${competitor.koalaOpportunity || "TBD"}`
  ].join("\n");
}

function buildCompetitorCsv(competitors) {
  const headers = [
    "name",
    "app_id",
    "developer",
    "country",
    "category_rank",
    "category_rank_change",
    "revenue_estimate",
    "downloads_estimate",
    "rating",
    "rating_count",
    "paid_ads",
    "organic_social",
    "ugc_creators",
    "meta_ads_count",
    "meta_ad_platforms",
    "meta_ad_hooks",
    "instagram_posts",
    "instagram_formats",
    "instagram_hooks",
    "tiktok_posts",
    "tiktok_formats",
    "tiktok_hooks",
    "evidence_urls",
    "tracker_url",
    "fetched_at"
  ];
  const rows = competitors.map(competitor => {
    const metrics = competitor.metrics || {};
    const ads = competitor.ads || {};
    const instagram = competitor.social?.instagram || {};
    const tiktok = competitor.social?.tiktok || {};
    return [
      competitor.name,
      competitor.appId,
      competitor.developer,
      competitor.country,
      metrics.rank,
      metrics.rankChange,
      formatCurrencyEstimate(metrics.revenueEstimate, metrics.revenueCurrency),
      formatCountEstimate(metrics.downloadsEstimate),
      metrics.rating,
      metrics.ratingCount,
      competitor.marketing?.paidAds,
      competitor.marketing?.organicSocial,
      competitor.marketing?.ugcCreators,
      ads.count,
      formatList(ads.summary?.platforms),
      formatList(ads.summary?.hooks, 5),
      instagram.count,
      formatFormatCounts(instagram.summary?.formatCounts),
      formatList(instagram.summary?.topHooks, 5),
      tiktok.count,
      formatFormatCounts(tiktok.summary?.formatCounts),
      formatList(tiktok.summary?.topHooks, 5),
      competitor.marketing?.evidenceUrls,
      competitor.trackerUrl || competitor.sourceUrl,
      competitor.fetchedAt
    ]
      .map(csvEscape)
      .join(",");
  });
  return [headers.join(","), ...rows].join("\n");
}

function csvEscape(value) {
  const text = String(value ?? "");
  if (!/[",\n]/.test(text)) return text;
  return `"${text.replace(/"/g, '""')}"`;
}

function downloadText(filename, text, type) {
  const blob = new Blob([text], { type });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = filename;
  link.click();
  URL.revokeObjectURL(link.href);
}

function formatRank(value) {
  const number = toNullableNumber(value);
  return number === null ? "TBD" : `#${number}`;
}

function formatRankChange(value) {
  const number = toNullableNumber(value);
  if (number === null) return "TBD";
  if (number === 0) return "0";
  return number > 0 ? `+${number}` : String(number);
}

function rankTone(value) {
  const number = toNullableNumber(value);
  if (number === null || number === 0) return "";
  return number > 0 ? "positive" : "negative";
}

function rankChangeClass(value) {
  const tone = rankTone(value);
  return tone ? `rankChange ${tone}` : "rankChange";
}

function formatCurrencyEstimate(value, currency = "USD") {
  const number = toNullableNumber(value);
  if (number === null) return "TBD";
  if (number === 1000) return `<${formatCurrency(1000, currency)}`;
  return formatCurrency(number, currency);
}

function formatCurrency(value, currency = "USD") {
  try {
    return new Intl.NumberFormat("en-US", {
      style: "currency",
      currency: currency || "USD",
      notation: "compact",
      maximumFractionDigits: 1
    }).format(value);
  } catch {
    return `$${formatCompact(value)}`;
  }
}

function formatCountEstimate(value) {
  const number = toNullableNumber(value);
  if (number === null) return "TBD";
  if (number === 1000) return "<1K";
  return formatCompact(number);
}

function formatCompact(value) {
  const number = toNullableNumber(value);
  if (number === null) return "TBD";
  return new Intl.NumberFormat("en-US", {
    notation: "compact",
    maximumFractionDigits: number < 1000 ? 0 : 1
  }).format(number);
}

function formatList(values, limit = 8) {
  if (!Array.isArray(values)) return "";
  return values
    .filter(Boolean)
    .slice(0, limit)
    .join(" | ");
}

function firstAvailable(values = []) {
  return values.find(value => String(value || "").trim()) || "";
}

function sourceDetail(source = {}, fallback = "") {
  if (source?.url) {
    const topCandidate = source.candidates?.find(candidate => candidate.url === source.url) || source.candidates?.[0];
    if (topCandidate?.query === "generated") return "Generated handle candidate";
    return `Discovered ${formatShortDate(source.fetchedAt) || "by agent"}`;
  }
  const candidateCount = source?.candidates?.length || 0;
  if (candidateCount) return `${candidateCount} candidate${candidateCount === 1 ? "" : "s"} found`;
  return fallback;
}

function sourceDiscoveryMessage(data = {}) {
  const found = [
    data.instagram?.url ? "Instagram" : "",
    data.tiktok?.url ? "TikTok" : "",
    data.meta?.facebookUrl ? "Facebook" : ""
  ].filter(Boolean);
  return found.length ? `Discovered ${found.join(", ")} sources.` : "Source search finished with no strong match.";
}

function formatFormatCounts(counts = {}) {
  if (!counts || typeof counts !== "object") return "";
  return Object.entries(counts)
    .filter(([, count]) => Number(count) > 0)
    .sort((a, b) => Number(b[1]) - Number(a[1]) || a[0].localeCompare(b[0]))
    .map(([format, count]) => `${format} ${count}`)
    .join(", ");
}

function formatRating(value) {
  const number = toNullableNumber(value);
  return number === null ? "TBD" : number.toFixed(2);
}

function formatShortDate(value) {
  if (!value) return "TBD";
  try {
    return new Date(value).toLocaleDateString("en-US", { month: "short", day: "numeric" });
  } catch {
    return "TBD";
  }
}

function formatDateTime(value) {
  if (!value) return "";
  try {
    return new Date(value).toLocaleString("en-US", {
      month: "short",
      day: "numeric",
      year: "numeric",
      hour: "numeric",
      minute: "2-digit"
    });
  } catch {
    return "";
  }
}

function appInitials(name) {
  const parts = String(name || "App")
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2);
  return parts.map(part => part[0]?.toUpperCase()).join("") || "A";
}

function channelClass(status) {
  const normalized = slugify(status || "unknown");
  if (["confirmed-active", "strong-channel"].includes(normalized)) return "channelStrong";
  if (normalized === "possible") return "channelPossible";
  if (normalized === "no-evidence") return "channelNone";
  return "channelUnknown";
}

function toNullableNumber(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function unique(values) {
  return [...new Set(values.filter(Boolean))];
}

function mergeLines(existing, additions = []) {
  return unique([
    ...String(existing || "")
      .split(/\n+/)
      .map(line => line.trim())
      .filter(Boolean),
    ...additions.map(line => String(line || "").trim()).filter(Boolean)
  ]).join("\n");
}

function extractHook(text) {
  return String(text || "")
    .replace(/\s+/g, " ")
    .trim()
    .split(/(?<=[.!?])\s+/)[0]
    ?.slice(0, 180) || "";
}

function splitTags(value) {
  return String(value || "")
    .split(/[\s,]+/)
    .map(tag => tag.trim())
    .filter(Boolean)
    .map(tag => (tag.startsWith("#") ? tag : `#${tag}`));
}

function platformClass(platform) {
  const lower = (platform || "").toLowerCase();
  if (lower.includes("instagram")) return "platform-instagram";
  if (lower.includes("tiktok")) return "platform-tiktok";
  if (lower.includes("youtube")) return "platform-youtube";
  return "platform-web";
}

function slugify(value) {
  return String(value || "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");
}

function makeId() {
  if (typeof crypto !== "undefined" && crypto.randomUUID) return crypto.randomUUID();
  return `idea-${Date.now()}-${Math.random().toString(16).slice(2)}`;
}
