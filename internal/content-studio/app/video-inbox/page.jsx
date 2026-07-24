"use client";

import { useEffect, useMemo, useRef, useState } from "react";

const PREVIEW_PLATFORMS = new Set(["TikTok", "Instagram Reel", "YouTube"]);

export default function VideoInbox() {
  const [items, setItems] = useState([]);
  const [dropText, setDropText] = useState("");
  const [notes, setNotes] = useState("");
  const [search, setSearch] = useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState(null);
  const [activeItem, setActiveItem] = useState(null);
  const messageTimer = useRef(null);
  const metadataRetryIds = useRef(new Set());

  useEffect(() => {
    let cancelled = false;

    fetch("/api/video-inbox")
      .then(async response => {
        const data = await response.json();
        if (!response.ok || !data.ok) throw new Error(data.error || "Video inbox could not be loaded.");
        if (!cancelled) setItems(data.ideas || []);
      })
      .catch(error => {
        if (!cancelled) showMessage(error.message || "Video inbox could not be loaded.", "error");
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });

    return () => {
      cancelled = true;
      window.clearTimeout(messageTimer.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    if (!activeItem) return undefined;
    const previousOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";

    function closeOnEscape(event) {
      if (event.key === "Escape") setActiveItem(null);
    }
    window.addEventListener("keydown", closeOnEscape);

    return () => {
      document.body.style.overflow = previousOverflow;
      window.removeEventListener("keydown", closeOnEscape);
    };
  }, [activeItem]);

  useEffect(() => {
    if (loading) return;
    const unresolvedTikToks = items
      .filter(item => item.platform === "TikTok" && !tiktokPostId(item) && !metadataRetryIds.current.has(item.id))
      .slice(0, 8);

    for (const item of unresolvedTikToks) {
      metadataRetryIds.current.add(item.id);
      enrichPreview(item);
    }
    // Each item is attempted once per page session; successful metadata updates
    // flow back through `items` without creating a retry loop.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [items, loading]);

  const visibleItems = useMemo(() => {
    const query = search.trim().toLowerCase();
    if (!query) return items;
    return items.filter(item =>
      [item.title, item.platform, item.sourceUrl, item.notes, item.creator]
        .filter(Boolean)
        .some(value => String(value).toLowerCase().includes(query))
    );
  }, [items, search]);

  function showMessage(text, tone = "success") {
    window.clearTimeout(messageTimer.current);
    setMessage({ text, tone });
    messageTimer.current = window.setTimeout(() => setMessage(null), 4200);
  }

  async function handleSubmit(event) {
    event.preventDefault();
    if (!dropText.trim()) {
      showMessage("Paste a video link first.", "error");
      return;
    }

    setSaving(true);
    try {
      const response = await fetch("/api/video-inbox", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text: dropText, notes })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) throw new Error(data.error || "The links could not be saved.");

      const accepted = [...(data.saved || []), ...(data.existing || [])];
      setItems(current => uniqueById([...accepted, ...current]));
      setDropText("");
      setNotes("");

      const savedCount = data.saved?.length || 0;
      const existingCount = data.existing?.length || 0;
      const invalidCount = data.invalid?.length || 0;
      const parts = [
        savedCount ? `${savedCount} saved` : "",
        existingCount ? `${existingCount} already in your inbox` : "",
        invalidCount ? `${invalidCount} skipped` : ""
      ].filter(Boolean);
      showMessage(parts.join(" · ") || "Saved to your video inbox.");

      for (const item of data.saved || []) {
        if (PREVIEW_PLATFORMS.has(item.platform)) enrichPreview(item);
      }
    } catch (error) {
      showMessage(error instanceof Error ? error.message : "The links could not be saved.", "error");
    } finally {
      setSaving(false);
    }
  }

  async function enrichPreview(item) {
    try {
      const metadataResponse = await fetch("/api/video-metadata", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ url: item.sourceUrl })
      });
      const metadataData = await metadataResponse.json();
      if (!metadataResponse.ok || !metadataData.ok) return;

      const metadata = metadataData.metadata || {};
      const patch = compact({
        title: metadata.title || metadata.description,
        platform: metadata.platform,
        creator: metadata.authorName,
        description: metadata.description,
        hook: metadata.hookSuggestion || metadata.description,
        thumbnailUrl: metadata.thumbnailUrl,
        hashtags: metadata.hashtags?.length ? metadata.hashtags : undefined,
        musicTitle: metadata.musicTitle,
        metadataSource: metadata.source ? `video-inbox:${metadata.source}` : "video-inbox",
        metadataWarnings: metadata.warnings || [],
        sourceMetadata: {
          ...(item.sourceMetadata || {}),
          videoId: metadata.videoId || "",
          providerName: metadata.providerName || ""
        }
      });
      if (!Object.keys(patch).length) return;

      const updateResponse = await fetch("/api/ideas", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "update", id: item.id, patch })
      });
      const updateData = await updateResponse.json();
      if (!updateResponse.ok || !updateData.ok) return;
      setItems(current => current.map(entry => (entry.id === item.id ? updateData.idea : entry)));
      setActiveItem(current => (current?.id === item.id ? updateData.idea : current));
    } catch {
      // The URL is already safely stored; previews are intentionally best-effort.
    }
  }

  async function removeItem(item) {
    if (!window.confirm("Remove this saved video link?")) return;
    try {
      const response = await fetch("/api/ideas", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "delete", id: item.id })
      });
      const data = await response.json();
      if (!response.ok || !data.ok) throw new Error(data.error || "The saved link could not be removed.");
      setItems(current => current.filter(entry => entry.id !== item.id));
      showMessage("Removed from your video inbox.");
    } catch (error) {
      showMessage(error instanceof Error ? error.message : "The saved link could not be removed.", "error");
    }
  }

  function openPlayer(item) {
    setActiveItem(item);
    if (playerFor(item).generic && PREVIEW_PLATFORMS.has(item.platform)) {
      enrichPreview(item);
    }
  }

  return (
    <main className="videoInboxShell">
      <header className="videoInboxHero">
        <div>
          <span className="videoInboxEyebrow">Phone-first capture</span>
          <h1>Video <em>Inbox</em></h1>
          <p>
            Paste anything worth remembering. Every link is saved immediately and appears in the Ideas board&apos;s Inbox lane.
          </p>
        </div>
        <a className="ideasShortcut" href="/ideas">Open Ideas board →</a>
      </header>

      <section className="dropPanel" aria-labelledby="drop-title">
        <div className="dropPanelHead">
          <div>
            <h2 id="drop-title">Drop off videos</h2>
            <p>TikTok, Reels, YouTube, Vimeo, Loom, X, Facebook—or any other web link.</p>
          </div>
          <span className="savedCount">{items.length} saved</span>
        </div>

        <form onSubmit={handleSubmit}>
          <label className="dropField">
            <span>Video links</span>
            <textarea
              value={dropText}
              onChange={event => setDropText(event.target.value)}
              placeholder={"Paste one link—or several, one per line\nhttps://www.tiktok.com/...\nhttps://www.youtube.com/shorts/..."}
              rows={5}
              inputMode="url"
              autoCapitalize="none"
              autoCorrect="off"
            />
          </label>
          <label className="dropField compact">
            <span>Quick note <small>optional, applied to every link</small></span>
            <input
              value={notes}
              onChange={event => setNotes(event.target.value)}
              placeholder="Why is this useful? Hook, visual, structure…"
              maxLength={2000}
            />
          </label>
          <div className="dropActions">
            <span>Links save even when a site blocks its preview.</span>
            <button type="submit" disabled={saving}>{saving ? "Saving…" : "Save videos"}</button>
          </div>
        </form>
      </section>

      <section className="savedSection" aria-labelledby="saved-title">
        <div className="savedHead">
          <div>
            <h2 id="saved-title">Saved for later</h2>
            <p>Your latest references are first.</p>
          </div>
          <input
            className="inboxSearch"
            type="search"
            value={search}
            onChange={event => setSearch(event.target.value)}
            placeholder="Search saved videos"
            aria-label="Search saved videos"
          />
        </div>

        {loading ? <div className="emptyState">Loading your video inbox…</div> : null}
        {!loading && !visibleItems.length ? (
          <div className="emptyState">
            <strong>{search ? "No matching videos" : "Your inbox is ready"}</strong>
            <span>{search ? "Try a different search." : "Paste your first link above and it will stay here for later."}</span>
          </div>
        ) : null}

        <div className="videoGrid">
          {visibleItems.map(item => {
            const tiktokEmbed = tiktokPlayerUrl(item);
            const previewOnlyTikTok = item.platform === "TikTok";
            const engagement = engagementData(item);
            return (
              <article className="videoCard" key={item.id}>
                {tiktokEmbed ? (
                  <>
                    <div className="inlineVideoFrame">
                      <iframe
                        src={tiktokEmbed}
                        title={item.title || "TikTok video"}
                        allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen"
                        referrerPolicy="strict-origin-when-cross-origin"
                        loading="lazy"
                        allowFullScreen
                      />
                    </div>
                    <button
                      className="cardRemoveOverlay"
                      type="button"
                      onClick={() => removeItem(item)}
                      aria-label={`Remove ${item.title || "saved TikTok video"}`}
                      title="Remove saved video"
                    >×</button>
                  </>
                ) : (
                  <button
                    className="videoPreview"
                    type="button"
                    onClick={() => openPlayer(item)}
                    aria-label={`Play ${item.title || "saved video"}`}
                  >
                    {item.thumbnailUrl ? (
                      <img src={item.thumbnailUrl} alt="" loading="lazy" />
                    ) : (
                      <span className="platformMonogram">{platformMark(item.platform)}</span>
                    )}
                    <span className="playMark" aria-hidden="true">▶</span>
                  </button>
                )}
                {!tiktokEmbed && previewOnlyTikTok ? (
                  <button
                    className="cardRemoveOverlay"
                    type="button"
                    onClick={() => removeItem(item)}
                    aria-label={`Remove ${item.title || "saved TikTok video"}`}
                    title="Remove saved video"
                  >×</button>
                ) : null}
                {!tiktokEmbed && !previewOnlyTikTok ? (
                  <div className="videoCardBody">
                    <div className="videoMeta">
                      <span>{item.platform || "Web"}</span>
                      <time dateTime={item.createdAt}>{timeAgo(item.createdAt)}</time>
                    </div>
                    <h3>
                      <a href={item.sourceUrl} target="_blank" rel="noreferrer">{item.title || "Saved video"}</a>
                    </h3>
                    {item.creator ? <p className="creator">by {item.creator}</p> : null}
                    {hasEngagementData(item) ? <EngagementStrip engagement={engagement} /> : null}
                    {item.notes ? <p className="cardNotes">{item.notes}</p> : null}
                    <p className="sourceHost">{sourceHost(item.sourceUrl)}</p>
                    <div className="cardActions">
                      <a href={item.sourceUrl} target="_blank" rel="noreferrer">Open source ↗</a>
                      <button type="button" className="playHere" onClick={() => openPlayer(item)}>Play here</button>
                      <button type="button" onClick={() => removeItem(item)}>Remove</button>
                    </div>
                  </div>
                ) : null}
              </article>
            );
          })}
        </div>
      </section>

      {activeItem ? <VideoPlayer item={activeItem} onClose={() => setActiveItem(null)} /> : null}

      {message ? <div className={`inboxToast ${message.tone}`}>{message.text}</div> : null}
      <style>{videoInboxCss}</style>
    </main>
  );
}

