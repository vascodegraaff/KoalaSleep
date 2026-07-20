#!/usr/bin/env python3
"""Build a self-contained HTML app-flow board from flow-manifest.json + screens/.

Same column layout and navigation arrows as the Figma board, but rendered as a single
local HTML file (screenshots embedded as base64) that opens in any browser — no Figma,
MCP, or network needed. Useful as an offline deliverable or when the Figma quota is hit.

Usage: build_html_board.py [out_html]   (default: design/figma-export/flow.html)
"""
import base64
import html as html_lib
import json
import os
import sys

SKILL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(SKILL_DIR)))
MANIFEST = os.path.join(SKILL_DIR, "flow-manifest.json")

EDGE_COLOR = {
    "tab": "#7380f2", "sheet": "#4cb3bf", "cover": "#8c73d9", "alert": "#d98c59",
    "push": "#66a68c", "dismiss": "#8084a0", "replace": "#8084a0", "state": "#73738c",
}


def b64_img(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "design/figma-export/flow.html")
    m = json.load(open(MANIFEST))
    screens = os.path.join(ROOT, m["screensDir"])
    L = m["layout"]
    FW, FH = L["frameWidth"], round(L["frameWidth"] * 852 / 393)
    GAP_X, GAP_Y, GROUP_GAP = L["frameGap"], L["rowGap"], L["groupGap"]
    LEFT, TOP = L["leftPad"], L["topPad"]
    NOTE_H = 56

    by_group = {}
    for key, node in m["nodes"].items():
        by_group.setdefault(node["group"], []).append(key)

    box, frames_html = {}, []
    y = TOP
    max_x = LEFT
    for g in m["groups"]:
        items = by_group.get(g["id"], [])
        if not items:
            continue
        x = LEFT
        row_w = len(items) * FW + max(0, len(items) - 1) * GAP_X
        frames_html.append(
            f'<div class="ghdr" style="left:{LEFT}px;top:{y-58}px;width:{row_w}px">{g["title"].upper()}</div>'
        )
        row_has_note = False
        for key in items:
            node = m["nodes"][key]
            png = os.path.join(screens, key.replace("/", "__") + ".png")
            primary = " primary" if node.get("primary") else ""
            safe_key = html_lib.escape(key, quote=True)
            safe_title = html_lib.escape(node["title"], quote=True)
            safe_type = html_lib.escape(node.get("type", ""), quote=True)
            safe_group = html_lib.escape(node.get("group", ""), quote=True)
            if os.path.exists(png):
                inner = f'<img src="{b64_img(png)}" alt="{safe_key}"/>'
            else:
                inner = '<div class="ph">no capture</div>'
            note_text = html_lib.escape(node.get("note", ""))
            note = f'<div class="note">{note_text}</div>' if node.get("note") else ""
            frames_html.append(
                f'<div class="lbl{primary}" style="left:{x}px;top:{y-26}px;width:{FW}px">{html_lib.escape(node["title"])}</div>'
                f'<div class="frame" data-key="{safe_key}" data-title="{safe_title}" data-type="{safe_type}" '
                f'data-group="{safe_group}" style="left:{x}px;top:{y}px;width:{FW}px;height:{FH}px">{inner}</div>'
                f'<div class="noteWrap" style="left:{x}px;top:{y+FH+8}px;width:{FW}px">{note}</div>'
            )
            box[key] = (x, y, FW, FH)
            row_has_note = row_has_note or bool(node.get("note"))
            x += FW + GAP_X
        max_x = max(max_x, x - GAP_X)
        y += FH + GAP_Y + (NOTE_H if row_has_note else 0)

    W = max_x + LEFT
    H = y + 120

    def edge_pts(a, b):
        ax, ay, aw, ah = a
        bx, by, bw, bh = b
        acy, bcy = ay + ah / 2, by + bh / 2
        acx, bcx = ax + aw / 2, bx + bw / 2
        if bx > ax + aw:
            return (ax + aw, acy), (bx, bcy)
        if bx + bw < ax:
            return (ax, acy), (bx + bw, bcy)
        if by > ay:
            return (acx, ay + ah), (bcx, by)
        return (acx, ay), (bcx, by + bh)

    lines, labels, markers = [], [], []
    seen_colors = set()
    for i, e in enumerate(m["edges"]):
        if e["from"] not in box or e["to"] not in box:
            continue
        (x0, y0), (x1, y1) = edge_pts(box[e["from"]], box[e["to"]])
        c = EDGE_COLOR.get(e["type"], "#8084a0")
        seen_colors.add(c)
        mid = "marker-end=\"url(#arrow-%s)\"" % c.lstrip("#")
        lines.append(
            f'<line x1="{x0:.0f}" y1="{y0:.0f}" x2="{x1:.0f}" y2="{y1:.0f}" stroke="{c}" stroke-width="2.5" {mid}/>'
        )
        if e.get("label"):
            labels.append(
                f'<text x="{(x0+x1)/2:.0f}" y="{(y0+y1)/2-6:.0f}" fill="{c}" font-size="11" '
                f'text-anchor="middle" paint-order="stroke" stroke="#f4f4f6" stroke-width="3">{html_lib.escape(e["label"])}</text>'
            )
    for c in seen_colors:
        markers.append(
            f'<marker id="arrow-{c.lstrip("#")}" markerWidth="9" markerHeight="9" refX="7" refY="3" orient="auto">'
            f'<path d="M0,0 L7,3 L0,6 Z" fill="{c}"/></marker>'
        )

    legend = " &nbsp; ".join(
        f'<span style="color:{EDGE_COLOR[t]}">&#9632;</span> {t}'
        for t in ["tab", "sheet", "cover", "alert", "push", "dismiss", "state"]
    )

    figma_config = os.path.join(ROOT, m.get("figmaConfigPath", "design/figma-export/figma.json"))
    figma_url = ""
    if os.path.exists(figma_config):
        try:
            figma_url = json.load(open(figma_config)).get("url", "")
        except (OSError, json.JSONDecodeError):
            figma_url = ""
    figma_link = (
        f'<a class="btn secondary" href="{html_lib.escape(figma_url, quote=True)}" target="_blank" '
        f'rel="noreferrer">Open Figma</a>'
        if figma_url else ""
    )
    toolbar = f"""
  <div class="toolbar">
    {figma_link}
    <button class="btn" type="button" id="copyFigmaAssets">Copy assets to Figma</button>
    <span class="copyStatus" id="copyStatus" aria-live="polite"></span>
  </div>"""

    copy_script = """
<script>
(() => {
  const boardWidth = __BOARD_WIDTH__;
  const boardHeight = __BOARD_HEIGHT__;
  const appName = __APP_NAME__;
  const status = document.getElementById("copyStatus");
  const button = document.getElementById("copyFigmaAssets");

  const px = value => Number.parseFloat(String(value || "0").replace("px", "")) || 0;
  const esc = value => String(value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");

  function frameRect(frame) {
    return {
      x: px(frame.style.left),
      y: px(frame.style.top),
      w: px(frame.style.width),
      h: px(frame.style.height),
    };
  }

  function buildSvgPayload() {
    const frames = Array.from(document.querySelectorAll(".frame[data-key]"))
      .filter(frame => frame.querySelector("img"));
    const defs = [];
    const body = [
      `<rect x="0" y="0" width="${boardWidth}" height="${boardHeight}" fill="#f4f4f6"/>`,
      `<text x="120" y="96" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="40" font-weight="700" fill="#1c1c28">${esc(appName)} - App Flow</text>`,
    ];

    frames.forEach((frame, index) => {
      const img = frame.querySelector("img");
      const rect = frameRect(frame);
      const clipId = `koalaClip${index}`;
      const label = frame.dataset.title || frame.dataset.key || "";
      defs.push(`<clipPath id="${clipId}"><rect x="${rect.x}" y="${rect.y}" width="${rect.w}" height="${rect.h}" rx="28" ry="28"/></clipPath>`);
      body.push(`<text x="${rect.x}" y="${rect.y - 10}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="15" fill="#5f6272">${esc(label)}</text>`);
      body.push(`<image href="${img.src}" x="${rect.x}" y="${rect.y}" width="${rect.w}" height="${rect.h}" preserveAspectRatio="xMidYMid slice" clip-path="url(#${clipId})"/>`);
      body.push(`<rect x="${rect.x}" y="${rect.y}" width="${rect.w}" height="${rect.h}" rx="28" ry="28" fill="none" stroke="#000000" stroke-opacity="0.1" stroke-width="1"/>`);
    });

    return {
      count: frames.length,
      svg: `<svg xmlns="http://www.w3.org/2000/svg" width="${boardWidth}" height="${boardHeight}" viewBox="0 0 ${boardWidth} ${boardHeight}"><defs>${defs.join("")}</defs>${body.join("")}</svg>`,
    };
  }

  async function copyTextFallback(text) {
    const area = document.createElement("textarea");
    area.value = text;
    area.setAttribute("readonly", "");
    area.style.position = "fixed";
    area.style.left = "-9999px";
    document.body.appendChild(area);
    area.select();
    const ok = document.execCommand("copy");
    area.remove();
    if (!ok) throw new Error("copy command was blocked");
  }

  async function copyAssets() {
    const { count, svg } = buildSvgPayload();
    if (!count) {
      status.textContent = "No captured assets.";
      return;
    }

    const html = `<!doctype html><html><body>${svg}</body></html>`;
    try {
      if (navigator.clipboard && window.ClipboardItem) {
        await navigator.clipboard.write([
          new ClipboardItem({
            "text/html": new Blob([html], { type: "text/html" }),
            "text/plain": new Blob([svg], { type: "text/plain" }),
          }),
        ]);
      } else {
        await copyTextFallback(svg);
      }
      status.textContent = `Copied ${count} assets. Paste in Figma.`;
    } catch (error) {
      try {
        await copyTextFallback(svg);
        status.textContent = `Copied SVG markup for ${count} assets.`;
      } catch (fallbackError) {
        status.textContent = "Clipboard copy was blocked.";
        console.error(error, fallbackError);
      }
    }
  }

  button?.addEventListener("click", copyAssets);
})();
</script>
""".replace("__BOARD_WIDTH__", str(W)).replace("__BOARD_HEIGHT__", str(H)).replace("__APP_NAME__", json.dumps(m["app"]))

    html = f"""<!doctype html><html><head><meta charset="utf-8">
<title>{m['app']} — App Flow</title>
<style>
  body {{ margin:0; background:#f4f4f6; font-family:-apple-system,Inter,system-ui,sans-serif; }}
  .board {{ position:relative; width:{W}px; height:{H}px; }}
  h1 {{ position:absolute; left:{LEFT}px; top:60px; margin:0; font-size:40px; color:#1c1c28; }}
  .legend {{ position:absolute; left:{LEFT}px; top:115px; font-size:13px; color:#55576a; }}
  svg.edges {{ position:absolute; left:0; top:0; width:{W}px; height:{H}px; pointer-events:none; }}
  .ghdr {{ position:absolute; font-size:20px; font-weight:700; letter-spacing:.06em; color:#9a9caa; }}
  .lbl {{ position:absolute; font-size:15px; color:#9a9caa; }}
  .lbl.primary {{ color:#1c1c28; font-weight:700; }}
  .frame {{ position:absolute; border-radius:28px; overflow:hidden; background:#15151f;
            box-shadow:0 10px 28px rgba(20,20,40,.18); border:1px solid rgba(0,0,0,.06); }}
  .frame img {{ width:100%; height:100%; object-fit:cover; display:block; }}
  .ph {{ width:100%; height:100%; display:flex; align-items:center; justify-content:center;
         color:#5b5b73; border:1px dashed #c8c8d2; box-sizing:border-box; }}
  .noteWrap {{ position:absolute; }}
  .note {{ font-size:11px; color:#7a7c8c; line-height:1.35; }}
  .toolbar {{ position:fixed; top:18px; right:18px; z-index:20; display:flex; align-items:center; gap:8px;
              padding:8px; border:1px solid rgba(28,28,40,.12); border-radius:8px;
              background:rgba(255,255,255,.88); box-shadow:0 8px 24px rgba(20,20,40,.12);
              backdrop-filter:blur(12px); }}
  .btn {{ appearance:none; border:0; border-radius:8px; padding:9px 12px; background:#1c1c28;
          color:#fff; font:600 13px -apple-system,Inter,system-ui,sans-serif; text-decoration:none;
          cursor:pointer; white-space:nowrap; }}
  .btn.secondary {{ border:1px solid rgba(28,28,40,.18); background:#fff; color:#1c1c28; }}
  .btn:hover {{ filter:brightness(.96); }}
  .copyStatus {{ min-width:156px; color:#55576a; font-size:12px; white-space:nowrap; }}
</style></head>
<body>{toolbar}<div class="board">
  <h1>{m['app']} — App Flow</h1>
  <div class="legend">{legend}</div>
  <svg class="edges"><defs>{''.join(markers)}</defs>{''.join(lines)}{''.join(labels)}</svg>
  {''.join(frames_html)}
</div>{copy_script}</body></html>"""

    with open(out, "w") as f:
        f.write(html)
    mb = os.path.getsize(out) / 1e6
    print(f"wrote {out} ({mb:.1f} MB)")
    print(f"frames: {len(box)}  edges drawn: {len(lines)}  canvas: {W}x{H}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
