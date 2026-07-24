#!/usr/bin/env python3
"""Categorize Brilliant's iOS reference screens and build a Figma-ready flow.

The generated HTML follows the project-local ``figma-app-flow`` offline-board
pattern: screenshots are embedded in one file, grouped as horizontal flows,
connected with arrows, and exposed as a rich SVG/HTML clipboard payload that
can be pasted into Figma. An SVG download is provided when a browser blocks
clipboard access on a local ``file://`` page.
"""

from __future__ import annotations

import argparse
import base64
import json
from pathlib import Path

from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = Path("/Users/vascodegraaff/Downloads/Brilliant ios Oct 2025")
OUTPUT_DIR = ROOT / "design" / "app-flow" / "brilliant-2025-10"
SCREENS_DIR = OUTPUT_DIR / "screens"
OUTPUT_HTML = OUTPUT_DIR / "flow.html"
OUTPUT_MANIFEST = OUTPUT_DIR / "flow-manifest.json"

SOURCE_PREFIX = "Brilliant ios Oct 2025 "
IMAGE_WIDTH = 420
FRAME_WIDTH = 210
FRAME_HEIGHT = 476
FRAME_GAP = 72
GROUP_GAP = 108
LEFT = 96
TOP = 184
LABEL_HEIGHT = 44


TITLES = {
    0: "Splash",
    1: "Learn by Doing",
    2: "Personalization Intro",
    3: "Choose a Goal",
    4: "Goal Selected",
    5: "Social Proof",
    6: "Programming Comfort",
    7: "Comfort Level Selected",
    8: "Learning Effectiveness",
    9: "Choose Learning Time",
    10: "Learning Time Selected",
    11: "Notification Permission",
    12: "You're on Your Way",
    13: "Choose Sign-up Method",
    14: "Email Sign-up",
    15: "Sign-up Details Complete",
    16: "Premium Benefits",
    17: "Trial Timeline",
    18: "Premium Trial Offer",
    19: "Completing Purchase",
    20: "Purchase Successful",
    21: "Unlocking All Levels",
    22: "Premium Unlocked",
    23: "Building Recommendations",
    24: "Learning Path Recommendations",
    25: "Recommendation Selected",
    26: "Programming Path Overview",
    27: "Opening First Lesson",
    28: "Writing Programs Intro",
    29: "Mission Puzzle — Empty",
    30: "Mission Puzzle — Answered",
    31: "Incorrect Answer Coaching",
    32: "Reveal the Answer",
    33: "Correct Answer + XP",
    34: "Concept Summary",
    35: "Understanding Check",
    36: "Practice Challenge Intro",
    37: "Reorder Commands — Start",
    38: "Reorder Commands — Progress",
    39: "Reorder Commands — Ready",
    40: "Program Running",
    41: "Incorrect Program",
    42: "Lesson Complete — 110 XP",
    43: "Explanation — Overview",
    44: "Explanation — Turn",
    45: "Explanation — Drive",
    46: "First Streak Earned",
    47: "Choose a Streak Goal",
    48: "Streak Extended",
    49: "Next Lesson on Path",
    50: "Thinking in Code Overview",
    51: "Thinking in Code Path",
    52: "Probability Path",
    53: "Functions Path",
    54: "Variables Path",
    55: "Functions Course Overview",
    56: "Functions Course Map",
    57: "Practice from Course Map",
    58: "Data Visualization Map",
    59: "Seeing Solutions Intro",
    60: "Worked Example — First Solution",
    61: "Worked Example — Next Solution",
    62: "Table Question — Empty",
    63: "Table Answer Selected",
    64: "Table Answer Correct",
    65: "Find Another Solution",
    66: "Numeric Answer Entry",
    67: "Answer Ready",
    68: "Answer Correct + XP",
    69: "How Many Solutions?",
    70: "Infinite Solutions Explained",
    71: "Large Table Example",
    72: "Slider Question — Empty",
    73: "Slider Question — Adjusted",
    74: "Slider Answer Correct",
    75: "Lesson Complete — 175 XP",
    76: "Streak Charge Earned",
    77: "League Introduction",
    78: "Bug Report — Empty",
    79: "Improvement Ticket — Filled",
    80: "Add Attachment",
    81: "Capture Issue in Lesson",
    82: "Ticket with Attachment",
    83: "Ticket Sent",
    84: "Reading Bar Charts Intro",
    85: "State Chart Question",
    86: "State Selected",
    87: "State Answer Correct",
    88: "Drinks Chart Question",
    89: "Bars Selected",
    90: "Incorrect Chart Answer",
    91: "Lesson Complete — 165 XP",
    92: "Data Visualization Progress",
    93: "Streak Share Card",
    94: "System Share Sheet",
    95: "Streak Image Saved",
    96: "Foundational Math Catalog",
    97: "Programming Catalog",
    98: "Science Catalog",
    99: "Leagues Locked",
    100: "Hydrogen League Standings",
    101: "Settings",
    102: "Account",
    103: "Change Password — Empty",
    104: "Change Password — Ready",
    105: "Password Changed",
    106: "Deactivate Account — Reasons",
    107: "Deactivate Account — Selected",
    108: "Permanent Deletion Selected",
    109: "Confirm Account Deletion",
    110: "Premium & Help",
    111: "Notifications — Enabled",
    112: "Notifications — Disabled",
    113: "Notifications — Mixed",
    114: "Sign In — Empty",
    115: "Sign In — Ready",
}