function VideoPlayer({ item, onClose }) {
  const player = playerFor(item);

  return (
    <div className="playerBackdrop" role="presentation" onMouseDown={onClose}>
      <section
        className="playerDialog"
        role="dialog"
        aria-modal="true"
        aria-label={`Playing ${item.title || "saved video"}`}
        onMouseDown={event => event.stopPropagation()}
      >
        <header className="playerHead">
          <div>
            <span>{item.platform || "Web video"}</span>
            <h2>{item.title || "Saved video"}</h2>
          </div>
          <button type="button" onClick={onClose} aria-label="Close video player">×</button>
        </header>
        <div className={`playerStage ${player.vertical ? "vertical" : ""}`}>
          {player.type === "video" ? (
            <video src={player.src} poster={item.thumbnailUrl || undefined} controls autoPlay playsInline preload="metadata" />
          ) : (
            <iframe
              src={player.src}
              title={item.title || "Saved video player"}
              allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen"
              referrerPolicy="strict-origin-when-cross-origin"
              allowFullScreen
            />
          )}
        </div>
        <footer className="playerFoot">
          <p>
            {player.generic
              ? "This publisher does not expose a dedicated player, so the original page is embedded here. Some sites may block this."
              : "Playing inside Koala Studio."}
          </p>
          <a href={item.sourceUrl} target="_blank" rel="noreferrer">Open original ↗</a>
        </footer>
      </section>
    </div>
  );
}

