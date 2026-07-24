#!/usr/bin/env python3
"""Build a self-contained BitePal board that pastes directly into Figma.

The output follows the offline-board pattern from the project-local
``figma-app-flow`` skill: every screenshot is embedded, the browser view is a
structured flow board, and the toolbar creates an SVG/HTML clipboard payload
that Figma can paste. A downloadable SVG is included as a fallback for browsers
that block rich clipboard access on ``file://`` pages.

Usage:
    python3 scripts/generate_bitepal_figma_board.py
"""

from __future__ import annotations

import base64
import html
import json
from pathlib import Path

from generate_bitepal_flow import FLOWS


ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "design" / "bitepal-flow" / "screens"
OUTPUT = ROOT / "design" / "bitepal-flow" / "figma-copy.html"

SCREEN_WIDTH = 210
SCREEN_HEIGHT = 476
CARD_GAP = 28
ROW_GAP = 104
BOARD_PADDING = 96
BOARD_COLUMNS = 12
LABEL_HEIGHT = 42


BOARD_GROUPS = [
    ("01", "Onboarding & Personalization", 0, 39),
    ("02", "Plan, Paywall & Account", 40, 52),
    ("03", "Today, Pet Care & Fasting Runtime", 53, 78),
    ("04", "Food Logging & Review", 79, 135),
    ("05", "Water Logging", 136, 143),
    ("06", "Fasting Setup & Settings", 144, 157),
    ("07", "Weight & Day Navigation", 158, 165),
    ("08", "Statistics & Settings", 166, 191),
]


def image_data_url(path: Path) -> str:
    payload = base64.b64encode(path.read_bytes()).decode("ascii")
    return f"data:image/jpeg;base64,{payload}"


def title_map() -> dict[int, str]:
    titles: dict[int, str] = {}
    for flow in FLOWS:
        for number, title, _note, _kind in flow["nodes"]:
            titles.setdefault(number, title)
    return titles