GROUPS = [
    {
        "id": "onboarding",
        "title": "Onboarding & Personalization",
        "summary": "Promise, goal selection, skill baseline, learning time, permissions, and confidence-building proof.",
        "screens": list(range(0, 13)),
    },
    {
        "id": "registration-premium",
        "title": "Registration & Premium Trial",
        "summary": "Account creation flows directly into benefit framing, trial mechanics, purchase feedback, and the premium unlock.",
        "screens": list(range(13, 23)),
    },
    {
        "id": "path-recommendation",
        "title": "Personalized Learning Path",
        "summary": "A loading moment turns onboarding answers into recommendations, then hands the learner into a structured path.",
        "screens": list(range(23, 28)),
    },
    {
        "id": "lesson-writing-programs",
        "title": "Lesson Loop — Writing Programs",
        "summary": "Instruction, interactive attempt, error coaching, answer reveal, success XP, recap, practice, and completion.",
        "screens": list(range(28, 46)),
    },
    {
        "id": "progression-home",
        "title": "Streak Setup & Course Progression",
        "summary": "The first win becomes a streak commitment, then opens course maps with level gates and next-action sheets.",
        "screens": list(range(46, 59)),
    },
    {
        "id": "lesson-seeing-solutions",
        "title": "Lesson Loop — Seeing Solutions",
        "summary": "Worked examples progressively increase interaction complexity before a larger XP reward and streak charge.",
        "screens": list(range(59, 77)),
    },
    {
        "id": "leagues",
        "title": "Leagues & Competitive Progression",
        "summary": "A post-lesson invitation explains leagues; the home destination shows unlock requirements and weekly rankings.",
        "screens": [77, 99, 100],
    },
    {
        "id": "feedback",
        "title": "In-Lesson Feedback & Bug Reporting",
        "summary": "Learners can capture context, attach a screenshot, and submit a structured ticket without leaving the learning loop.",
        "screens": list(range(78, 84)),
    },
    {
        "id": "lesson-bar-charts",
        "title": "Lesson Loop — Reading Bar Charts",
        "summary": "A shorter visual lesson moves from explanation to selection, correction, completion XP, and path progress.",
        "screens": list(range(84, 93)),
    },
    {
        "id": "streak-sharing",
        "title": "Streak Sharing",
        "summary": "The streak becomes a shareable artifact with a branded card, native share sheet, and save confirmation.",
        "screens": list(range(93, 96)),
    },
    {
        "id": "course-catalog",
        "title": "Course Catalog",
        "summary": "Subject tabs expose multiple structured learning paths while preserving consistent progress cards and navigation.",
        "screens": list(range(96, 99)),
    },
    {
        "id": "settings-account",
        "title": "Settings, Account & Notifications",
        "summary": "Subscription, help, account security, deletion safeguards, and granular mobile/email notification controls.",
        "screens": list(range(101, 114)),
    },
    {
        "id": "sign-in",
        "title": "Returning User Sign In",
        "summary": "Social sign-in and email credentials with clear disabled and ready states.",
        "screens": list(range(114, 116)),
    },
]


def parse_number(path: Path) -> int:
    return int(path.stem.removeprefix(SOURCE_PREFIX))