function EngagementStrip({ engagement }) {
  const metrics = [
    ["Views", engagement?.views],
    ["Likes", engagement?.likes],
    ["Comments", engagement?.comments],
    ["Shares", engagement?.shares],
    ["Saves", engagement?.saves]
  ];

  return (
    <div className="engagementStrip" aria-label="TikTok engagement">
      {metrics.map(([label, value]) => (
        <span key={label} title={label}>
          <strong>{value === null || value === undefined ? "—" : compactNumber(value)}</strong>
          <small>{label}</small>
        </span>
      ))}
    </div>
  );
}

function uniqueById(items) {
  return Array.from(new Map(items.map(item => [item.id, item])).values());
}

function compact(object) {
  return Object.fromEntries(
    Object.entries(object).filter(([, value]) => value !== undefined && value !== null && value !== "")
  );
}

function sourceHost(value) {
  try {
    return new URL(value).hostname.replace(/^www\./, "");
  } catch {
    return value || "";
  }
}

function engagementData(item) {
  const engagement = item?.sourceMetadata?.engagement;
  return engagement && typeof engagement === "object" ? engagement : null;
}

function hasEngagementData(item) {
  const engagement = engagementData(item);
  return Boolean(
    engagement && [engagement.views, engagement.likes, engagement.comments, engagement.shares, engagement.saves]
      .some(value => value !== null && value !== undefined && Number.isFinite(Number(value)))
  );
}

