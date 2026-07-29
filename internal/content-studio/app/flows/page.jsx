"use client";

import { useEffect, useMemo, useState } from "react";

function formatBytes(bytes) {
  const value = Number(bytes) || 0;
  if (value >= 1024 ** 2) return `${(value / 1024 ** 2).toFixed(value >= 100 * 1024 ** 2 ? 0 : 1)} MB`;
  return `${Math.max(1, Math.round(value / 1024))} KB`;
}

function FlowPreview({ flow }) {
  const [failed, setFailed] = useState(false);
  const showImage = flow.hasPreview && !failed;

  return (
    <div className="flowPreview">
      {showImage ? (
        <img
          src={`/api/app-flows/${flow.slug}/preview?v=${encodeURIComponent(flow.fingerprint || flow.updatedAt || "")}`}
          alt=""
          loading="lazy"
          onError={() => setFailed(true)}
        />
      ) : (
        <div className="flowPreviewFallback"><span>{flow.title.slice(0, 1)}</span></div>
      )}
      <span className="flowOpen">Open board ↗</span>
    </div>
  );
}

export default function AppFlowsPage() {
  const [catalog, setCatalog] = useState({ flows: [], generatedAt: "" });
  const [query, setQuery] = useState("");
  const [status, setStatus] = useState("loading");

  useEffect(() => {
    fetch("/api/app-flows", { cache: "no-store" })
      .then(response => response.json())
      .then(result => {
        if (!result.ok) throw new Error(result.error || "Unable to load app flows.");
        setCatalog(result);
        setStatus("ready");
      })
      .catch(() => setStatus("error"));
  }, []);

  const flows = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (!needle) return catalog.flows;
    return catalog.flows.filter(flow =>
      [flow.title, flow.slug, flow.sourcePath, ...(flow.groupTitles || [])]
        .join(" ")
        .toLowerCase()
        .includes(needle)
    );
  }, [catalog.flows, query]);

  const screenTotal = catalog.flows.reduce((sum, flow) => sum + (Number(flow.screenCount) || 0), 0);

  return (
    <main className="flowLibrary">
      <header className="flowHero">
        <div>
          <span className="flowEyebrow">Research library</span>
          <h1>App flows, <em>ready to study</em></h1>
          <p>
            Compare complete onboarding paths, product loops, paywalls, permissions, and edge states without
            leaving Koala Studio.
          </p>
        </div>
        <div className="flowSummary" aria-label="App flow summary">
          <span><strong>{catalog.flows.length || "–"}</strong> boards</span>
          <span><strong>{screenTotal || "–"}</strong> labeled screens</span>
        </div>
      </header>

      <section className="flowControls">
        <label>
          <span>Find a flow or chapter</span>
          <input
            type="search"
            value={query}
            onChange={event => setQuery(event.target.value)}
            placeholder="YAZIO, paywall, onboarding…"
          />
        </label>
        <p>
          {catalog.generatedAt
            ? `Library refreshed ${new Date(catalog.generatedAt).toLocaleString()}`
            : "Synced from the design directory"}
        </p>
      </section>

      {status === "loading" ? <div className="flowEmpty">Loading the flow library…</div> : null}
      {status === "error" ? (
        <div className="flowEmpty">
          The flow catalog is not available yet. Run <code>npm run flows:sync</code> from Content Studio.
        </div>
      ) : null}
      {status === "ready" && flows.length === 0 ? (
        <div className="flowEmpty">No flows match “{query}”.</div>
      ) : null}

      <section className="flowGrid" aria-label="App flow boards">
        {flows.map((flow, index) => (
          <a
            className="flowCard"
            href={`/flows/${flow.slug}?v=${encodeURIComponent(flow.fingerprint || flow.updatedAt || "")}`}
            key={flow.slug}
            style={{ animationDelay: `${Math.min(index, 10) * 35}ms` }}
          >
            <FlowPreview flow={flow} />
            <div className="flowCardBody">
              <div className="flowCardTop">
                <h2>{flow.title}</h2>
                <span>{formatBytes(flow.boardBytes)}</span>
              </div>
              <p>{flow.sourcePath}</p>
              <div className="flowMeta">
                <span>{flow.screenCount ? `${flow.screenCount} screens` : "Visual board"}</span>
                <span>{flow.groupCount ? `${flow.groupCount} chapters` : "Interactive canvas"}</span>
              </div>
              {flow.groupTitles?.length ? (
                <div className="flowChapters">
                  {flow.groupTitles.slice(0, 3).map(title => <span key={title}>{title}</span>)}
                  {flow.groupTitles.length > 3 ? <span>+{flow.groupTitles.length - 3}</span> : null}
                </div>
              ) : null}
            </div>
          </a>
        ))}
      </section>

      <style>{styles}</style>
    </main>
  );
}

