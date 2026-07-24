"use client";

import { useCallback, useEffect, useMemo, useState } from "react";

const LIBRARIES = [
  { key: "", label: "All sources" },
  { key: "meta", label: "Meta ads" },
  { key: "social", label: "IG / TikTok" }
];

export default function BlitzPage() {
  const [cards, setCards] = useState([]);
  const [stats, setStats] = useState(null);
  const [recentDecisions, setRecentDecisions] = useState([]);
  const [library, setLibrary] = useState("");
  const [loading, setLoading] = useState(true);
  const [dealing, setDealing] = useState(false);
  const [saving, setSaving] = useState(false);
  const [toast, setToast] = useState("");
  const [editOpen, setEditOpen] = useState(false);
  const [draft, setDraft] = useState(null);
  const [generations, setGenerations] = useState({});

  const current = cards[0] || null;
  const next = cards[1] || null;

  const loadDeck = useCallback(async () => {
    setLoading(true);
    try {
      const params = new URLSearchParams({ limit: "36" });
      if (library) params.set("library", library);
      const response = await fetch(`/api/blitz?${params}`, { cache: "no-store" });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        setToast(data.error || "Blitz deck failed to load.");
        return;
      }
      setCards(data.cards || []);
      setStats(data.stats || null);
      setRecentDecisions(data.recentDecisions || []);
      setGenerations(seedGenerations(data.cards || []));
      setEditOpen(false);
      setDraft(null);
    } catch {
      setToast("Blitz deck failed to load.");
    } finally {
      setLoading(false);
    }
  }, [library]);

  useEffect(() => {
    loadDeck();
  }, [loadDeck]);

  const dealCards = useCallback(async () => {
    if (dealing) return;
    setDealing(true);
    setToast("Dealing new cards with GPT...");
    try {
      const response = await fetch("/api/blitz", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "deal", count: 4, library })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        setToast(data.error || "Dealing new cards failed.");
        return;
      }
      setToast(`Dealt ${data.dealt} new card${data.dealt === 1 ? "" : "s"}.`);
      await loadDeck();
    } catch {
      setToast("Dealing new cards failed.");
    } finally {
      setDealing(false);
    }
  }, [dealing, library, loadDeck]);

  useEffect(() => {
    if (!toast) return undefined;
    const timer = setTimeout(() => setToast(""), 3200);
    return () => clearTimeout(timer);
  }, [toast]);

  const decide = useCallback(async (verdict, editedCard = null) => {
    const card = current;
    if (!card || saving) return;
    setSaving(true);
    try {
      const response = await fetch("/api/blitz", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          action: "decide",
          verdict,
          card,
          editedCard
        })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        setToast(data.error || "Swipe failed.");
        return;
      }
      setCards(list => list.slice(1));
      setRecentDecisions(list => [
        {
          id: `${card.id}-${Date.now()}`,
          cardId: card.id,
          verdict: data.verdict,
          ideaId: data.idea?.id || "",
          card: editedCard || card,
          createdAt: new Date().toISOString()
        },
        ...list
      ].slice(0, 12));
      setStats(currentStats => currentStats ? {
        ...currentStats,
        shown: Math.max(0, currentStats.shown - 1),
        decisions: {
          ...currentStats.decisions,
          total: (currentStats.decisions?.total || 0) + 1,
          [data.verdict]: (currentStats.decisions?.[data.verdict] || 0) + 1
        }
      } : currentStats);
      setEditOpen(false);
      setDraft(null);
      setToast(data.idea ? "Saved to Ideas." : "Rejected.");
    } catch {
      setToast("Swipe failed.");
    } finally {
      setSaving(false);
    }
  }, [current, saving]);

  const generateImage = useCallback(async (card, force = false) => {
    if (!card?.id) return;
    setGenerations(currentMap => ({
      ...currentMap,
      [card.id]: {
        ...(currentMap[card.id] || card.generatedMedia || {}),
        status: "generating",
        error: ""
      }
    }));
    try {
      const response = await fetch("/api/blitz/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ card, slot: "cover", force })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) {
        throw new Error(data.error || "Image generation failed.");
      }
      setGenerations(currentMap => ({
        ...currentMap,
        [card.id]: {
          ...(data.generation || {}),
          status: "done",
          error: ""
        }
      }));
    } catch (error) {
      setGenerations(currentMap => ({
        ...currentMap,
        [card.id]: {
          ...(currentMap[card.id] || {}),
          status: "error",
          error: error instanceof Error ? error.message : "Image generation failed."
        }
      }));
    }
  }, []);

  useEffect(() => {
    if (!current?.id) return;
    const generation = generations[current.id] || current.generatedMedia;
    if (generation?.url || generation?.status === "generating" || generation?.status === "error") return;
    generateImage(current);
  }, [current, generations, generateImage]);

  useEffect(() => {
    const onKey = event => {
      if (!current || editOpen || saving) return;
      if (event.key === "ArrowLeft") decide("rejected");
      if (event.key === "ArrowRight") decide("accepted");
      if (event.key.toLowerCase() === "e") openEdit(current);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [current, decide, editOpen, saving]);

  const openEdit = card => {
    setDraft({
      title: card.title,
      hook: card.hook,
      koalaAngle: card.koalaAngle,
      caption: card.caption,
      cta: card.cta,
      framesText: (card.frames || []).join("\n")
    });
    setEditOpen(true);
  };

  const submitEdited = () => {
    if (!draft || !current) return;
    decide("edited", {
      title: draft.title,
      hook: draft.hook,
      koalaAngle: draft.koalaAngle,
      caption: draft.caption,
      cta: draft.cta,
      frames: draft.framesText.split("\n").map(line => line.trim()).filter(Boolean)
    });
  };

  const visibleStats = useMemo(() => ([
    ["Deck", cards.length],
    ["Accepted", stats?.decisions?.accepted || 0],
    ["Rejected", stats?.decisions?.rejected || 0],
    ["Edited", stats?.decisions?.edited || 0]
  ]), [cards.length, stats]);

  return (
    <main className="blitzShell">
      <header className="blitzHead">
        <div>
          <p className="eyebrow">Blitz mode</p>
          <h1>Swipe vertical trends into Koala posts.</h1>
          <p className="blitzSub">Review one ready-to-post 9:16 concept at a time, then save the formats worth producing.</p>
        </div>
        <div className="blitzFilters" aria-label="Source filter">
          {LIBRARIES.map(entry => (
            <button
              key={entry.key || "all"}
              className={library === entry.key ? "active" : ""}
              onClick={() => setLibrary(entry.key)}
              type="button"
            >
              {entry.label}
            </button>
          ))}
          <button className="dealBtn" type="button" disabled={dealing} onClick={dealCards}>
            {dealing ? "Dealing..." : "Deal new cards"}
          </button>
        </div>
      </header>

      <section className="blitzStats" aria-label="Blitz status">
        {visibleStats.map(([label, value]) => (
          <article key={label}>
            <strong>{value}</strong>
            <span>{label}</span>
          </article>
        ))}
      </section>

      <section className="blitzStage">
        <aside className="decisionRail" aria-label="Recent decisions">
          <h2>Queue</h2>
          <p className="railNote">Right saves a vertical content idea. Left rejects. Edit tunes hook, CTA, caption, and scenes.</p>
          <div className="decisionList">
            {recentDecisions.length ? recentDecisions.map(decision => (
              <article key={decision.id} className={`decisionItem ${decision.verdict}`}>
                <span>{decision.verdict}</span>
                <strong>{decision.card?.title || decision.cardId}</strong>
              </article>
            )) : <p className="emptyRail">No swipes yet.</p>}
          </div>
        </aside>

        <section className="deckColumn" aria-label="Swipe deck">
          {loading ? (
            <div className="deckEmpty">Loading Blitz cards...</div>
          ) : current ? (
            <div className="deckWrap">
              {next ? <SwipeCard card={next} ghost /> : null}
              <SwipeCard
                card={current}
                generation={generations[current.id] || current.generatedMedia}
                disabled={saving}
                onSwipe={decide}
                onGenerate={force => generateImage(current, force)}
              />
              <div className="swipeActions">
                <button className="rejectBtn" type="button" disabled={saving} onClick={() => decide("rejected")}>
                  Pass
                </button>
                <button className="editBtn" type="button" disabled={saving} onClick={() => openEdit(current)}>
                  Edit
                </button>
                <button className="acceptBtn" type="button" disabled={saving} onClick={() => decide("accepted")}>
                  Save vertical
                </button>
              </div>
            </div>
          ) : (
            <div className="deckEmpty">
              <h2>Deck cleared</h2>
              <p>Every dealt card in this filter has a decision. Deal a fresh hand: Blitz picks the longest-running Meta ads and highest-view organic posts, then writes Koala remixes with GPT.</p>
              <button className="acceptBtn" type="button" disabled={dealing} onClick={dealCards}>
                {dealing ? "Dealing new cards..." : "Deal new cards"}
              </button>
              <button className="editBtn" type="button" onClick={loadDeck}>Reload deck</button>
            </div>
          )}
        </section>
      </section>

      {editOpen && draft ? (
        <>
          <div className="editScrim" onClick={() => setEditOpen(false)} />
          <aside className="editPanel" aria-label="Edit Blitz card">
            <header>
              <h2>Edit before saving</h2>
              <button type="button" onClick={() => setEditOpen(false)} aria-label="Close">x</button>
            </header>
            {[
              ["title", "Title"],
              ["hook", "Hook"],
              ["koalaAngle", "Koala angle"],
              ["cta", "CTA"]
            ].map(([key, label]) => (
              <label key={key}>
                <span>{label}</span>
                <input value={draft[key]} onChange={event => setDraft(currentDraft => ({ ...currentDraft, [key]: event.target.value }))} />
              </label>
            ))}
            <label>
              <span>Caption</span>
              <textarea value={draft.caption} onChange={event => setDraft(currentDraft => ({ ...currentDraft, caption: event.target.value }))} />
            </label>
            <label>
              <span>Frames</span>
              <textarea value={draft.framesText} onChange={event => setDraft(currentDraft => ({ ...currentDraft, framesText: event.target.value }))} />
            </label>
            <button className="acceptBtn" type="button" disabled={saving} onClick={submitEdited}>Save edited idea</button>
          </aside>
        </>
      ) : null}

      {toast ? <div className="blitzToast">{toast}</div> : null}
      <style>{blitzCss}</style>
    </main>
  );
}

function SwipeCard({ card, ghost = false, disabled = false, onSwipe = null, generation = null, onGenerate = null }) {
  const [drag, setDrag] = useState({ active: false, startX: 0, startY: 0, x: 0, y: 0 });
  const vertical = card.vertical || {};
  const format = card.popularFormat || {};
  const example = format.generatedExample || {};
  const slides = example.slides || (vertical.scenes || []).map(scene => scene.text).slice(0, 4);
  const dragDirection = drag.x > 24 ? "right" : drag.x < -24 ? "left" : "";
  const dragStyle = ghost ? undefined : {
    transform: `translate(${drag.x}px, ${drag.y}px) rotate(${drag.x / 24}deg)`
  };

  const beginDrag = event => {
    if (ghost || disabled || event.button > 0 || event.target.closest("button,input,textarea,video")) return;
    event.currentTarget.setPointerCapture?.(event.pointerId);
    setDrag({ active: true, startX: event.clientX, startY: event.clientY, x: 0, y: 0 });
  };

  const moveDrag = event => {
    if (!drag.active) return;
    setDrag(current => ({
      ...current,
      x: event.clientX - current.startX,
      y: event.clientY - current.startY
    }));
  };

  const endDrag = () => {
    if (!drag.active) return;
    const finalX = drag.x;
    setDrag({ active: false, startX: 0, startY: 0, x: 0, y: 0 });
    if (Math.abs(finalX) < 115 || !onSwipe) return;
    onSwipe(finalX > 0 ? "accepted" : "rejected");
  };

  return (
    <article
      className={`swipeCard${ghost ? " ghost" : ""}${drag.active ? " isDragging" : ""}${dragDirection ? ` drag-${dragDirection}` : ""}`}
      onPointerDown={beginDrag}
      onPointerMove={moveDrag}
      onPointerUp={endDrag}
      onPointerCancel={endDrag}
      style={dragStyle}
      tabIndex={ghost ? -1 : 0}
      aria-label={ghost ? undefined : "Swipe left to pass or right to save"}
    >
      {!ghost && dragDirection ? (
        <div className={`swipeStamp ${dragDirection}`}>
          {dragDirection === "right" ? "Save" : "Pass"}
        </div>
      ) : null}
      <section className="trendPane">
        <div className="sourceCard">
          <div className="sourceHead">
            <h2>Remixed From</h2>
            <span className="platformPill">{sourceLabel(card.source?.channel)}</span>
            {card.source?.provenWinner ? <span className="winnerBadge">Proven winner</span> : null}
          </div>
          <div className="sourcePhone">
            <SourceMedia source={card.source} />
          </div>
          <div className="sourceMeta">
            <strong>{card.source?.competitorName || "Unknown competitor"}</strong>
            <span>{format.originalTemplate || card.source?.hook || "Popular short-form format"}</span>
          </div>
          <SourceStats source={card.source} />
          {card.source?.url ? (
            <a className="sourceLink" href={card.source.url} target="_blank" rel="noreferrer">
              View original ↗
            </a>
          ) : null}
        </div>
        <dl className="trendMetrics">
          <div><dt>Format</dt><dd>{format.name || card.formatLabel}</dd></div>
        </dl>
      </section>

      <section className="phonePane" aria-label="Vertical content preview">
        <div className="formatChips">
          <span>{format.name || card.formatLabel}</span>
          <span>{card.formatType || card.formatLabel}</span>
          <span>{card.koalaAngle}</span>
        </div>
        <div className="phoneFrame">
          <GeneratedMedia generation={generation} card={card} onGenerate={onGenerate} />
        </div>
        <div className="generatedBrief">
          <strong>{example.headline || card.hook}</strong>
          <span>{card.formatType || card.formatLabel} · {vertical.durationSeconds || 18}s · FAL image, no text overlay</span>
          {!ghost && onGenerate ? <button type="button" onClick={() => onGenerate(true)}>Regenerate image</button> : null}
        </div>
        <div className="slideDots">
          {slides.slice(0, 5).map((slide, index) => (
            <span key={`${slide}-${index}`} className={index === 0 ? "active" : ""} />
          ))}
        </div>
      </section>

      <section className="outputPane">
        <span className="paneKicker">Generated remix</span>
        <h2>{format.remixHook || card.hook}</h2>
        <p className="whyText">{card.rationale || format.why || "Blitz keeps the viral structure and swaps in Koala's sleep angle."}</p>
        <div className="whyMeta">
          {card.koalaAngle ? <span className="whyAngle">{card.koalaAngle}</span> : null}
          {card.segment ? <span className="whySegment">{card.segment}</span> : null}
          <span className="whySignal">{card.sourceSignal || signalText(card.source)}</span>
        </div>
        <div className="platformRow">
          {(vertical.platforms || ["TikTok", "Reels", "Shorts"]).map(platform => (
            <span key={platform}>{platform}</span>
          ))}
        </div>
        <ol className="sceneList">
          {slides.slice(0, 4).map((slide, index) => (
            <li key={`${slide}-${index}`}>
              <strong>Slide {index + 1}</strong>
              <span>{slide}</span>
            </li>
          ))}
        </ol>
        <div className="receipt">
          {(vertical.pacing || []).map(item => <span key={item}>{item}</span>)}
        </div>
      </section>
    </article>
  );
}

function GeneratedMedia({ generation, card, onGenerate }) {
  if (generation?.url) {
    return <img className="generatedImage" src={generation.url} alt="" loading="lazy" />;
  }
  if (generation?.status === "generating") {
    return (
      <div className="generatedState">
        <strong>Generating with FAL</strong>
        <span>{card.formatType || card.formatLabel}</span>
      </div>
    );
  }
  return (
    <div className="generatedState">
      <strong>FAL image needed</strong>
      <span>{generation?.error || "Generate a clean visual with no text overlay."}</span>
      {onGenerate ? <button type="button" onClick={() => onGenerate(false)}>Generate image</button> : null}
    </div>
  );
}

// Matches the /media page's metric conventions (formatCompact, formatDate,
// platformShort) so numbers read the same across surfaces.
function SourceStats({ source }) {
  if (!source) return null;
  if (source.channel === "meta-ad") {
    const placements = (source.extra?.platforms || []).map(platformShort);
    return (
      <dl className="sourceStats">
        <div className="statBig">
          <dt>Days active</dt>
          <dd>{source.daysActive ? `${source.daysActive}d` : "–"}</dd>
        </div>
        <div><dt>Started</dt><dd>{formatDate(source.startAt)}</dd></div>
        <div>
          <dt>Placements</dt>
          <dd>{placements.length ? placements.slice(0, 3).join(", ") : "–"}</dd>
        </div>
      </dl>
    );
  }
  return (
    <dl className="sourceStats">
      <div><dt>Views</dt><dd>{statValue(source.views)}</dd></div>
      <div><dt>Likes</dt><dd>{statValue(source.likes)}</dd></div>
      <div><dt>Comments</dt><dd>{statValue(source.comments)}</dd></div>
      <div><dt>Engagement</dt><dd>{statValue(source.engagement)}</dd></div>
      <div><dt>Posted</dt><dd>{formatDate(source.postedAt)}</dd></div>
    </dl>
  );
}

function statValue(value) {
  return value === null || value === undefined ? "–" : formatCompact(value);
}

function formatCompact(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) return "–";
  if (number >= 1e6) return `${(number / 1e6).toFixed(number >= 1e7 ? 0 : 1)}m`;
  if (number >= 1e3) return `${(number / 1e3).toFixed(number >= 1e4 ? 0 : 1)}k`;
  return String(number);
}