def render() -> str:
    paths = sorted(SOURCE_DIR.glob("bitepal_*.jpg"))
    if len(paths) != 192:
        raise RuntimeError(f"Expected 192 BitePal screenshots, found {len(paths)}")

    assets = {
        int(path.stem.rsplit("_", 1)[1]): image_data_url(path)
        for path in paths
    }
    titles = title_map()
    groups = [
        {
            "order": order,
            "title": title,
            "screens": [
                {
                    "number": number,
                    "title": titles.get(number, f"BitePal Screen {number:03d}"),
                }
                for number in range(start, end + 1)
                if number in assets
            ],
        }
        for order, title, start, end in BOARD_GROUPS
    ]

    # JSON is safe here because the payloads are base64 and labels are serialized.
    assets_json = json.dumps(assets, separators=(",", ":"))
    groups_json = json.dumps(groups, separators=(",", ":"))

    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>BitePal — Copy to Figma</title>
  <style>
    :root {{
      --bg: #eceef2;
      --panel: rgba(255, 255, 255, 0.96);
      --ink: #1b1d24;
      --muted: #666a78;
      --line: #d6d9e1;
      --brand: #38a56c;
      --brand-dark: #23784b;
      --screen-w: {SCREEN_WIDTH}px;
      --screen-h: {SCREEN_HEIGHT}px;
      --zoom: 1;
    }}
    * {{ box-sizing: border-box; }}
    html {{ scroll-behavior: smooth; }}
    body {{
      margin: 0;
      min-width: 1180px;
      color: var(--ink);
      background: var(--bg);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Inter, sans-serif;
    }}
    button, input {{ font: inherit; }}
    .toolbar {{
      position: sticky;
      top: 0;
      z-index: 20;
      display: flex;
      align-items: center;
      gap: 10px;
      min-height: 66px;
      padding: 10px 18px;
      background: rgba(250, 250, 252, 0.94);
      border-bottom: 1px solid var(--line);
      box-shadow: 0 6px 24px rgba(26, 29, 38, 0.08);
      backdrop-filter: blur(18px);
    }}
    .toolbar strong {{ margin-right: 10px; font-size: 14px; }}
    .button {{
      appearance: none;
      min-height: 40px;
      padding: 0 15px;
      border: 1px solid transparent;
      border-radius: 10px;
      background: var(--brand);
      color: white;
      font-weight: 700;
      cursor: pointer;
    }}
    .button:hover {{ background: var(--brand-dark); }}
    .button.secondary {{
      border-color: var(--line);
      background: white;
      color: var(--ink);
    }}
    .button.secondary:hover {{ background: #f5f6f8; }}
    .zoom {{
      display: inline-flex;
      align-items: center;
      gap: 8px;
      margin-left: auto;
      color: var(--muted);
      font-size: 12px;
    }}
    .zoom input {{ width: 110px; accent-color: var(--brand); }}
    .status {{ min-width: 230px; color: var(--muted); font-size: 12px; }}
    .instructions {{
      display: grid;
      grid-template-columns: 1.2fr repeat(3, 1fr);
      gap: 12px;
      margin: 24px;
      padding: 18px;
      border: 1px solid var(--line);
      border-radius: 18px;
      background: var(--panel);
    }}
    .instructions h1 {{ margin: 0 0 8px; font-size: 28px; letter-spacing: -0.03em; }}
    .instructions p {{ margin: 0; color: var(--muted); font-size: 13px; line-height: 1.45; }}
    .step {{
      display: flex;
      gap: 10px;
      align-items: flex-start;
      padding: 12px;
      border-radius: 12px;
      background: #f5f6f8;
    }}
    .step b {{
      display: grid;
      flex: 0 0 24px;
      width: 24px;
      height: 24px;
      place-items: center;
      border-radius: 999px;
      background: var(--ink);
      color: white;
      font-size: 12px;
    }}
    .viewport {{ overflow: auto; padding: 0 24px 72px; }}
    .board {{
      width: max-content;
      transform: scale(var(--zoom));
      transform-origin: top left;
    }}
    .group {{
      width: {BOARD_COLUMNS * SCREEN_WIDTH + (BOARD_COLUMNS - 1) * CARD_GAP + 64}px;
      margin: 0 0 44px;
      padding: 28px 32px 34px;
      border: 1px solid var(--line);
      border-radius: 24px;
      background: rgba(255,255,255,0.72);
    }}
    .groupHead {{
      display: flex;
      align-items: baseline;
      gap: 12px;
      margin-bottom: 22px;
    }}
    .groupHead span {{ color: var(--brand-dark); font-size: 12px; font-weight: 800; letter-spacing: .12em; }}
    .groupHead h2 {{ margin: 0; font-size: 23px; letter-spacing: -0.02em; }}
    .grid {{
      display: grid;
      grid-template-columns: repeat({BOARD_COLUMNS}, var(--screen-w));
      gap: {ROW_GAP}px {CARD_GAP}px;
      align-items: start;
    }}
    .card {{ width: var(--screen-w); }}
    .label {{
      height: {LABEL_HEIGHT}px;
      margin-bottom: 8px;
      overflow: hidden;
    }}
    .label strong {{ display: block; font-size: 12px; line-height: 16px; }}
    .label span {{
      display: block;
      overflow: hidden;
      color: var(--muted);
      font-size: 11px;
      line-height: 16px;
      text-overflow: ellipsis;
      white-space: nowrap;
    }}
    .screen {{
      display: block;
      width: var(--screen-w);
      height: var(--screen-h);
      border: 1px solid rgba(16, 18, 24, 0.09);
      border-radius: 22px;
      background: #e2e5ea;
      box-shadow: 0 14px 28px rgba(24, 27, 36, 0.14);
      object-fit: cover;
    }}
  </style>
</head>
<body>
  <div class="toolbar">
    <strong>Figma-ready BitePal board</strong>
    <button class="button" id="copyBoard" type="button">Copy all 192 screens to Figma</button>
    <button class="button secondary" id="downloadSvg" type="button">Download SVG fallback</button>
    <span class="status" id="status" aria-live="polite">Ready — screenshots stay local until you paste.</span>
    <label class="zoom">Preview zoom <input id="zoom" type="range" min="35" max="100" value="58"><span id="zoomValue">58%</span></label>
  </div>

  <section class="instructions">
    <div>
      <h1>BitePal app-flow board</h1>
      <p>All 192 screenshots are embedded in this file and organized into eight Figma sections. The clipboard payload contains the full-resolution source images and labels.</p>
    </div>
    <div class="step"><b>1</b><p>Click <strong>Copy all 192 screens</strong>.</p></div>
    <div class="step"><b>2</b><p>Open a blank Figma Design page.</p></div>
    <div class="step"><b>3</b><p>Paste with <strong>⌘V</strong>. If blocked, drag in the downloaded SVG.</p></div>
  </section>

  <main class="viewport"><div class="board" id="board"></div></main>

  <script>
    const ASSETS = {assets_json};
    const GROUPS = {groups_json};
    const CONFIG = {{
      screenWidth: {SCREEN_WIDTH},
      screenHeight: {SCREEN_HEIGHT},
      gapX: {CARD_GAP},
      gapY: {ROW_GAP},
      columns: {BOARD_COLUMNS},
      padding: {BOARD_PADDING},
      labelHeight: {LABEL_HEIGHT},
    }};

    const board = document.getElementById("board");
    const status = document.getElementById("status");
    const copyButton = document.getElementById("copyBoard");
    const downloadButton = document.getElementById("downloadSvg");
    const zoom = document.getElementById("zoom");
    const zoomValue = document.getElementById("zoomValue");

    function escapeHtml(value) {{
      return String(value)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/\"/g, "&quot;");
    }}

    function renderBoard() {{
      board.innerHTML = GROUPS.map(group => `
        <section class="group">
          <div class="groupHead"><span>${{escapeHtml(group.order)}}</span><h2>${{escapeHtml(group.title)}}</h2></div>
          <div class="grid">
            ${{group.screens.map(screen => `
              <article class="card">
                <div class="label"><strong>${{String(screen.number).padStart(3, "0")}}</strong><span>${{escapeHtml(screen.title)}}</span></div>
                <img class="screen" src="${{ASSETS[screen.number]}}" alt="BitePal screen ${{screen.number}}">
              </article>`).join("")}}
          </div>
        </section>`).join("");
    }}

    function buildSvg() {{
      const groupWidth = CONFIG.padding * 2 + CONFIG.columns * CONFIG.screenWidth + (CONFIG.columns - 1) * CONFIG.gapX;
      let cursorY = CONFIG.padding + 84;
      const defs = [];
      const body = [
        `<rect width="100%" height="100%" fill="#eceef2"/>`,
        `<text x="${{CONFIG.padding}}" y="${{CONFIG.padding}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="42" font-weight="700" fill="#1b1d24">BitePal — Complete App Flow</text>`,
        `<text x="${{CONFIG.padding}}" y="${{CONFIG.padding + 34}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="15" fill="#666a78">192 reference screens organized for Koala Sleep product research</text>`,
      ];

      GROUPS.forEach((group, groupIndex) => {{
        const rows = Math.ceil(group.screens.length / CONFIG.columns);
        const groupHeight = 76 + rows * (CONFIG.labelHeight + CONFIG.screenHeight) + Math.max(0, rows - 1) * CONFIG.gapY + 54;
        body.push(`<rect x="${{CONFIG.padding - 30}}" y="${{cursorY - 38}}" width="${{groupWidth - CONFIG.padding * 2 + 60}}" height="${{groupHeight}}" rx="24" fill="#ffffff" fill-opacity="0.78" stroke="#d6d9e1"/>`);
        body.push(`<text x="${{CONFIG.padding}}" y="${{cursorY}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="13" font-weight="700" letter-spacing="2" fill="#23784b">${{escapeHtml(group.order)}}</text>`);
        body.push(`<text x="${{CONFIG.padding + 42}}" y="${{cursorY}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="25" font-weight="700" fill="#1b1d24">${{escapeHtml(group.title)}}</text>`);
        cursorY += 46;

        group.screens.forEach((screen, index) => {{
          const col = index % CONFIG.columns;
          const row = Math.floor(index / CONFIG.columns);
          const x = CONFIG.padding + col * (CONFIG.screenWidth + CONFIG.gapX);
          const y = cursorY + row * (CONFIG.labelHeight + CONFIG.screenHeight + CONFIG.gapY);
          const clipId = `clip-${{groupIndex}}-${{screen.number}}`;
          defs.push(`<clipPath id="${{clipId}}"><rect x="${{x}}" y="${{y + CONFIG.labelHeight}}" width="${{CONFIG.screenWidth}}" height="${{CONFIG.screenHeight}}" rx="22"/></clipPath>`);
          body.push(`<text x="${{x}}" y="${{y + 14}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="13" font-weight="700" fill="#1b1d24">${{String(screen.number).padStart(3, "0")}}</text>`);
          body.push(`<text x="${{x}}" y="${{y + 32}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="11" fill="#666a78">${{escapeHtml(screen.title)}}</text>`);
          body.push(`<image href="${{ASSETS[screen.number]}}" x="${{x}}" y="${{y + CONFIG.labelHeight}}" width="${{CONFIG.screenWidth}}" height="${{CONFIG.screenHeight}}" preserveAspectRatio="xMidYMid slice" clip-path="url(#${{clipId}})"/>`);
          body.push(`<rect x="${{x}}" y="${{y + CONFIG.labelHeight}}" width="${{CONFIG.screenWidth}}" height="${{CONFIG.screenHeight}}" rx="22" fill="none" stroke="#11131a" stroke-opacity="0.1"/>`);
        }});

        cursorY += rows * (CONFIG.labelHeight + CONFIG.screenHeight) + Math.max(0, rows - 1) * CONFIG.gapY + 98;
      }});

      const width = groupWidth;
      const height = cursorY + CONFIG.padding;
      return `<svg xmlns="http://www.w3.org/2000/svg" width="${{width}}" height="${{height}}" viewBox="0 0 ${{width}} ${{height}}"><defs>${{defs.join("")}}</defs>${{body.join("")}}</svg>`;
    }}

    async function richCopyFallback(svg) {{
      const host = document.createElement("div");
      host.contentEditable = "true";
      host.style.position = "fixed";
      host.style.left = "-100000px";
      host.style.top = "0";
      host.innerHTML = svg;
      document.body.appendChild(host);
      const range = document.createRange();
      range.selectNodeContents(host);
      const selection = window.getSelection();
      selection.removeAllRanges();
      selection.addRange(range);
      const copied = document.execCommand("copy");
      selection.removeAllRanges();
      host.remove();
      if (!copied) throw new Error("Browser blocked rich clipboard copy");
    }}

    async function copyBoard() {{
      copyButton.disabled = true;
      status.textContent = "Building the embedded Figma payload…";
      await new Promise(resolve => requestAnimationFrame(resolve));
      const svg = buildSvg();
      const richHtml = `<!doctype html><html><body>${{svg}}</body></html>`;
      try {{
        if (navigator.clipboard && window.ClipboardItem) {{
          await navigator.clipboard.write([new ClipboardItem({{
            "text/html": new Blob([richHtml], {{ type: "text/html" }}),
            "text/plain": new Blob([svg], {{ type: "text/plain" }}),
          }})]);
        }} else {{
          await richCopyFallback(svg);
        }}
        status.textContent = "Copied 192 screens — switch to Figma and press ⌘V.";
      }} catch (error) {{
        try {{
          await richCopyFallback(svg);
          status.textContent = "Copied 192 screens — switch to Figma and press ⌘V.";
        }} catch (fallbackError) {{
          status.textContent = "Clipboard blocked. Use Download SVG and drag it into Figma.";
        }}
      }} finally {{
        copyButton.disabled = false;
      }}
    }}

    function downloadSvg() {{
      status.textContent = "Preparing SVG download…";
      const svg = buildSvg();
      const blob = new Blob([svg], {{ type: "image/svg+xml;charset=utf-8" }});
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = "bitepal-complete-app-flow.svg";
      document.body.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
      status.textContent = "Downloaded bitepal-complete-app-flow.svg.";
    }}

    zoom.addEventListener("input", () => {{
      const value = Number(zoom.value);
      document.documentElement.style.setProperty("--zoom", String(value / 100));
      zoomValue.textContent = `${{value}}%`;
    }});
    copyButton.addEventListener("click", copyBoard);
    downloadButton.addEventListener("click", downloadSvg);
    document.documentElement.style.setProperty("--zoom", "0.58");
    renderBoard();
  </script>
</body>
</html>
"""


def main() -> None:
    OUTPUT.write_text(render(), encoding="utf-8")
    size_mb = OUTPUT.stat().st_size / (1024 * 1024)
    print(f"Wrote {OUTPUT} ({size_mb:.1f} MB, 192 embedded screenshots)")


if __name__ == "__main__":
    main()