const styles = `
.flowLibrary { width:min(1240px, calc(100% - 48px)); margin:0 auto; padding:48px 0 84px; }
.flowHero { display:flex; justify-content:space-between; gap:36px; align-items:end; margin-bottom:28px; }
.flowHero > div:first-child { max-width:720px; display:grid; gap:10px; }
.flowEyebrow { font-family:var(--font-mono); font-size:10.5px; letter-spacing:.11em; text-transform:uppercase; color:var(--accent); }
.flowHero h1 { font-size:clamp(34px, 5vw, 52px); line-height:1; letter-spacing:-.035em; }
.flowHero h1 em { font-family:var(--font-display); font-weight:400; }
.flowHero p { max-width:650px; color:var(--muted); font-size:15px; line-height:1.55; }
.flowSummary { display:flex; gap:10px; flex-wrap:wrap; justify-content:flex-end; }
.flowSummary span { min-width:112px; padding:12px 14px; border:1px solid var(--line); border-radius:12px; background:var(--surface); color:var(--muted); font-size:11px; }
.flowSummary strong { display:block; color:var(--ink); font-family:var(--font-mono); font-size:22px; font-weight:500; margin-bottom:3px; }
.flowControls { display:flex; align-items:end; justify-content:space-between; gap:24px; padding:16px; border:1px solid var(--line); border-radius:14px; background:var(--surface); margin-bottom:18px; }
.flowControls label { display:grid; gap:6px; width:min(480px, 100%); }
.flowControls label span { font-size:11px; }
.flowControls input { min-height:42px; }
.flowControls p { color:var(--muted); font-family:var(--font-mono); font-size:10.5px; }
.flowGrid { display:grid; grid-template-columns:repeat(3, minmax(0,1fr)); gap:14px; }
.flowCard { overflow:hidden; border:1px solid var(--line); border-radius:15px; background:var(--surface); color:inherit; text-decoration:none; transition:transform 150ms ease, border-color 150ms ease, box-shadow 150ms ease; animation:fadeUp 300ms ease both; }
.flowCard:hover { transform:translateY(-3px); border-color:var(--line-strong); box-shadow:var(--shadow); }
.flowPreview { position:relative; height:220px; overflow:hidden; background:#e9e9e5; border-bottom:1px solid var(--line); }
.flowPreview img { width:100%; height:100%; object-fit:cover; object-position:top left; display:block; transition:transform 350ms ease; }
.flowCard:hover .flowPreview img { transform:scale(1.025); }
.flowPreviewFallback { width:100%; height:100%; display:grid; place-items:center; background:radial-gradient(circle at 30% 25%, #cce3db, transparent 44%), linear-gradient(135deg,#ecebe5,#deded8); }
.flowPreviewFallback span { font-family:var(--font-display); font-size:86px; color:#57665f; }
.flowOpen { position:absolute; right:10px; bottom:10px; padding:7px 10px; border-radius:8px; background:rgba(19,20,23,.88); color:#fff; font-size:11px; font-weight:650; backdrop-filter:blur(8px); }
.flowCardBody { display:grid; gap:8px; padding:15px; }
.flowCardTop { display:flex; gap:12px; justify-content:space-between; align-items:start; }
.flowCardTop h2 { font-size:17px; line-height:1.2; letter-spacing:-.015em; }
.flowCardTop > span { flex:none; font-family:var(--font-mono); color:var(--muted); font-size:9.5px; }
.flowCardBody > p { overflow:hidden; color:var(--muted); font-family:var(--font-mono); font-size:9.5px; text-overflow:ellipsis; white-space:nowrap; }
.flowMeta { display:flex; gap:7px; flex-wrap:wrap; }
.flowMeta span, .flowChapters span { padding:4px 7px; border-radius:999px; font-size:10px; }
.flowMeta span { background:var(--accent-soft); color:var(--accent); }
.flowChapters { display:flex; gap:5px; flex-wrap:wrap; padding-top:2px; }
.flowChapters span { border:1px solid var(--line); color:var(--muted); max-width:150px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
.flowEmpty { padding:44px; border:1px dashed var(--line-strong); border-radius:14px; color:var(--muted); text-align:center; }
.flowEmpty code { font-family:var(--font-mono); color:var(--ink); }
@media (max-width:980px) { .flowGrid { grid-template-columns:repeat(2,minmax(0,1fr)); } .flowHero { align-items:start; } }
@media (max-width:680px) {
  .flowLibrary { width:min(100% - 28px, 1240px); padding-top:30px; }
  .flowHero, .flowControls { display:grid; }
  .flowSummary { justify-content:start; }
  .flowControls p { display:none; }
  .flowGrid { grid-template-columns:1fr; }
}
`;