function formatDate(value) {
  if (!value) return "–";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "–";
  const sameYear = date.getFullYear() === new Date().getFullYear();
  return date.toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    ...(sameYear ? {} : { year: "numeric" })
  });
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

function seedGenerations(cards) {
  const entries = [];
  for (const card of Array.isArray(cards) ? cards : []) {
    if (card?.id && card.generatedMedia?.url) {
      entries.push([card.id, { ...card.generatedMedia, status: "done", error: "" }]);
    }
  }
  return Object.fromEntries(entries);
}

function SourceMedia({ source }) {
  const [thumbFailed, setThumbFailed] = useState(false);
  if (!source) return null;
  const thumbSrc = source.thumbFile || source.thumbnailUrl
    ? `/api/media-library/${encodeURIComponent(source.id)}/thumb`
    : "";
  if (thumbSrc && !thumbFailed) {
    return <img src={thumbSrc} alt="" loading="lazy" onError={() => setThumbFailed(true)} />;
  }
  if (source.videoUrl) {
    return <video src={source.videoUrl} muted playsInline autoPlay loop controls preload="metadata" />;
  }
  return <div className="sourceTextTile">{source.hook || source.caption || "Reference"}</div>;
}

function sourceLabel(channel) {
  if (channel === "meta-ad") return "Meta ad";
  if (channel === "instagram") return "Instagram";
  if (channel === "tiktok") return "TikTok";
  return "Media";
}