function compactNumber(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) return "—";
  return new Intl.NumberFormat(undefined, {
    notation: number >= 1000 ? "compact" : "standard",
    maximumFractionDigits: number >= 1000 ? 1 : 0
  }).format(number);
}

function platformMark(platform) {
  if (platform === "TikTok") return "TT";
  if (platform === "Instagram Reel") return "IG";
  if (platform === "YouTube") return "YT";
  if (platform === "Facebook") return "FB";
  return String(platform || "Web").slice(0, 2).toUpperCase();
}

function tiktokPlayerUrl(item) {
  if (item?.platform !== "TikTok") return "";

  const id = tiktokPostId(item);
  if (!id) return "";
  return `https://www.tiktok.com/player/v1/${id}?autoplay=0&controls=1&music_info=1&description=1&rel=0&native_context_menu=1`;
}

function tiktokPostId(item) {
  const metadataId = String(item?.sourceMetadata?.videoId || item?.sourceMetadata?.postId || "");
  if (/^\d+$/.test(metadataId)) return metadataId;

  try {
    return new URL(item?.sourceUrl || "").pathname.match(/\/(?:video|photo)\/(\d+)/)?.[1] || "";
  } catch {
    return "";
  }
}

function playerFor(item) {
  const sourceUrl = item?.sourceUrl || "";
  let url;
  try {
    url = new URL(sourceUrl);
  } catch {
    return { type: "iframe", src: sourceUrl, generic: true };
  }

  const host = url.hostname.replace(/^www\./, "").toLowerCase();
  const pathname = url.pathname;

  if (/\.(?:mp4|webm|ogg|ogv|mov|m4v|m3u8)$/i.test(pathname)) {
    return { type: "video", src: sourceUrl };
  }

  if (host === "youtu.be" || isHost(host, "youtube.com")) {
    const id =
      (host === "youtu.be" ? pathname.split("/").filter(Boolean)[0] : "") ||
      url.searchParams.get("v") ||
      pathname.match(/^\/(?:shorts|embed|live)\/([^/?]+)/)?.[1];
    if (id && /^[\w-]{6,20}$/.test(id)) {
      return { type: "iframe", src: `https://www.youtube-nocookie.com/embed/${id}?autoplay=1&playsinline=1` };
    }
  }

  if (isHost(host, "tiktok.com")) {
    const id = tiktokPostId(item);
    if (id) {
      return {
        type: "iframe",
        src: `https://www.tiktok.com/player/v1/${id}?autoplay=1&controls=1&music_info=1&description=1`,
        vertical: true
      };
    }
  }

  if (isHost(host, "instagram.com")) {
    const match = pathname.match(/^\/(?:reel|p|tv)\/([^/?]+)/);
    if (match) {
      return { type: "iframe", src: `https://www.instagram.com/p/${match[1]}/embed/`, vertical: true };
    }
  }

  if (isHost(host, "vimeo.com")) {
    const id = pathname.match(/\/(\d+)(?:\/|$)/)?.[1];
    if (id) return { type: "iframe", src: `https://player.vimeo.com/video/${id}?autoplay=1` };
  }

  if (isHost(host, "loom.com")) {
    const id = pathname.match(/^\/(?:share|embed)\/([\w-]+)/)?.[1];
    if (id) return { type: "iframe", src: `https://www.loom.com/embed/${id}?autoplay=1` };
  }

  if (host === "x.com" || isHost(host, "twitter.com")) {
    const id = pathname.match(/\/status\/(\d+)/)?.[1];
    if (id) return { type: "iframe", src: `https://platform.twitter.com/embed/Tweet.html?id=${id}` };
  }

  if (isHost(host, "facebook.com") || host === "fb.watch") {
    return {
      type: "iframe",
      src: `https://www.facebook.com/plugins/video.php?href=${encodeURIComponent(sourceUrl)}&show_text=false&autoplay=true`
    };
  }

  if (isHost(host, "twitch.tv")) {
    const parent = typeof window === "undefined" ? "koala-growth-studio.vascoo.workers.dev" : window.location.hostname;
    const clip = pathname.match(/^\/([^/]+)$/)?.[1];
    const video = pathname.match(/^\/videos\/(\d+)/)?.[1];
    if (host === "clips.twitch.tv" && clip) {
      return { type: "iframe", src: `https://clips.twitch.tv/embed?clip=${encodeURIComponent(clip)}&parent=${encodeURIComponent(parent)}&autoplay=true` };
    }
    if (video) {
      return { type: "iframe", src: `https://player.twitch.tv/?video=v${video}&parent=${encodeURIComponent(parent)}&autoplay=true` };
    }
  }

  return { type: "iframe", src: sourceUrl, generic: true };
}

