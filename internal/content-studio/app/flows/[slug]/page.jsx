import Link from "next/link";

export const dynamic = "force-dynamic";

export default async function AppFlowViewer({ params, searchParams }) {
  const { slug } = await params;
  const { v } = await searchParams;
  const safeSlug = /^[a-z0-9][a-z0-9-]*$/.test(slug || "") ? slug : "";
  const requestedVersion = Array.isArray(v) ? v[0] : v;
  const safeVersion = /^[a-z0-9_-]{1,100}$/i.test(requestedVersion || "")
    ? requestedVersion
    : Date.now().toString(36);
  const assetUrl = asset => `/api/app-flows/${safeSlug}/${asset}?v=${encodeURIComponent(safeVersion)}`;

  return (
    <main className="viewerShell">
      <header className="viewerBar">
        <div>
          <Link href="/flows">← App Flow Library</Link>
          <strong>{safeSlug.replaceAll("-", " ")}</strong>
        </div>
        <div>
          <a className="viewerManifest" href={assetUrl("manifest")} target="_blank" rel="noreferrer">Manifest</a>
          <a className="viewerPrimary" href={assetUrl("board")} target="_blank" rel="noreferrer">
            Open full canvas ↗
          </a>
        </div>
      </header>
      {safeSlug ? (
        <iframe
          className="flowFrame"
          src={assetUrl("board")}
          title={`${safeSlug} app flow`}
          sandbox="allow-scripts allow-same-origin allow-downloads allow-modals"
        />
      ) : (
        <div className="viewerError">Unknown app flow.</div>
      )}
      <style>{`
        .viewerShell { height:calc(100vh - var(--nav-h)); display:grid; grid-template-rows:auto minmax(0,1fr); overflow:hidden; }
        .viewerBar { display:flex; justify-content:space-between; align-items:center; gap:18px; padding:10px 18px; border-bottom:1px solid var(--line); background:var(--surface); }
        .viewerBar > div { display:flex; align-items:center; gap:11px; min-width:0; }
        .viewerBar a { color:var(--muted); font-size:11px; font-weight:650; text-decoration:none; }
        .viewerBar strong { overflow:hidden; font-family:var(--font-mono); font-size:11px; font-weight:500; text-overflow:ellipsis; text-transform:capitalize; white-space:nowrap; }
        .viewerBar .viewerPrimary { padding:8px 10px; border-radius:8px; background:var(--ink); color:#fff; }
        .flowFrame { width:100%; height:100%; border:0; background:#f4f4f6; }
        .viewerError { display:grid; place-items:center; color:var(--muted); }
        @media (max-width:620px) { .viewerBar strong, .viewerManifest { display:none; } }
      `}</style>
    </main>
  );
}