function signalText(source) {
  if (!source) return "-";
  if (source.provenWinner) return `Proven winner: ${source.daysActive}d`;
  if (source.daysActive) return `${source.daysActive}d active`;
  if (source.views) return `${source.views} views`;
  if (source.likes) return `${source.likes} likes`;
  return "saved source";
}

const blitzCss = `
.blitzShell { width: min(1240px, calc(100% - 44px)); margin: 0 auto; padding: 30px 0 80px; }
.blitzHead { display: flex; justify-content: space-between; gap: 18px; align-items: end; margin-bottom: 16px; }
.eyebrow { font-family: var(--font-mono); font-size: 11px; text-transform: uppercase; letter-spacing: .08em; color: var(--accent); margin-bottom: 7px; }
.blitzHead h1 { max-width: 640px; font-size: clamp(28px, 4vw, 42px); line-height: 1.04; }
.blitzSub { max-width: 560px; margin-top: 9px; color: var(--muted); font-size: 14px; line-height: 1.5; }
.blitzFilters { display: flex; gap: 7px; flex-wrap: wrap; justify-content: flex-end; }
.blitzFilters button { min-height: 34px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--muted); padding: 0 12px; font-size: 12.5px; font-weight: 720; }
.blitzFilters button.active { background: var(--ink); border-color: var(--ink); color: #fff; }
.blitzFilters button.dealBtn { background: var(--accent-soft); border-color: var(--accent); color: var(--accent); }
.blitzFilters button.dealBtn:disabled { opacity: .58; cursor: default; }
.blitzStats { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; margin-bottom: 14px; }
.blitzStats article { border: 1px solid var(--line); border-radius: 8px; background: var(--surface); padding: 10px 13px; }
.blitzStats strong { display: block; font-family: var(--font-mono); font-size: 20px; font-weight: 500; }
.blitzStats span { color: var(--muted); font-size: 11.5px; }
.blitzStage { display: grid; grid-template-columns: 220px minmax(0, 1fr); gap: 14px; align-items: start; }
.decisionRail { border: 1px solid var(--line); border-radius: 8px; background: var(--surface); padding: 14px; position: sticky; top: calc(var(--nav-h) + 14px); }
.decisionRail h2 { font-size: 15px; margin-bottom: 6px; }
.railNote { color: var(--muted); font-size: 12px; line-height: 1.45; margin-bottom: 12px; }
.decisionList { display: grid; gap: 8px; }
.decisionItem { border: 1px solid var(--line); border-radius: 8px; padding: 8px 9px; display: grid; gap: 3px; }
.decisionItem span { width: fit-content; border-radius: 999px; padding: 2px 7px; font-size: 10px; text-transform: uppercase; font-weight: 760; background: var(--surface-soft); color: var(--muted); }
.decisionItem.accepted span, .decisionItem.edited span { background: var(--accent-soft); color: var(--accent); }
.decisionItem.rejected span { background: #f7e6e2; color: var(--coral); }
.decisionItem strong { font-size: 12px; line-height: 1.35; }
.emptyRail { color: var(--muted); font-size: 12px; }
.deckColumn { min-height: 690px; }
.deckWrap { position: relative; min-height: 720px; }
.swipeCard { position: relative; z-index: 2; display: grid; grid-template-columns: minmax(210px, .74fr) minmax(330px, 420px) minmax(270px, .92fr); gap: 16px; align-items: center; border: 1px solid var(--line); border-radius: 8px; background: color-mix(in srgb, var(--surface) 92%, var(--surface-warm)); padding: 18px; box-shadow: var(--shadow); touch-action: none; cursor: grab; user-select: none; transition: transform 180ms ease, border-color 160ms ease, box-shadow 160ms ease; }
.swipeCard:focus-visible { outline: 2px solid var(--accent); outline-offset: 3px; }
.swipeCard.isDragging { cursor: grabbing; transition: none; }
.swipeCard.drag-right { border-color: #2fbf63; box-shadow: 0 18px 48px rgba(47,191,99,.24); }
.swipeCard.drag-left { border-color: var(--coral); box-shadow: 0 18px 48px rgba(210,88,55,.22); }
.swipeCard.ghost { position: absolute; inset: 20px 28px auto 28px; z-index: 1; transform: rotate(-1.1deg) scale(.985); opacity: .28; pointer-events: none; filter: saturate(.7); }
.swipeStamp { position: absolute; top: 24px; z-index: 8; border: 3px solid currentColor; border-radius: 8px; padding: 7px 13px; font-size: 22px; font-weight: 860; letter-spacing: .08em; text-transform: uppercase; background: rgba(255,255,255,.86); transform: rotate(-9deg); }
.swipeStamp.right { right: 28px; color: #14a34a; }
.swipeStamp.left { left: 28px; color: var(--coral); transform: rotate(9deg); }
.paneKicker { width: fit-content; border: 1px solid var(--line); border-radius: 999px; padding: 4px 9px; color: var(--muted); font-size: 10.5px; font-weight: 760; text-transform: uppercase; }
.trendPane, .outputPane { min-height: 560px; display: grid; align-content: start; gap: 14px; }
.trendPane h2, .outputPane h2 { font-size: 17px; line-height: 1.2; letter-spacing: 0; }
.trendPane p { color: var(--muted); font-size: 13px; line-height: 1.5; display: -webkit-box; -webkit-line-clamp: 7; -webkit-box-orient: vertical; overflow: hidden; }
.sourceCard { display: grid; gap: 14px; border: 1px solid var(--line); border-radius: 8px; padding: 16px; background: var(--surface); box-shadow: 0 14px 32px rgba(19,20,23,.08); }
.sourceCard h2 { font-size: 15px; }
.sourceHead { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; }
.sourceHead h2 { margin-right: auto; }
.platformPill { border: 1px solid var(--line-strong); border-radius: 999px; padding: 3px 9px; font-size: 10px; font-weight: 760; text-transform: uppercase; letter-spacing: .04em; color: var(--muted); background: var(--surface-soft); }
.winnerBadge { border-radius: 999px; padding: 3px 9px; font-size: 10px; font-weight: 760; text-transform: uppercase; letter-spacing: .04em; background: #eaf7ee; color: #14a34a; }
.sourceStats { margin: 0; display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 6px; }
.sourceStats div { border: 1px solid var(--line); border-radius: 8px; padding: 6px 8px; background: rgba(255,255,255,.5); min-width: 0; }
.sourceStats dt { color: var(--muted); font-size: 9.5px; text-transform: uppercase; letter-spacing: .04em; }
.sourceStats dd { margin: 2px 0 0; font-family: var(--font-mono); font-size: 12px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.sourceStats .statBig { grid-column: 1 / -1; }
.sourceStats .statBig dd { font-size: 17px; }
.sourceLink { width: fit-content; color: var(--accent); font-size: 11.5px; font-weight: 760; text-decoration: none; }
.sourceLink:hover { text-decoration: underline; }
.sourcePhone { position: relative; aspect-ratio: 9 / 16; overflow: hidden; border-radius: 14px; background: #141519; color: #fff; }
.sourcePhone > img, .sourcePhone > video { width: 100%; height: 100%; object-fit: cover; display: block; filter: brightness(.76) saturate(.95); }
.sourceMeta { display: grid; gap: 3px; }
.sourceMeta strong { font-size: 12.5px; line-height: 1.25; }
.sourceMeta span { color: var(--muted); font-family: var(--font-mono); font-size: 11px; }
.trendMetrics { margin: 0; display: grid; gap: 8px; }
.trendMetrics div { border: 1px solid var(--line); border-radius: 8px; padding: 9px 10px; background: rgba(255,255,255,.48); }
.trendMetrics dt { color: var(--muted); font-size: 10.5px; }
.trendMetrics dd { margin: 2px 0 0; font-family: var(--font-mono); font-size: 11.5px; line-height: 1.35; }
.phonePane { display: grid; justify-items: center; gap: 8px; }
.formatChips { position: relative; z-index: 3; display: flex; flex-wrap: wrap; gap: 6px; justify-content: center; margin-bottom: -2px; }
.formatChips span { border: 1px solid var(--line); border-radius: 999px; padding: 5px 10px; background: rgba(255,255,255,.92); color: var(--muted); font-size: 11.5px; font-weight: 760; box-shadow: 0 8px 18px rgba(19,20,23,.06); }
.formatChips span:nth-child(2) { color: var(--accent); border-color: var(--accent); background: var(--accent-soft); }
.formatChips span:nth-child(3) { color: #bd0ec4; border-color: #ee91f1; background: #fff2ff; }
.phoneFrame { width: min(100%, 390px); aspect-ratio: 9 / 16; border-radius: 26px; padding: 9px; background: #141519; box-shadow: 0 18px 50px rgba(19,20,23,.24); position: relative; }
.generatedImage { width: 100%; height: 100%; object-fit: cover; display: block; border-radius: 19px; background: #222; }
.generatedState { width: 100%; height: 100%; border-radius: 19px; display: grid; place-items: center; align-content: center; gap: 9px; padding: 24px; text-align: center; color: #f8f8f4; background: radial-gradient(circle at 50% 28%, #57625d, #17191d 70%); }
.generatedState strong { font-size: 18px; }
.generatedState span { color: rgba(255,255,255,.72); font-size: 12.5px; line-height: 1.4; }
.generatedState button { min-height: 36px; border: 1px solid rgba(255,255,255,.32); border-radius: 8px; background: rgba(255,255,255,.92); color: var(--ink); padding: 0 12px; font-weight: 760; }
.generatedBrief { width: min(100%, 390px); display: grid; gap: 3px; text-align: center; }
.generatedBrief strong { font-size: 14px; line-height: 1.25; }
.generatedBrief span { color: var(--muted); font-size: 11.5px; }
.generatedBrief button { width: fit-content; justify-self: center; min-height: 28px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--muted); padding: 0 10px; font-size: 11px; font-weight: 760; }
.slideDots { display: flex; gap: 7px; justify-content: center; margin-top: -2px; }
.slideDots span { width: 8px; height: 8px; border-radius: 999px; background: #c7c7c3; }
.slideDots span.active { background: var(--accent); }
.sourceTextTile { height: 100%; display: grid; place-items: center; padding: 24px; color: rgba(255,255,255,.14); font-family: var(--font-display); font-size: 22px; font-style: italic; line-height: 1.15; text-align: center; background: linear-gradient(150deg, #2f3434, #7f8a72); }
.platformRow { display: flex; flex-wrap: wrap; gap: 6px; }
.platformRow span { border: 1px solid var(--line); border-radius: 999px; padding: 5px 9px; font-size: 11px; font-weight: 760; color: var(--muted); background: var(--surface); }
.whyText { color: var(--muted); font-size: 13px; line-height: 1.5; }
.whyMeta { display: flex; flex-wrap: wrap; gap: 6px; }
.whyMeta span { border: 1px solid var(--line); border-radius: 999px; padding: 4px 9px; font-size: 11px; font-weight: 760; color: var(--muted); background: var(--surface); }
.whyMeta .whyAngle { color: var(--accent); border-color: var(--accent); background: var(--accent-soft); }
.whyMeta .whySignal { font-family: var(--font-mono); font-weight: 500; }
.sceneList { margin: 0; padding: 0; display: grid; gap: 8px; list-style: none; }
.sceneList li { border: 1px solid var(--line); border-radius: 8px; padding: 9px 10px; background: rgba(255,255,255,.5); display: grid; gap: 4px; }
.sceneList strong { font-size: 11px; color: var(--accent); text-transform: uppercase; }
.sceneList span { font-size: 13px; line-height: 1.38; }
.receipt { display: grid; gap: 7px; margin-top: auto; }
.receipt span { border: 1px solid var(--line); border-radius: 8px; padding: 8px 10px; color: var(--muted); font-size: 12px; line-height: 1.35; background: var(--surface); }
.swipeActions { width: min(420px, 100%); margin: 12px auto 0; display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 9px; }
.swipeActions button, .deckEmpty button, .editPanel button { min-height: 42px; border-radius: 8px; font-weight: 760; border: 1px solid var(--line-strong); }
.rejectBtn { background: #fff; color: var(--coral); }
.editBtn { background: var(--surface); color: var(--ink); }
.acceptBtn { background: var(--ink); border-color: var(--ink) !important; color: #fff; }
.swipeActions button:disabled { opacity: .58; cursor: default; }
.deckEmpty { min-height: 560px; border: 1px dashed var(--line-strong); border-radius: 8px; background: var(--surface); display: grid; gap: 10px; place-items: center; align-content: center; text-align: center; color: var(--muted); padding: 28px; }
.deckEmpty h2 { color: var(--ink); font-size: 20px; }
.deckEmpty p { max-width: 460px; line-height: 1.5; }
.editScrim { position: fixed; inset: var(--nav-h) 0 0; background: rgba(19,20,23,.25); z-index: 70; }
.editPanel { position: fixed; top: var(--nav-h); right: 0; bottom: 0; width: min(460px, 96vw); z-index: 71; background: var(--surface); border-left: 1px solid var(--line); padding: 18px; overflow: auto; display: grid; gap: 12px; align-content: start; }
.editPanel header { display: flex; justify-content: space-between; align-items: center; }
.editPanel header h2 { font-size: 18px; }
.editPanel header button { width: 32px; height: 32px; border-radius: 999px; border: 1px solid var(--line-strong); background: var(--surface); }
.editPanel label { display: grid; gap: 5px; color: var(--muted); font-size: 12px; font-weight: 680; }
.editPanel input, .editPanel textarea { border: 1px solid var(--line-strong); border-radius: 8px; padding: 9px 10px; background: var(--surface); color: var(--ink); }
.editPanel textarea { min-height: 118px; resize: vertical; line-height: 1.45; }
.blitzToast { position: fixed; left: 50%; bottom: 22px; transform: translateX(-50%); z-index: 90; background: var(--ink); color: #fff; border-radius: 8px; padding: 10px 15px; font-size: 13px; box-shadow: var(--shadow); }
@media (max-width: 1120px) {
  .swipeCard { grid-template-columns: minmax(320px, 420px) minmax(260px, 1fr); justify-content: center; }
  .trendPane { display: none; }
}
@media (max-width: 860px) {
  .blitzHead { display: grid; }
  .blitzStage { grid-template-columns: 1fr; }
  .deckColumn { order: 1; }
  .decisionRail { order: 2; position: static; }
  .swipeCard { grid-template-columns: minmax(150px, 190px) minmax(230px, 240px); justify-content: center; justify-items: center; }
  .trendPane { display: grid; min-height: auto; align-content: center; }
  .sourceCard { padding: 11px; gap: 9px; }
  .sourceCard h2 { font-size: 13px; }
  .sourceMeta strong { font-size: 11.5px; }
  .trendMetrics { display: none; }
  .outputPane { display: none; }
  .phoneFrame { width: min(100%, 240px); }
  .swipeActions { position: fixed; left: 50%; bottom: 14px; transform: translateX(-50%); z-index: 78; width: min(420px, calc(100vw - 220px)); background: rgba(250,250,247,.86); backdrop-filter: blur(12px); border: 1px solid var(--line); border-radius: 10px; padding: 8px; box-shadow: 0 12px 28px rgba(19,20,23,.16); }
}
@media (max-width: 640px) {
  .blitzShell { width: min(100% - 24px, 1240px); padding-top: 20px; }
  .blitzStats { grid-template-columns: repeat(2, 1fr); }
  .swipeCard { grid-template-columns: 1fr; }
  .trendPane { display: none; }
  .swipeActions { grid-template-columns: 1fr; width: min(360px, calc(100vw - 28px)); }
  .phoneFrame { width: min(100%, 240px); }
  .generatedBrief strong { font-size: 13px; }
}
`;