function isHost(host, domain) {
  return host === domain || host.endsWith(`.${domain}`);
}

function timeAgo(value) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "Saved";
  const seconds = Math.max(0, Math.floor((Date.now() - date.getTime()) / 1000));
  if (seconds < 60) return "Just now";
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return `${minutes}m ago`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours}h ago`;
  const days = Math.floor(hours / 24);
  if (days < 30) return `${days}d ago`;
  return date.toLocaleDateString(undefined, { month: "short", day: "numeric", year: date.getFullYear() === new Date().getFullYear() ? undefined : "numeric" });
}

const videoInboxCss = `
.videoInboxShell { width: min(1080px, calc(100% - 40px)); margin: 0 auto; padding: 42px 0 86px; }
.videoInboxHero { display: flex; align-items: end; justify-content: space-between; gap: 24px; margin-bottom: 25px; }
.videoInboxHero > div { max-width: 680px; }
.videoInboxEyebrow { display: block; margin-bottom: 9px; color: var(--accent); font-family: var(--font-mono); font-size: 10.5px; font-weight: 600; letter-spacing: .1em; text-transform: uppercase; }
.videoInboxHero h1 { font-size: clamp(34px, 6vw, 52px); line-height: .98; }
.videoInboxHero p { max-width: 620px; margin-top: 13px; color: var(--muted); font-size: 15px; line-height: 1.55; }
.ideasShortcut { flex: none; color: var(--ink); font-size: 13px; font-weight: 650; text-decoration: none; border-bottom: 1px solid var(--ink); padding-bottom: 2px; }