def prepare_images(source: Path) -> dict[int, Path]:
    SCREENS_DIR.mkdir(parents=True, exist_ok=True)
    files = sorted(source.glob(f"{SOURCE_PREFIX}*.png"), key=parse_number)
    if len(files) != 116:
        raise RuntimeError(f"Expected 116 Brilliant screenshots, found {len(files)} in {source}")

    output: dict[int, Path] = {}
    for path in files:
        number = parse_number(path)
        target = SCREENS_DIR / f"brilliant_{number:03d}.jpg"
        output[number] = target
        if target.exists() and target.stat().st_mtime >= path.stat().st_mtime:
            continue
        with Image.open(path) as source_image:
            image = ImageOps.exif_transpose(source_image).convert("RGB")
            ratio = IMAGE_WIDTH / image.width
            image = image.resize((IMAGE_WIDTH, round(image.height * ratio)), Image.Resampling.LANCZOS)
            image.save(target, "JPEG", quality=86, optimize=True, progressive=True)
    return output


def to_data_url(path: Path) -> str:
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    return f"data:image/jpeg;base64,{encoded}"


def build_manifest(images: dict[int, Path]) -> dict:
    ordered = [number for group in GROUPS for number in group["screens"]]
    if len(ordered) != 116 or len(set(ordered)) != 116:
        raise RuntimeError("Flow categorization must contain every screen exactly once")
    if set(ordered) != set(images):
        missing = sorted(set(images) - set(ordered))
        extra = sorted(set(ordered) - set(images))
        raise RuntimeError(f"Categorization mismatch; missing={missing}, extra={extra}")

    return {
        "app": "Brilliant",
        "capture": "iOS — October 2025",
        "source": str(DEFAULT_SOURCE),
        "screenCount": len(images),
        "groups": [
            {
                **group,
                "screens": [
                    {
                        "number": number,
                        "key": f"screen/{number:03d}",
                        "title": TITLES[number],
                        "image": f"screens/brilliant_{number:03d}.jpg",
                    }
                    for number in group["screens"]
                ],
            }
            for group in GROUPS
        ],
    }


