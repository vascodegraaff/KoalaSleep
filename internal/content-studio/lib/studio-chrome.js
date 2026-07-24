// Shared studio header for pages served as raw HTML (canvas, flow, wiki),
// mirroring the React StudioNav so navigation is identical everywhere.

const LINKS = [
  ["/", "Overview"],
  ["/growth", "Competitors"],
  ["/media", "Media"],
  ["/blitz", "Blitz"],
  ["/video-inbox", "Video Inbox"],
  ["/ideas", "Ideas"],
  ["/ads", "Ads"],
  ["/library", "Library"],
  ["/prompts", "Prompts"],
  ["/brand", "Brand"],
  ["/flow/", "App flow"]
];

export function injectStudioChrome(html, activePath, { cta } = {}) {
  const links = LINKS.map(([href, label]) => {
    const active = href === "/" ? activePath === "/" : activePath.startsWith(href.replace(/\/$/, ""));
    return `<a class="scLink${active ? " active" : ""}" href="${href}">${label}</a>`;
  }).join("");

  const ctaHtml = cta
    ? `<a class="scCta" href="${cta.href}">${cta.label}</a>`
    : "";

  const nav = `
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Instrument+Sans:ital,wght@0,400..700;1,400..700&display=swap">
<style>
  .studioChrome { position: sticky; top: 0; z-index: 2000; display: flex; align-items: center; gap: 20px; height: 48px; padding: 0 20px; background: rgba(255,255,255,.92); backdrop-filter: blur(14px); border-bottom: 1px solid #e5e5e1; font-family: "Instrument Sans", system-ui, sans-serif; box-sizing: border-box; }
  .studioChrome .scBrand { display: inline-flex; align-items: center; gap: 9px; color: #131417; text-decoration: none; font-weight: 650; font-size: 14px; letter-spacing: -0.01em; }
  .studioChrome .scMark { width: 23px; height: 23px; display: grid; place-items: center; border-radius: 7px; background: #131417; color: #fff; font-family: Georgia, serif; font-style: italic; font-size: 13px; line-height: 1; }
  .studioChrome .scLinks { display: flex; gap: 2px; align-items: center; }
  .studioChrome .scLink { padding: 6px 11px; border-radius: 8px; color: #6e7178; text-decoration: none; font-size: 13.5px; font-weight: 550; transition: color 120ms ease, background 120ms ease; }
  .studioChrome .scLink:hover { color: #131417; background: #eeeeeb; }
  .studioChrome .scLink.active { color: #131417; background: #eeeeeb; font-weight: 650; }
  .studioChrome .scCta { margin-left: auto; padding: 7px 13px; border-radius: 8px; background: #131417; color: #fff; text-decoration: none; font-size: 12.5px; font-weight: 650; white-space: nowrap; }
  .studioChrome .scCta:hover { background: #2a2c33; }
  /* Existing sticky page headers slide in under the studio chrome. */
  .topbar, .toolbar { top: 48px !important; }
</style>
<nav class="studioChrome" aria-label="Koala Studio">
  <a class="scBrand" href="/"><span class="scMark">K</span>Koala Studio</a>
  <div class="scLinks">${links}</div>
  ${ctaHtml}
</nav>`;

  return html.replace(/<body([^>]*)>/i, `<body$1>${nav}`);
}