.dropPanel { overflow: hidden; border: 1px solid var(--line); border-radius: 18px; background: var(--surface); box-shadow: 0 18px 45px rgba(19,20,23,.06); }
.dropPanelHead { display: flex; align-items: start; justify-content: space-between; gap: 20px; padding: 21px 22px 17px; border-bottom: 1px solid var(--line); }
.dropPanelHead h2, .savedHead h2 { font-size: 18px; font-weight: 650; letter-spacing: -.015em; }
.dropPanelHead p, .savedHead p { margin-top: 5px; color: var(--muted); font-size: 12.5px; line-height: 1.45; }
.savedCount { flex: none; padding: 5px 10px; border-radius: 999px; background: var(--accent-soft); color: var(--accent); font-family: var(--font-mono); font-size: 11px; }
.dropPanel form { display: grid; gap: 14px; padding: 20px 22px 22px; }
.dropField { display: grid; gap: 7px; color: var(--ink); font-size: 12px; font-weight: 650; }
.dropField small { color: var(--muted); font-size: 11px; font-weight: 450; }
.dropField textarea, .dropField input, .inboxSearch { width: 100%; border: 1px solid var(--line-strong); border-radius: 12px; outline: 0; background: #fbfbfa; color: var(--ink); }
.dropField textarea { min-height: 132px; padding: 14px; resize: vertical; font-family: var(--font-mono); font-size: 13px; line-height: 1.55; }
.dropField input { min-height: 44px; padding: 10px 13px; font-size: 13px; }
.dropActions { display: flex; align-items: center; justify-content: space-between; gap: 18px; }
.dropActions > span { color: var(--muted); font-size: 11.5px; }
.dropActions button { min-height: 43px; border: 0; border-radius: 11px; padding: 0 20px; background: var(--ink); color: white; font-size: 13px; font-weight: 650; }
.dropActions button:disabled { cursor: wait; opacity: .55; }

.savedSection { margin-top: 36px; }
.savedHead { display: flex; align-items: end; justify-content: space-between; gap: 20px; margin-bottom: 14px; }
.inboxSearch { width: min(270px, 42vw); min-height: 38px; padding: 8px 11px; font-size: 12.5px; }
.videoGrid { display: grid; grid-template-columns: repeat(auto-fill, minmax(290px, 1fr)); gap: 14px; }
.videoCard { position: relative; overflow: hidden; border: 1px solid var(--line); border-radius: 15px; background: var(--surface); transition: transform 140ms ease, box-shadow 140ms ease, border-color 140ms ease; }
.videoCard:hover { transform: translateY(-2px); border-color: var(--line-strong); box-shadow: var(--shadow); }
.videoPreview { position: relative; display: grid; place-items: center; width: 100%; height: auto; aspect-ratio: 9 / 16; overflow: hidden; border: 0; padding: 0; background: linear-gradient(135deg, #e6efeb, #f0ece4); color: var(--ink); text-decoration: none; }
.videoPreview img { width: 100%; height: 100%; object-fit: cover; }
.videoPreview:hover .playMark { transform: scale(1.08); background: var(--accent); }
.inlineVideoFrame { position: relative; width: 100%; aspect-ratio: 9 / 16; overflow: hidden; background: #000; }
.inlineVideoFrame iframe, .inlineVideoFrame video { display: block; width: 100%; height: 100%; border: 0; object-fit: contain; background: #000; }
.cardRemoveOverlay { position: absolute; z-index: 3; top: 10px; right: 10px; display: grid; place-items: center; width: 30px; height: 30px; border: 1px solid rgba(255,255,255,.24); border-radius: 50%; background: rgba(11,12,15,.72); backdrop-filter: blur(8px); color: white; font-size: 20px; font-weight: 300; line-height: 1; opacity: .72; transition: opacity 140ms ease, background 140ms ease; }
.cardRemoveOverlay:hover, .cardRemoveOverlay:focus-visible { opacity: 1; background: rgba(150,61,50,.92); }
.platformMonogram { font-family: var(--font-display); font-size: 42px; font-style: italic; color: rgba(19,20,23,.67); }
.playMark { position: absolute; left: 13px; bottom: 12px; display: grid; place-items: center; width: 32px; height: 32px; border-radius: 50%; background: rgba(19,20,23,.84); color: white; font-size: 10px; padding-left: 2px; transition: transform 140ms ease, background 140ms ease; }
.videoCardBody { display: grid; gap: 7px; padding: 14px 15px 15px; }
.videoMeta { display: flex; align-items: center; justify-content: space-between; gap: 10px; color: var(--muted); font-family: var(--font-mono); font-size: 10px; text-transform: uppercase; letter-spacing: .04em; }
.videoCard h3 { display: -webkit-box; overflow: hidden; -webkit-line-clamp: 2; -webkit-box-orient: vertical; min-height: 38px; font-size: 14px; line-height: 1.35; font-weight: 650; }
.videoCard h3 a { color: inherit; text-decoration: none; }
.videoCard h3 a:hover { color: var(--accent); }
.creator, .sourceHost { overflow: hidden; color: var(--muted); font-size: 11.5px; text-overflow: ellipsis; white-space: nowrap; }
.engagementStrip { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); overflow: hidden; margin: 3px 0 2px; border: 1px solid var(--line); border-radius: 10px; background: #fafaf8; }
.engagementStrip > span { display: grid; min-width: 0; gap: 2px; padding: 8px 4px 7px; text-align: center; }
.engagementStrip > span + span { border-left: 1px solid var(--line); }
.engagementStrip strong { overflow: hidden; font-family: var(--font-mono); font-size: 12px; font-weight: 600; text-overflow: ellipsis; }
.engagementStrip small { overflow: hidden; color: var(--muted); font-size: 8px; font-weight: 550; letter-spacing: .02em; text-overflow: ellipsis; text-transform: uppercase; }
.cardNotes { display: -webkit-box; overflow: hidden; -webkit-line-clamp: 2; -webkit-box-orient: vertical; color: #4e5158; font-size: 12px; line-height: 1.42; }
.sourceHost { font-family: var(--font-mono); font-size: 10.5px; }
.cardActions { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 8px 12px; padding-top: 7px; border-top: 1px solid var(--line); }
.cardActions a, .cardActions button { border: 0; background: transparent; color: var(--accent); padding: 3px 0; font-size: 11.5px; font-weight: 650; text-decoration: none; }
.cardActions button { color: var(--muted); }
.cardActions .playHere { color: var(--accent); }
.emptyState { display: grid; justify-items: center; gap: 6px; padding: 52px 20px; border: 1px dashed var(--line-strong); border-radius: 15px; color: var(--muted); text-align: center; font-size: 12.5px; }
.emptyState strong { color: var(--ink); font-size: 15px; }
.inboxToast { position: fixed; z-index: 100; right: 20px; bottom: 20px; max-width: min(420px, calc(100vw - 40px)); padding: 11px 15px; border-radius: 11px; background: var(--ink); color: white; box-shadow: 0 12px 35px rgba(19,20,23,.25); font-size: 12.5px; }
.inboxToast.error { background: #963d32; }

.playerBackdrop { position: fixed; inset: 0; z-index: 200; display: grid; place-items: center; padding: 18px; background: rgba(8,9,11,.78); backdrop-filter: blur(12px); animation: playerFade 150ms ease both; }
.playerDialog { width: min(960px, 100%); max-height: calc(100dvh - 36px); overflow: hidden; border: 1px solid rgba(255,255,255,.14); border-radius: 18px; background: #111318; color: white; box-shadow: 0 30px 90px rgba(0,0,0,.46); }
.playerHead { display: flex; align-items: center; justify-content: space-between; gap: 20px; min-height: 68px; padding: 12px 14px 12px 18px; }
.playerHead > div { min-width: 0; }
.playerHead span { display: block; margin-bottom: 3px; color: #8f949d; font-family: var(--font-mono); font-size: 9.5px; letter-spacing: .08em; text-transform: uppercase; }
.playerHead h2 { overflow: hidden; font-size: 14px; font-weight: 600; text-overflow: ellipsis; white-space: nowrap; }
.playerHead button { flex: none; display: grid; place-items: center; width: 38px; height: 38px; border: 1px solid rgba(255,255,255,.12); border-radius: 50%; background: rgba(255,255,255,.07); color: white; font-size: 25px; font-weight: 300; line-height: 1; }
.playerStage { display: grid; place-items: center; width: 100%; aspect-ratio: 16 / 9; max-height: calc(100dvh - 170px); background: #000; }
.playerStage.vertical { width: min(100%, 480px); margin: 0 auto; aspect-ratio: 9 / 16; }
.playerStage iframe, .playerStage video { width: 100%; height: 100%; border: 0; object-fit: contain; background: #000; }
.playerFoot { display: flex; align-items: center; justify-content: space-between; gap: 20px; min-height: 54px; padding: 10px 18px; color: #8f949d; font-size: 11px; }
.playerFoot p { max-width: 650px; line-height: 1.4; }
.playerFoot a { flex: none; color: white; font-size: 11.5px; font-weight: 600; text-decoration: none; }
@keyframes playerFade { from { opacity: 0; } to { opacity: 1; } }

@media (max-width: 820px) {
  .videoGrid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}
@media (max-width: 600px) {
  .videoInboxShell { width: min(100% - 24px, 1080px); padding: 26px 0 70px; }
  .videoInboxHero { display: grid; gap: 16px; }
  .videoInboxHero p { font-size: 14px; }
  .dropPanel { border-radius: 15px; }
  .dropPanelHead, .dropPanel form { padding-left: 15px; padding-right: 15px; }
  .dropPanelHead p { max-width: 260px; }
  .dropActions { align-items: stretch; flex-direction: column; gap: 11px; }
  .dropActions button { width: 100%; min-height: 48px; font-size: 14px; }
  .savedHead { align-items: stretch; flex-direction: column; gap: 12px; }
  .inboxSearch { width: 100%; min-height: 43px; }
  .videoGrid { grid-template-columns: 1fr; width: min(100%, 430px); margin: 0 auto; }
  .videoCard h3 { min-height: auto; }
  .playerBackdrop { padding: 0; }
  .playerDialog { width: 100%; max-height: 100dvh; border: 0; border-radius: 0; }
  .playerHead { min-height: 60px; }
  .playerStage { max-height: calc(100dvh - 150px); }
  .playerStage.vertical { height: calc(100dvh - 150px); width: 100%; aspect-ratio: auto; }
  .playerFoot { min-height: 90px; align-items: start; flex-direction: column; gap: 8px; }
  .inboxToast { left: 12px; right: 12px; bottom: 12px; max-width: none; }
}
`;
