"use client";

// Ideas board (swipe file): the single persistent home for content ideas.
// Ports the "Content ideas" canvas UX from /growth but persists every change
// through /api/ideas (SQLite) instead of localStorage. Legacy browser-storage
// boards can be imported once via the banner.

import { useEffect, useMemo, useRef, useState } from "react";

const LEGACY_STORAGE_KEYS = ["koala.contentStudio.v1", "koala.contentIdeasCanvas.v1"];
const IMPORT_DISMISS_KEY = "koala.ideasImportDismissed.v1";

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

const lanes = ["Inbox", "Adapted", "Scripted", "Needs app capture", "Ready to film", "Ready to edit"];

const filterOptions = [
  "All",
  "Inbox",
  "Adapted",
  "Scripted",
  "Needs app capture",
  "Ready to film",
  "Ready to edit",
  "Posted",
  "Repeat"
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
  "Ad",
  "Post",
  "Other"
];

const basePlatforms = ["Instagram Reel", "Instagram", "TikTok", "YouTube", "Meta Ad", "Web"];

export default function IdeasBoard() {
  const [ideas, setIdeas] = useState([]);
  const [loading, setLoading] = useState(true);
  const [selectedId, setSelectedId] = useState(null);
  const [statusFilter, setStatusFilter] = useState("All");
  const [searchQuery, setSearchQuery] = useState("");
  const [sourceUrl, setSourceUrl] = useState("");
  const [quickHook, setQuickHook] = useState("");
  const [toast, setToast] = useState(null);
  const [isExtracting, setIsExtracting] = useState(false);
  const [isPromoting, setIsPromoting] = useState(false);
  const [dragState, setDragState] = useState(null);
  const [importCount, setImportCount] = useState(0);
  const [isImporting, setIsImporting] = useState(false);

  const ideasRef = useRef(ideas);
  ideasRef.current = ideas;
  const toastTimer = useRef(null);

  useEffect(() => {
    let cancelled = false;

    async function loadIdeas() {
      try {
        const response = await fetch("/api/ideas");
        const data = await response.json();
        if (!response.ok || !data.ok) throw new Error(data.error || "Ideas could not be loaded.");
        if (cancelled) return;
        const normalized = (data.ideas || []).map(normalizeIdea);
        setIdeas(normalized);
        setSelectedId(current => current || normalized[0]?.id || null);
      } catch (error) {
        if (!cancelled) showToast(error instanceof Error ? error.message : "Ideas could not be loaded.");
      } finally {
        if (!cancelled) setLoading(false);
      }
    }

    loadIdeas();
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Legacy import banner: offer a one-time migration of the two old
  // localStorage boards into the ideas database.
  useEffect(() => {
    try {
      if (window.localStorage.getItem(IMPORT_DISMISS_KEY)) return;
      const count = LEGACY_STORAGE_KEYS.reduce(
        (sum, key) => sum + countLegacyIdeas(window.localStorage.getItem(key)),
        0
      );
      setImportCount(count);
    } catch {
      // Browser storage unavailable; nothing to import.
    }
  }, []);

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
      briefs: ideas.filter(idea => idea.briefId).length
    }),
    [ideas]
  );

  function showToast(message) {
    if (!message) return;
    setToast(typeof message === "string" ? { text: message } : message);
    window.clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToast(null), 3600);
  }

  async function postIdeas(payload) {
    const response = await fetch("/api/ideas", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload)
    });
    const data = await response.json();
    if (!response.ok || !data.ok) throw new Error(data.error || "Ideas save failed.");
    return data;
  }

  function updateLocal(id, patch) {
    setIdeas(current =>
      current.map(idea =>
        idea.id === id ? { ...idea, ...patch, updatedAt: new Date().toISOString() } : idea
      )
    );
  }

  async function persistPatch(id, patch) {
    try {
      await postIdeas({ action: "update", id, patch });
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Idea save failed.");
    }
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

  async function handleAddIdea(event) {
    event.preventDefault();
    const cleanUrl = sourceUrl.trim();
    const cleanHook = quickHook.trim();
    if (!cleanUrl && !cleanHook) {
      showToast("Add a link or hook first.");
      return;
    }

    setIsExtracting(true);
    try {
      const metadata = cleanUrl ? await extractMetadata(cleanUrl) : null;
      const fields = buildIdeaFields({
        sourceUrl: cleanUrl,
        hook: cleanHook,
        metadata,
        count: ideasRef.current.length
      });
      const data = await postIdeas({ action: "create", idea: fields });
      const idea = normalizeIdea(data.idea, ideasRef.current.length);
      if (data.existing) {
        setIdeas(current => (current.some(item => item.id === idea.id) ? current : [...current, idea]));
        showToast("An idea for that source already exists.");
      } else {
        setIdeas(current => [...current, idea]);
        showToast(metadata ? "Idea added with metadata." : "Idea added.");
      }
      setSelectedId(idea.id);
      setSourceUrl("");
      setQuickHook("");
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Idea could not be created.");
    } finally {
      setIsExtracting(false);
    }
  }

  async function handleBlankIdea() {
    try {
      const fields = buildIdeaFields({ count: ideasRef.current.length });
      fields.title = "Untitled Koala idea";
      const data = await postIdeas({ action: "create", idea: fields });
      const idea = normalizeIdea(data.idea, ideasRef.current.length);
      setIdeas(current => [...current, idea]);
      setSelectedId(idea.id);
      showToast("Blank idea added.");
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Idea could not be created.");
    }
  }

  async function refreshSelectedMetadata() {
    const idea = selectedIdea;
    if (!idea?.sourceUrl) {
      showToast("Selected idea has no source URL.");
      return;
    }
    setIsExtracting(true);
    const metadata = await extractMetadata(idea.sourceUrl);
    setIsExtracting(false);
    if (!metadata) return;
    const next = applyMetadataToIdea(idea, metadata, { keepManualHook: true });
    const patch = {
      platform: next.platform,
      title: next.title,
      creator: next.creator,
      hook: next.hook,
      format: next.format,
      description: next.description,
      thumbnailUrl: next.thumbnailUrl,
      hashtags: next.hashtags,
      musicTitle: next.musicTitle,
      metadataSource: next.metadataSource,
      metadataWarnings: next.metadataWarnings,
      angle: next.angle,
      notes: next.notes
    };
    updateLocal(idea.id, patch);
    await persistPatch(idea.id, patch);
    showToast("Metadata refreshed.");
  }

  // Text fields save on blur; selects save immediately on change.
  function handleFieldChange(field, value) {
    if (!selectedIdea) return;
    updateLocal(selectedIdea.id, { [field]: value });
  }

  function handleFieldBlur(field) {
    const idea = ideasRef.current.find(item => item.id === selectedId);
    if (!idea) return;
    persistPatch(idea.id, { [field]: idea[field] });
  }

  function handleSelectChange(field, value) {
    if (!selectedIdea) return;
    updateLocal(selectedIdea.id, { [field]: value });
    persistPatch(selectedIdea.id, { [field]: value });
  }

  async function duplicateSelected() {
    if (!selectedIdea) return;
    try {
      const { title: _title, status: _status, ...fields } = editableFields(selectedIdea);
      const copy = {
        ...fields,
        title: `${selectedIdea.title || "Untitled idea"} copy`,
        status: "Inbox",
        x: Math.min(1410, (selectedIdea.x ?? 64) + 34),
        y: Math.min(780, (selectedIdea.y ?? 92) + 34)
      };
      const data = await postIdeas({ action: "create", idea: copy });
      const idea = normalizeIdea(data.idea, ideasRef.current.length);
      setIdeas(current => [...current, idea]);
      setSelectedId(idea.id);
      showToast("Idea duplicated.");
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Duplicate failed.");
    }
  }

  async function deleteSelected() {
    if (!selectedIdea) return;
    const confirmed = window.confirm("Delete this idea from the swipe file?");
    if (!confirmed) return;
    try {
      await postIdeas({ action: "delete", id: selectedIdea.id });
      const remaining = ideasRef.current.filter(idea => idea.id !== selectedIdea.id);
      setIdeas(remaining);
      setSelectedId(remaining[0]?.id || null);
      showToast("Idea deleted.");
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Delete failed.");
    }
  }

  async function tidyBoard() {
    const visible = ideasRef.current.filter(idea => matchesFilters(idea, statusFilter, searchQuery));
    const positions = new Map();
    visible.forEach((idea, index) => {
      const laneIndex = lanes.includes(idea.status) ? lanes.indexOf(idea.status) : index % lanes.length;
      const row = Math.floor(index / lanes.length);
      positions.set(idea.id, { x: 48 + laneIndex * 270, y: 86 + row * 196 });
    });
    setIdeas(current =>
      current.map(idea => (positions.has(idea.id) ? { ...idea, ...positions.get(idea.id) } : idea))
    );
    showToast("Board tidied.");
    await Promise.allSettled(
      [...positions.entries()].map(([id, position]) => postIdeas({ action: "move", id, patch: position }))
    );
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
      const idea = ideasRef.current.find(item => item.id === dragState.id);
      if (idea) {
        postIdeas({ action: "move", id: idea.id, patch: { x: idea.x, y: idea.y } }).catch(error =>
          showToast(error instanceof Error ? error.message : "Position save failed.")
        );
      }
    }
    setDragState(null);
  }

  async function promoteToBrief() {
    const idea = selectedIdea;
    if (!idea) return;
    setIsPromoting(true);
    try {
      const response = await fetch("/api/briefs", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          title: idea.title || "Untitled idea",
          script: {
            hook: idea.hook || "",
            segments: [{ text: idea.hook || idea.description || "" }],
            cta: idea.cta || ""
          },
          source: { type: "manual", notes: "From swipe file" }
        })
      });
      const data = await response.json();
      if (!response.ok || !data.ok || !data.brief?.id) {
        throw new Error(data.error || "Brief creation failed.");
      }
      await postIdeas({ action: "update", id: idea.id, patch: { briefId: data.brief.id } });
      updateLocal(idea.id, { briefId: data.brief.id });
      showToast({ text: "Ad brief created.", href: "/ads", label: "Open /ads" });
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Brief creation failed.");
    } finally {
      setIsPromoting(false);
    }
  }

  async function importLegacyIdeas() {
    setIsImporting(true);
    try {
      const stores = {};
      for (const key of LEGACY_STORAGE_KEYS) {
        const raw = window.localStorage.getItem(key);
        if (raw && countLegacyIdeas(raw) > 0) stores[key] = raw;
      }
      const data = await postIdeas({ action: "import", stores });
      const skipped = data.skipped ? `, ${data.skipped} skipped` : "";
      showToast(`Imported ${data.imported} ideas (${data.inserted} new, ${data.updated} updated${skipped}).`);
      dismissImportBanner();
      const response = await fetch("/api/ideas");
      const listData = await response.json();
      if (listData.ok) {
        const normalized = (listData.ideas || []).map(normalizeIdea);
        setIdeas(normalized);
        setSelectedId(current => current || normalized[0]?.id || null);
      }
    } catch (error) {
      showToast(error instanceof Error ? error.message : "Import failed.");
    } finally {
      setIsImporting(false);
    }
  }

  function dismissImportBanner() {
    try {
      window.localStorage.setItem(IMPORT_DISMISS_KEY, new Date().toISOString());
    } catch {
      // Storage unavailable; the banner will just come back next load.
    }
    setImportCount(0);
  }

  function copySelectedBrief() {
    if (!selectedIdea) {
      showToast("Select an idea first.");
      return;
    }
    copyText(buildBrief(selectedIdea), "Brief copied.");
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

  const platformOptions = useMemo(() => {
    const options = [...basePlatforms];
    if (selectedIdea?.platform && !options.includes(selectedIdea.platform)) {
      options.push(selectedIdea.platform);
    }
    return options;
  }, [selectedIdea?.platform]);

  return (
    <main className="appShell ideasShell">
      <header className="topbar">
        <section className="titleBlock">
          <h1>Ideas board</h1>
          <p className="subtitle">
            The single swipe file for content ideas. Paste a reference link, adapt it into a Koala angle, drag cards
            through the pipeline, and promote winners into ad briefs. Everything saves to the studio database.
          </p>
        </section>
        <section className="stats" aria-label="Ideas stats">
          <Stat value={stats.total} label="Total ideas" />
          <Stat value={stats.ready} label="Ready queue" />
          <Stat value={stats.posted} label="Posted or repeat" />
          <Stat value={stats.briefs} label="Promoted briefs" />
        </section>
      </header>

      <div className="intakeStack">
        {importCount > 0 ? (
          <section className="importBanner" aria-label="Legacy import">
            <p>
              <strong>{importCount}</strong> idea{importCount === 1 ? "" : "s"} found in browser storage from the old
              boards. Import them into the shared swipe file?
            </p>
            <div className="importActions">
              <button className="button primary" type="button" onClick={importLegacyIdeas} disabled={isImporting}>
                {isImporting ? "Importing..." : `Import ${importCount} idea${importCount === 1 ? "" : "s"}`}
              </button>
              <button className="button" type="button" onClick={dismissImportBanner} disabled={isImporting}>
                Dismiss
              </button>
            </div>
          </section>
        ) : null}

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
      </div>

      <section className="workspace">
        <section className="boardPane" aria-label="Ideas board">
          <div className="boardTools">
            <div className="filters" aria-label="Status filters">
              {filterOptions.map(option => (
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
              {lanes.map((lane, index) => (
                <div key={lane} className="laneLabel" style={{ left: 48 + index * 270 }}>
                  {lane}
                </div>
              ))}

              {loading ? <div className="canvasNote">Loading ideas...</div> : null}
              {!loading && !ideas.length ? (
                <div className="canvasNote">No ideas yet. Paste a source link above to start the swipe file.</div>
              ) : null}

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
                    {idea.sourceContentId || idea.briefId ? (
                      <div className="cardChips">
                        {idea.sourceContentId ? (
                          <a
                            className="sourceChip"
                            href="/media"
                            onPointerDown={event => event.stopPropagation()}
                          >
                            source
                          </a>
                        ) : null}
                        {idea.briefId ? (
                          <a className="sourceChip brief" href="/ads" onPointerDown={event => event.stopPropagation()}>
                            brief
                          </a>
                        ) : null}
                      </div>
                    ) : null}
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
              {selectedIdea?.briefId ? (
                <a className="button" href="/ads">
                  Open ad brief
                </a>
              ) : (
                <button
                  className="button primary"
                  type="button"
                  onClick={promoteToBrief}
                  disabled={!selectedIdea || isPromoting}
                >
                  {isPromoting ? "Promoting..." : "Promote to ad brief"}
                </button>
              )}
            </div>
            <div className="toast" role="status" aria-live="polite">
              {toast?.text || ""}
              {toast?.href ? (
                <a className="toastLink" href={toast.href}>
                  {toast.label || "Open"}
                </a>
              ) : null}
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
                  {selectedIdea.sourceContentId ? (
                    <span>
                      From the media library —{" "}
                      <a className="inlineLink" href="/media">
                        open source
                      </a>
                    </span>
                  ) : null}
                  <button className="inlineButton" type="button" onClick={refreshSelectedMetadata} disabled={isExtracting}>
                    {isExtracting ? "Fetching..." : "Refresh metadata"}
                  </button>
                </div>
              </div>

              <Field label="Title">
                <input
                  value={selectedIdea.title || ""}
                  onChange={event => handleFieldChange("title", event.target.value)}
                  onBlur={() => handleFieldBlur("title")}
                />
              </Field>
              <Field label="Source URL">
                <input
                  value={selectedIdea.sourceUrl || ""}
                  onChange={event => handleFieldChange("sourceUrl", event.target.value)}
                  onBlur={() => handleFieldBlur("sourceUrl")}
                />
              </Field>
              <div className="twoCol">
                <Field label="Platform">
                  <select
                    value={selectedIdea.platform || "Web"}
                    onChange={event => handleSelectChange("platform", event.target.value)}
                  >
                    {platformOptions.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="Status">
                  <select
                    value={selectedIdea.status || "Inbox"}
                    onChange={event => handleSelectChange("status", event.target.value)}
                  >
                    {statuses.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
              </div>
              <div className="twoCol">
                <Field label="Format">
                  <select
                    value={selectedIdea.format || "POV"}
                    onChange={event => handleSelectChange("format", event.target.value)}
                  >
                    {formats.includes(selectedIdea.format) || !selectedIdea.format ? null : (
                      <option>{selectedIdea.format}</option>
                    )}
                    {formats.map(option => (
                      <option key={option}>{option}</option>
                    ))}
                  </select>
                </Field>
                <Field label="Creator">
                  <input
                    value={selectedIdea.creator || ""}
                    onChange={event => handleFieldChange("creator", event.target.value)}
                    onBlur={() => handleFieldBlur("creator")}
                  />
                </Field>
              </div>
              <Field label="Hook">
                <textarea
                  value={selectedIdea.hook || ""}
                  onChange={event => handleFieldChange("hook", event.target.value)}
                  onBlur={() => handleFieldBlur("hook")}
                />
              </Field>
              <Field label="Original description">
                <textarea
                  value={selectedIdea.description || ""}
                  onChange={event => handleFieldChange("description", event.target.value)}
                  onBlur={() => handleFieldBlur("description")}
                />
              </Field>
              <Field label="Koala angle">
                <textarea
                  value={selectedIdea.angle || ""}
                  onChange={event => handleFieldChange("angle", event.target.value)}
                  onBlur={() => handleFieldBlur("angle")}
                />
              </Field>
              <Field label="CTA">
                <textarea
                  value={selectedIdea.cta || ""}
                  onChange={event => handleFieldChange("cta", event.target.value)}
                  onBlur={() => handleFieldBlur("cta")}
                />
              </Field>
              <Field label="Recreation notes">
                <textarea
                  value={selectedIdea.notes || ""}
                  onChange={event => handleFieldChange("notes", event.target.value)}
                  onBlur={() => handleFieldBlur("notes")}
                />
              </Field>
              <div className="twoCol">
                <Field label="Hashtags">
                  <input
                    value={(selectedIdea.hashtags || []).join(" ")}
                    onChange={event => handleFieldChange("hashtags", splitTags(event.target.value))}
                    onBlur={() => handleFieldBlur("hashtags")}
                  />
                </Field>
                <Field label="Sound/music">
                  <input
                    value={selectedIdea.musicTitle || ""}
                    onChange={event => handleFieldChange("musicTitle", event.target.value)}
                    onBlur={() => handleFieldBlur("musicTitle")}
                  />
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
            <div className="emptyState">
              {loading ? "Loading ideas..." : "Select an idea card or add a source link."}
            </div>
          )}
        </aside>
      </section>

      <style>{ideasCss}</style>
    </main>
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

function buildIdeaFields({ sourceUrl = "", hook = "", metadata = null, count = 0 }) {
  const parsed = parseSource(sourceUrl);
  const fields = {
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
    y: 92 + Math.floor(count / 4) * 190
  };

  return metadata ? applyMetadataToIdea(fields, metadata, { keepManualHook: Boolean(hook) }) : fields;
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

function normalizeIdea(idea, index = 0) {
  return {
    id: idea.id,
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
    sourceContentId: idea.sourceContentId || "",
    briefId: idea.briefId || "",
    x: Number.isFinite(idea.x) ? idea.x : 64 + (index % 4) * 290,
    y: Number.isFinite(idea.y) ? idea.y : 92 + Math.floor(index / 4) * 190,
    createdAt: idea.createdAt || new Date().toISOString(),
    updatedAt: idea.updatedAt || new Date().toISOString()
  };
}

// Fields safe to send to "create" when duplicating a card. Drops id,
// timestamps, and the source/brief links so the copy stands on its own
// (sourceContentId would otherwise dedupe back to the original card).
function editableFields(idea) {
  return {
    sourceUrl: idea.sourceUrl,
    platform: idea.platform,
    title: idea.title,
    creator: idea.creator,
    hook: idea.hook,
    format: idea.format,
    angle: idea.angle,
    cta: idea.cta,
    status: idea.status,
    description: idea.description,
    notes: idea.notes,
    thumbnailUrl: idea.thumbnailUrl,
    hashtags: idea.hashtags,
    musicTitle: idea.musicTitle,
    metadataSource: idea.metadataSource,
    metadataWarnings: idea.metadataWarnings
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

function countLegacyIdeas(raw) {
  if (!raw) return 0;
  try {
    const parsed = JSON.parse(raw);
    if (Array.isArray(parsed)) return parsed.length;
    if (Array.isArray(parsed?.ideas)) return parsed.ideas.length;
    if (Array.isArray(parsed?.items)) return parsed.items.length;
    return 0;
  } catch {
    return 0;
  }
}

function splitTags(value) {
  return String(value || "")
    .split(/[\s,]+/)
    .map(tag => tag.trim())
    .filter(Boolean);
}

function platformClass(platform) {
  const value = String(platform || "web").toLowerCase();
  if (value.includes("instagram")) return "platform-instagram";
  if (value.includes("tiktok")) return "platform-tiktok";
  if (value.includes("youtube")) return "platform-youtube";
  return "platform-web";
}

function slugify(value) {
  return String(value || "inbox")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-");
}

const ideasCss = `
.ideasShell { grid-template-rows: auto auto minmax(0, 1fr); }
.intakeStack { display: grid; }

.importBanner { display: flex; flex-wrap: wrap; gap: 12px; align-items: center; justify-content: space-between; padding: 12px 26px; border-bottom: 1px solid #efd0a3; background: #fff9ef; color: #80581d; }
.importBanner p { margin: 0; font-size: 13px; line-height: 1.4; }
.importBanner strong { font-size: 14px; }
.importActions { display: flex; gap: 8px; }

.canvasNote { position: absolute; top: 96px; left: 48px; color: var(--muted); font-size: 13px; font-weight: 700; }

.cardChips { display: flex; gap: 6px; margin-top: 10px; }
.sourceChip { display: inline-flex; align-items: center; min-height: 20px; padding: 1px 8px; border: 1px solid #bee0de; border-radius: 999px; background: #edf7f7; color: #166a69; font-size: 11px; font-weight: 800; text-decoration: none; text-transform: uppercase; letter-spacing: 0.04em; }
.sourceChip.brief { border-color: #c9d5e5; background: #eef2f8; color: #355b8a; }
.sourceChip:hover { border-color: currentColor; }

.toastLink { margin-left: 8px; color: var(--teal); font-weight: 800; text-decoration: underline; }
.inlineLink { color: var(--teal); font-weight: 700; text-decoration: underline; }

.editorHead .button { min-height: 34px; padding: 0 11px; font-size: 12px; }
`;