def render_html(manifest: dict, images: dict[int, Path]) -> str:
    assets = {number: to_data_url(path) for number, path in images.items()}
    assets_json = json.dumps(assets, separators=(",", ":"))
    groups_json = json.dumps(manifest["groups"], separators=(",", ":"))

    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Brilliant — App Flow & Figma Export</title>
  <style>
    :root {{
      --bg: #edf0f4;
      --panel: rgba(255,255,255,.94);
      --ink: #17191f;
      --muted: #656a78;
      --line: #d5d9e2;
      --green: #24d366;
      --purple: #8b55ed;
      --yellow: #dfff3f;
      --frame-w: {FRAME_WIDTH}px;
      --frame-h: {FRAME_HEIGHT}px;
      --zoom: .62;
    }}
    * {{ box-sizing: border-box; }}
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
      background: rgba(250,251,252,.95);
      border-bottom: 1px solid var(--line);
      box-shadow: 0 5px 24px rgba(20,23,31,.08);
      backdrop-filter: blur(18px);
    }}
    .toolbar strong {{ margin-right: 8px; font-size: 14px; }}
    .button {{
      min-height: 40px;
      padding: 0 15px;
      border: 1px solid transparent;
      border-radius: 10px;
      background: #17191f;
      color: white;
      font-weight: 750;
      cursor: pointer;
    }}
    .button:hover {{ background: #30333d; }}
    .button.secondary {{ border-color: var(--line); background: white; color: var(--ink); }}
    .button.secondary:hover {{ background: #f5f6f8; }}
    .status {{ min-width: 250px; color: var(--muted); font-size: 12px; }}
    .zoom {{
      display: inline-flex;
      align-items: center;
      gap: 8px;
      margin-left: auto;
      color: var(--muted);
      font-size: 12px;
    }}
    .zoom input {{ width: 108px; accent-color: var(--green); }}
    .intro {{
      display: grid;
      grid-template-columns: minmax(360px,1.1fr) minmax(560px,1.9fr);
      gap: 24px;
      margin: 24px;
      padding: 22px;
      border: 1px solid var(--line);
      border-radius: 20px;
      background: var(--panel);
    }}
    .intro h1 {{ margin: 0 0 8px; font-size: 32px; letter-spacing: -.04em; }}
    .intro p {{ margin: 0; color: var(--muted); font-size: 14px; line-height: 1.5; }}
    .steps {{ display: grid; grid-template-columns: repeat(3,1fr); gap: 10px; }}
    .step {{ display: flex; gap: 9px; padding: 12px; border-radius: 12px; background: #f3f5f7; }}
    .step b {{
      display: grid;
      flex: 0 0 24px;
      height: 24px;
      place-items: center;
      border-radius: 50%;
      background: var(--yellow);
      font-size: 12px;
    }}
    .step span {{ color: var(--muted); font-size: 12px; line-height: 1.4; }}
    .nav {{ display: flex; flex-wrap: wrap; gap: 8px; margin: 0 24px 22px; }}
    .nav button {{
      padding: 8px 11px;
      border: 1px solid var(--line);
      border-radius: 999px;
      background: white;
      color: var(--muted);
      cursor: pointer;
    }}
    .viewport {{ overflow: auto; padding: 0 24px 72px; }}
    .board {{ width: max-content; transform: scale(var(--zoom)); transform-origin: top left; }}
    .group {{
      margin-bottom: 44px;
      padding: 27px 31px 34px;
      border: 1px solid var(--line);
      border-radius: 24px;
      background: rgba(255,255,255,.72);
    }}
    .groupHead {{ display: grid; grid-template-columns: 42px 420px minmax(420px,1fr); gap: 12px; align-items: baseline; margin-bottom: 20px; }}
    .groupHead .order {{ color: #16a54e; font-size: 12px; font-weight: 850; letter-spacing: .13em; }}
    .groupHead h2 {{ margin: 0; font-size: 23px; letter-spacing: -.02em; }}
    .groupHead p {{ margin: 0; color: var(--muted); font-size: 12px; line-height: 1.45; }}
    .flow {{ display: flex; align-items: flex-start; gap: 0; }}
    .card {{ flex: 0 0 var(--frame-w); width: var(--frame-w); }}
    .label {{ height: {LABEL_HEIGHT}px; margin-bottom: 8px; overflow: hidden; }}
    .label strong {{ display: block; font-size: 12px; line-height: 16px; }}
    .label span {{ display: block; overflow: hidden; color: var(--muted); font-size: 11px; line-height: 16px; text-overflow: ellipsis; white-space: nowrap; }}
    .screen {{
      display: block;
      width: var(--frame-w);
      height: var(--frame-h);
      border: 1px solid rgba(15,17,23,.09);
      border-radius: 22px;
      background: #e1e4e9;
      box-shadow: 0 14px 28px rgba(22,25,34,.14);
      object-fit: cover;
    }}
    .arrow {{
      position: relative;
      flex: 0 0 {FRAME_GAP}px;
      width: {FRAME_GAP}px;
      height: {FRAME_HEIGHT + LABEL_HEIGHT}px;
    }}
    .arrow::before {{ content: ""; position: absolute; left: 10px; right: 12px; top: {LABEL_HEIGHT + FRAME_HEIGHT // 2}px; height: 2px; background: #a8adb9; }}
    .arrow::after {{ content: ""; position: absolute; right: 8px; top: {LABEL_HEIGHT + FRAME_HEIGHT // 2 - 4}px; border-top: 5px solid transparent; border-bottom: 5px solid transparent; border-left: 8px solid #a8adb9; }}
  </style>
</head>
<body>
  <div class="toolbar">
    <strong>Brilliant app-flow · 116 screens · 13 flows</strong>
    <button class="button" id="copyBoard" type="button">Copy complete board to Figma</button>
    <button class="button secondary" id="downloadSvg" type="button">Download SVG fallback</button>
    <span class="status" id="status" aria-live="polite">Ready — files stay local until you paste.</span>
    <label class="zoom">Preview zoom <input id="zoom" type="range" min="35" max="100" value="62"><span id="zoomValue">62%</span></label>
  </div>

  <section class="intro">
    <div>
      <h1>Brilliant — iOS app flow</h1>
      <p>October 2025 capture, categorized from first-run onboarding through interactive lessons, XP rewards, streaks, leagues, catalog browsing, and account settings.</p>
    </div>
    <div class="steps">
      <div class="step"><b>1</b><span>Click <strong>Copy complete board</strong>.</span></div>
      <div class="step"><b>2</b><span>Open a blank Figma Design page.</span></div>
      <div class="step"><b>3</b><span>Paste with <strong>⌘V</strong>, or drag in the SVG fallback.</span></div>
    </div>
  </section>
  <nav class="nav" id="nav"></nav>
  <main class="viewport"><div class="board" id="board"></div></main>

  <script>
    const ASSETS = {assets_json};
    const GROUPS = {groups_json};
    const CONFIG = {{ frameWidth:{FRAME_WIDTH}, frameHeight:{FRAME_HEIGHT}, frameGap:{FRAME_GAP}, groupGap:{GROUP_GAP}, left:{LEFT}, top:{TOP}, labelHeight:{LABEL_HEIGHT} }};
    const board = document.getElementById("board");
    const nav = document.getElementById("nav");
    const status = document.getElementById("status");
    const copyButton = document.getElementById("copyBoard");
    const downloadButton = document.getElementById("downloadSvg");
    const zoom = document.getElementById("zoom");
    const zoomValue = document.getElementById("zoomValue");

    function esc(value) {{
      return String(value).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/\"/g,"&quot;");
    }}
    function short(value, length=34) {{ return value.length > length ? value.slice(0,length-1) + "…" : value; }}

    function renderBoard() {{
      nav.innerHTML = GROUPS.map((group,index) => `<button type="button" data-target="flow-${{group.id}}">${{String(index+1).padStart(2,"0")}} ${{esc(group.title)}}</button>`).join("");
      board.innerHTML = GROUPS.map((group,index) => `
        <section class="group" id="flow-${{group.id}}">
          <div class="groupHead"><span class="order">${{String(index+1).padStart(2,"0")}}</span><h2>${{esc(group.title)}}</h2><p>${{esc(group.summary)}}</p></div>
          <div class="flow">
            ${{group.screens.map((screen,screenIndex) => `
              <article class="card"><div class="label"><strong>${{String(screen.number).padStart(3,"0")}}</strong><span>${{esc(screen.title)}}</span></div><img class="screen" src="${{ASSETS[screen.number]}}" alt="Brilliant ${{screen.number}}"></article>
              ${{screenIndex < group.screens.length - 1 ? '<div class="arrow" aria-hidden="true"></div>' : ''}}`).join("")}}
          </div>
        </section>`).join("");
      nav.querySelectorAll("button").forEach(button => button.addEventListener("click", () => document.getElementById(button.dataset.target).scrollIntoView({{behavior:"smooth",block:"start"}})));
    }}

    function buildSvg() {{
      const widest = Math.max(...GROUPS.map(group => group.screens.length));
      const width = CONFIG.left * 2 + widest * CONFIG.frameWidth + Math.max(0,widest-1) * CONFIG.frameGap;
      const rowHeight = CONFIG.labelHeight + CONFIG.frameHeight + CONFIG.groupGap;
      const height = CONFIG.top + GROUPS.length * rowHeight + CONFIG.left;
      const defs = [`<marker id="arrow" markerWidth="9" markerHeight="9" refX="7" refY="3" orient="auto"><path d="M0,0 L7,3 L0,6 Z" fill="#a8adb9"/></marker>`];
      const body = [
        `<rect width="${{width}}" height="${{height}}" fill="#edf0f4"/>`,
        `<text x="${{CONFIG.left}}" y="88" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="42" font-weight="700" fill="#17191f">Brilliant — Complete iOS App Flow</text>`,
        `<text x="${{CONFIG.left}}" y="122" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="15" fill="#656a78">116 screens · 13 categorized flows · October 2025</text>`,
      ];
      let y = CONFIG.top;
      GROUPS.forEach((group,groupIndex) => {{
        const groupWidth = group.screens.length * CONFIG.frameWidth + Math.max(0,group.screens.length-1) * CONFIG.frameGap;
        body.push(`<rect x="${{CONFIG.left-28}}" y="${{y-44}}" width="${{groupWidth+56}}" height="${{CONFIG.labelHeight+CONFIG.frameHeight+76}}" rx="24" fill="#ffffff" fill-opacity=".78" stroke="#d5d9e2"/>`);
        body.push(`<text x="${{CONFIG.left}}" y="${{y-14}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="12" font-weight="700" letter-spacing="2" fill="#16a54e">${{String(groupIndex+1).padStart(2,"0")}}</text>`);
        body.push(`<text x="${{CONFIG.left+42}}" y="${{y-14}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="24" font-weight="700" fill="#17191f">${{esc(group.title)}}</text>`);
        group.screens.forEach((screen,index) => {{
          const x = CONFIG.left + index * (CONFIG.frameWidth + CONFIG.frameGap);
          const imageY = y + CONFIG.labelHeight;
          const clip = `clip-${{groupIndex}}-${{screen.number}}`;
          defs.push(`<clipPath id="${{clip}}"><rect x="${{x}}" y="${{imageY}}" width="${{CONFIG.frameWidth}}" height="${{CONFIG.frameHeight}}" rx="22"/></clipPath>`);
          body.push(`<text x="${{x}}" y="${{y+14}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="13" font-weight="700" fill="#17191f">${{String(screen.number).padStart(3,"0")}}</text>`);
          body.push(`<text x="${{x}}" y="${{y+32}}" font-family="Inter, -apple-system, BlinkMacSystemFont, sans-serif" font-size="11" fill="#656a78">${{esc(short(screen.title))}}</text>`);
          body.push(`<image href="${{ASSETS[screen.number]}}" x="${{x}}" y="${{imageY}}" width="${{CONFIG.frameWidth}}" height="${{CONFIG.frameHeight}}" preserveAspectRatio="xMidYMid slice" clip-path="url(#${{clip}})"/>`);
          body.push(`<rect x="${{x}}" y="${{imageY}}" width="${{CONFIG.frameWidth}}" height="${{CONFIG.frameHeight}}" rx="22" fill="none" stroke="#11131a" stroke-opacity=".1"/>`);
          if (index < group.screens.length-1) {{
            const lineY = imageY + CONFIG.frameHeight/2;
            body.push(`<line x1="${{x+CONFIG.frameWidth+10}}" y1="${{lineY}}" x2="${{x+CONFIG.frameWidth+CONFIG.frameGap-12}}" y2="${{lineY}}" stroke="#a8adb9" stroke-width="2" marker-end="url(#arrow)"/>`);
          }}
        }});
        y += rowHeight;
      }});
      return `<svg xmlns="http://www.w3.org/2000/svg" width="${{width}}" height="${{height}}" viewBox="0 0 ${{width}} ${{height}}"><defs>${{defs.join("")}}</defs>${{body.join("")}}</svg>`;
    }}

    async function richCopyFallback(svg) {{
      const host = document.createElement("div");
      host.contentEditable = "true";
      host.style.cssText = "position:fixed;left:-100000px;top:0";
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
      if (!copied) throw new Error("Rich clipboard copy blocked");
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
            "text/html": new Blob([richHtml],{{type:"text/html"}}),
            "text/plain": new Blob([svg],{{type:"text/plain"}}),
          }})]);
        }} else {{ await richCopyFallback(svg); }}
        status.textContent = "Copied 116 screens — switch to Figma and press ⌘V.";
      }} catch (error) {{
        try {{
          await richCopyFallback(svg);
          status.textContent = "Copied 116 screens — switch to Figma and press ⌘V.";
        }} catch (fallbackError) {{
          status.textContent = "Clipboard blocked. Download the SVG and drag it into Figma.";
        }}
      }} finally {{ copyButton.disabled = false; }}
    }}

    function downloadSvg() {{
      status.textContent = "Preparing SVG…";
      const blob = new Blob([buildSvg()],{{type:"image/svg+xml;charset=utf-8"}});
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = "brilliant-ios-complete-app-flow.svg";
      document.body.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => URL.revokeObjectURL(url),1000);
      status.textContent = "Downloaded brilliant-ios-complete-app-flow.svg.";
    }}

    zoom.addEventListener("input",() => {{
      const value = Number(zoom.value);
      document.documentElement.style.setProperty("--zoom",String(value/100));
      zoomValue.textContent = `${{value}}%`;
    }});
    copyButton.addEventListener("click",copyBoard);
    downloadButton.addEventListener("click",downloadSvg);
    renderBoard();
  </script>
</body>
</html>
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args = parser.parse_args()

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    images = prepare_images(args.source)
    manifest = build_manifest(images)
    OUTPUT_MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    OUTPUT_HTML.write_text(render_html(manifest, images), encoding="utf-8")
    print(f"Wrote {OUTPUT_HTML} ({OUTPUT_HTML.stat().st_size / 1024 / 1024:.1f} MB)")
    print(f"Wrote {OUTPUT_MANIFEST} ({manifest['screenCount']} screens, {len(manifest['groups'])} flows)")


if __name__ == "__main__":
    main()
