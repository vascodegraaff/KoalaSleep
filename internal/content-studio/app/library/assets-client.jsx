"use client";

import { useEffect, useMemo, useRef, useState } from "react";

const SECTIONS = [
  { id: "screens", label: "App screens" },
  { id: "broll", label: "B-roll" },
  { id: "personas", label: "Personas" },
  { id: "renders", label: "Renders" },
  { id: "sourceAds", label: "Source ads" }
];

const VIDEO_EXTENSIONS = /\.(mp4|mov|webm|m4v)$/i;

export default function AssetLibraryClient({ initialSourceAds }) {
  const [brollAssets, setBrollAssets] = useState([]);
  const [personas, setPersonas] = useState([]);
  const [renders, setRenders] = useState([]);
  const [query, setQuery] = useState("");
  const [section, setSection] = useState("all");
  const [toast, setToast] = useState("");
  const [uploading, setUploading] = useState(false);
  const uploadRef = useRef(null);

  useEffect(() => {
    if (!toast) return undefined;
    const timer = window.setTimeout(() => setToast(""), 2600);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const loadBroll = () =>
    fetch("/api/broll")
      .then(response => response.json())
      .then(data => setBrollAssets(data.assets || []))
      .catch(() => setBrollAssets([]));

  useEffect(() => {
    loadBroll();
    fetch("/api/personas")
      .then(response => response.json())
      .then(data => setPersonas(data.personas || []))
      .catch(() => setPersonas([]));
    fetch("/api/renders")
      .then(response => response.json())
      .then(data => setRenders(data.renders || []))
      .catch(() => setRenders([]));
  }, []);

  const assetsBySection = useMemo(() => {
    const screens = brollAssets
      .filter(asset => asset.source.startsWith("appflow:"))
      .map(asset => ({
        key: asset.source,
        name: asset.source.replace("appflow:", ""),
        label: asset.label,
        kind: asset.kind,
        previewUrl: asset.previewUrl,
        reference: asset.source,
        url: asset.previewUrl
      }));

    const broll = brollAssets
      .filter(asset => !asset.source.startsWith("appflow:"))
      .map(asset => ({
        key: asset.source,
        name: asset.label,
        kind: asset.kind,
        previewUrl: asset.previewUrl,
        reference: asset.source,
        url: asset.previewUrl
      }));

    const personaCards = personas.flatMap(persona => {
      const cards = [];
      if (persona.canonicalImage?.url) {
        cards.push({
          key: `${persona.id}:portrait`,
          name: `${persona.name} — portrait`,
          badge: "portrait",
          kind: "image",
          previewUrl: persona.canonicalImage.url,
          url: persona.canonicalImage.url
        });
      }
      (persona.referencePack || []).forEach((image, index) => {
        if (!image?.url) return;
        cards.push({
          key: `${persona.id}:ref:${index}`,
          name: `${persona.name} — reference ${index + 1}`,
          badge: "reference",
          kind: "image",
          previewUrl: image.url,
          url: image.url
        });
      });
      return cards;
    });

    const renderCards = renders
      .filter(render => render?.file?.url)
      .map(render => ({
        key: render.id,
        name: render.label || render.briefTitle || render.file.fileName,
        badge: render.reviewStatus || "pending",
        kind: "video",
        previewUrl: render.file.url,
        url: render.file.url
      }));

    const sourceAdCards = (initialSourceAds || []).map(entry => ({
      key: entry.url,
      name: entry.fileName,
      kind: VIDEO_EXTENSIONS.test(entry.fileName) ? "video" : "image",
      previewUrl: entry.url,
      url: entry.url
    }));

    return { screens, broll, personas: personaCards, renders: renderCards, sourceAds: sourceAdCards };
  }, [brollAssets, personas, renders, initialSourceAds]);

  const filteredBySection = useMemo(() => {
    const needle = query.trim().toLowerCase();
    const matches = asset =>
      !needle ||
      [asset.name, asset.label, asset.reference].filter(Boolean).some(value => value.toLowerCase().includes(needle));
    return Object.fromEntries(Object.entries(assetsBySection).map(([id, assets]) => [id, assets.filter(matches)]));
  }, [assetsBySection, query]);

  const totalVisible = SECTIONS.reduce((sum, item) => sum + filteredBySection[item.id].length, 0);

  const copyText = async (text, message) => {
    try {
      if (navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(text);
      } else if (!fallbackCopy(text)) {
        throw new Error("copy blocked");
      }
      setToast(message);
    } catch {
      if (fallbackCopy(text)) setToast(message);
      else setToast("Copy blocked by the browser.");
    }
  };

  const uploadBroll = async event => {
    const file = event.target.files?.[0];
    event.target.value = "";
    if (!file) return;
    setUploading(true);
    try {
      const form = new FormData();
      form.append("file", file);
      const response = await fetch("/api/broll", { method: "POST", body: form });
      const data = await response.json();
      if (!data.ok) throw new Error(data.error || "Upload failed.");
      await loadBroll();
      setToast(`Uploaded ${data.asset.fileName}.`);
    } catch (error) {
      setToast(error instanceof Error ? error.message : "Upload failed.");
    } finally {
      setUploading(false);
    }
  };

  const visibleSections = SECTIONS.filter(item => section === "all" || section === item.id);

  return (
    <main className="assetShell">
      <header className="assetHeader">
        <div>
          <p className="assetKicker">Koala production assets</p>
          <h1>Asset library</h1>
        </div>
        <div className="assetHeaderActions">
          <button type="button" className="assetUpload" onClick={() => uploadRef.current?.click()} disabled={uploading}>
            {uploading ? "Uploading…" : "Upload b-roll"}
          </button>
          <input ref={uploadRef} type="file" accept="video/*,image/*" hidden onChange={uploadBroll} />
        </div>
      </header>

      <section className="assetControls" aria-label="Filters">
        <input
          className="assetSearch"
          value={query}
          onChange={event => setQuery(event.target.value)}
          placeholder="Search by filename across sections"
        />
        <div className="assetPills" role="tablist" aria-label="Sections">
          <button
            type="button"
            className={`assetPill${section === "all" ? " active" : ""}`}
            onClick={() => setSection("all")}
          >
            All <span>{totalVisible}</span>
          </button>
          {SECTIONS.map(item => (
            <button
              key={item.id}
              type="button"
              className={`assetPill${section === item.id ? " active" : ""}`}
              onClick={() => setSection(item.id)}
            >
              {item.label} <span>{filteredBySection[item.id].length}</span>
            </button>
          ))}
        </div>
      </section>

      {visibleSections.map(item => (
        <section key={item.id} className="assetSection" aria-label={item.label}>
          <div className="assetSectionHead">
            <h2>{item.label}</h2>
            <span>{filteredBySection[item.id].length}</span>
          </div>
          {item.id === "sourceAds" && !assetsBySection.sourceAds.length ? (
            <div className="assetEmpty">No imported competitor ads in the source-ads bucket yet.</div>
          ) : filteredBySection[item.id].length ? (
            <div className="assetGrid">
              {filteredBySection[item.id].map(asset => (
                <AssetCard key={asset.key} asset={asset} onCopy={copyText} />
              ))}
            </div>
          ) : (
            <div className="assetEmpty">No matches in this section.</div>
          )}
        </section>
      ))}

      {toast ? <div className="assetToast">{toast}</div> : null}
      <style>{assetCss}</style>
    </main>
  );
}

function AssetCard({ asset, onCopy }) {
  const videoRef = useRef(null);

  const playPreview = () => {
    videoRef.current?.play().catch(() => {});
  };

  const stopPreview = () => {
    const video = videoRef.current;
    if (!video) return;
    video.pause();
    video.currentTime = 0;
  };

  return (
    <article className="assetCard">
      <div className="assetPreview" onMouseEnter={playPreview} onMouseLeave={stopPreview}>
        {asset.kind === "video" ? (
          <video ref={videoRef} src={asset.previewUrl} muted playsInline loop preload="metadata" />
        ) : (
          <img src={asset.previewUrl} alt={asset.name} loading="lazy" />
        )}
        {asset.badge ? <span className={`assetBadge ${asset.badge}`}>{asset.badge}</span> : null}
      </div>
      <div className="assetName" title={asset.name}>
        {asset.name}
      </div>
      <div className="assetActions">
        {asset.reference ? (
          <button type="button" onClick={() => onCopy(asset.reference, "Reference copied.")}>
            Copy reference
          </button>
        ) : null}
        <button type="button" onClick={() => onCopy(asset.url, "URL copied.")}>
          Copy URL
        </button>
      </div>
    </article>
  );
}

function fallbackCopy(text) {
  if (typeof document === "undefined") return false;

  const textArea = document.createElement("textarea");
  textArea.value = text;
  textArea.setAttribute("readonly", "");
  textArea.style.position = "fixed";
  textArea.style.left = "-9999px";
  textArea.style.opacity = "0";
  document.body.appendChild(textArea);
  textArea.focus();
  textArea.select();

  let copied = false;
  try {
    copied = document.execCommand("copy");
  } catch {
    copied = false;
  } finally {
    document.body.removeChild(textArea);
  }

  return copied;
}

const assetCss = `
.assetShell { width: min(1280px, calc(100% - 44px)); margin: 0 auto; padding: 32px 0 64px; }
.assetHeader { display: flex; justify-content: space-between; align-items: end; gap: 24px; margin-bottom: 18px; }
.assetKicker { color: var(--muted); font-family: var(--font-mono); font-size: 11px; text-transform: uppercase; margin-bottom: 8px; }
.assetHeader h1 { font-size: 30px; line-height: 1.05; }
.assetUpload { min-height: 38px; border: 1px solid var(--line-strong); border-radius: 10px; background: var(--night); color: white; padding: 0 14px; font-size: 13px; font-weight: 760; }
.assetUpload:disabled { opacity: 0.6; }
.assetControls { display: grid; gap: 10px; margin-bottom: 22px; padding: 12px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
.assetSearch { min-height: 38px; }
.assetPills { display: flex; flex-wrap: wrap; gap: 6px; }
.assetPill { display: inline-flex; align-items: center; gap: 6px; border: 1px solid var(--line); border-radius: 999px; background: white; color: var(--ink); padding: 6px 12px; font-size: 12.5px; font-weight: 650; transition: border-color 140ms ease, background 140ms ease; }
.assetPill span { font-family: var(--font-mono); font-size: 11px; color: var(--muted); }
.assetPill:hover { border-color: var(--accent); }
.assetPill.active { background: var(--night); border-color: var(--night); color: white; }
.assetPill.active span { color: rgba(255, 255, 255, 0.7); }
.assetSection { margin-bottom: 30px; }
.assetSectionHead { display: flex; align-items: baseline; gap: 8px; margin-bottom: 10px; }
.assetSectionHead h2 { font-size: 18px; letter-spacing: -0.01em; }
.assetSectionHead span { color: var(--muted); font-family: var(--font-mono); font-size: 12px; }
.assetGrid { display: grid; grid-template-columns: repeat(auto-fill, minmax(168px, 1fr)); gap: 12px; }
.assetCard { display: grid; gap: 8px; align-content: start; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); padding: 10px; transition: border-color 140ms ease, box-shadow 140ms ease; }
.assetCard:hover { border-color: var(--accent); box-shadow: 0 0 0 2px rgba(13, 117, 102, 0.1); }
.assetPreview { position: relative; border-radius: 9px; overflow: hidden; background: #101113; aspect-ratio: 9 / 16; }
.assetPreview img, .assetPreview video { width: 100%; height: 100%; object-fit: contain; display: block; }
.assetBadge { position: absolute; top: 7px; left: 7px; border-radius: 999px; padding: 3px 8px; font-family: var(--font-mono); font-size: 10px; font-weight: 650; text-transform: uppercase; background: rgba(255, 255, 255, 0.92); color: #35393f; }
.assetBadge.approved { background: #e2f4e6; color: #1f7a37; }
.assetBadge.rejected { background: #fbe4e1; color: #b0392a; }
.assetBadge.pending { background: #fff0d8; color: #96650f; }
.assetName { font-size: 12.5px; line-height: 1.35; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.assetActions { display: flex; gap: 6px; }
.assetActions button { flex: 1; min-height: 30px; border: 1px solid var(--line); border-radius: 8px; background: white; color: var(--ink); font-size: 11.5px; font-weight: 650; transition: border-color 140ms ease, background 140ms ease; }
.assetActions button:hover { border-color: var(--accent); background: #f2f8f6; }
.assetEmpty { border: 1px dashed var(--line); border-radius: 12px; background: var(--surface); padding: 18px; color: var(--muted); font-size: 13px; }
.assetToast { position: fixed; right: 18px; bottom: 18px; z-index: 40; border: 1px solid var(--line); border-radius: 999px; background: var(--night); color: white; padding: 10px 14px; font-size: 13px; box-shadow: var(--shadow); }
@media (max-width: 720px) {
  .assetHeader { display: grid; }
  .assetGrid { grid-template-columns: repeat(2, 1fr); }
}
`;
