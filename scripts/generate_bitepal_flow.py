#!/usr/bin/env python3
from __future__ import annotations

import argparse
import html
import re
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageOps


DEFAULT_SOURCE = Path("/Users/vascodegraaff/Downloads/BitePal ios Dec 2025")
DEFAULT_OUTPUT = Path("/Users/vascodegraaff/Projects/KoalaSleep/design/bitepal-flow")
IMAGE_WIDTH = 420


def screen_num(path: Path) -> int:
    match = re.search(r"(\d+)\.png$", path.name)
    if not match:
        raise ValueError(f"Could not parse screenshot number from {path}")
    return int(match.group(1))


def prepare_images(source: Path, output: Path) -> dict[int, str]:
    screens_dir = output / "screens"
    screens_dir.mkdir(parents=True, exist_ok=True)
    files = sorted(source.glob("BitePal ios Dec 2025 *.png"), key=screen_num)
    if not files:
        raise FileNotFoundError(f"No BitePal screenshots found in {source}")

    image_paths: dict[int, str] = {}
    for path in files:
        number = screen_num(path)
        target = screens_dir / f"bitepal_{number:03d}.jpg"
        image_paths[number] = target.relative_to(output).as_posix()
        if target.exists() and target.stat().st_mtime >= path.stat().st_mtime:
            continue
        with Image.open(path) as image:
            image = ImageOps.exif_transpose(image).convert("RGB")
            ratio = IMAGE_WIDTH / image.width
            size = (IMAGE_WIDTH, round(image.height * ratio))
            image = image.resize(size, Image.LANCZOS)
            image.save(target, "JPEG", quality=84, optimize=True, progressive=True)
    return image_paths


def esc(value: object) -> str:
    return html.escape(str(value), quote=True)


FLOWS = [
    {
        "id": "onboarding",
        "title": "Onboarding and Personalization",
        "summary": "BitePal asks for attribution, introduces the pet, captures diet preferences, and frames the plan before any daily tracking.",
        "nodes": [
            (0, "Splash", "Brand mark only. Very low friction first frame.", "start"),
            (1, "Landing", "Get started plus existing account path.", "entry"),
            (3, "Source", "How did you hear about us?", "question"),
            (6, "Proof", "Long-term results promise.", "education"),
            (7, "Approach", "Explains why calorie tracking plus pet works.", "education"),
            (8, "Fasting Claim", "Research-backed weight loss message.", "education"),
            (10, "Meet Pet", "Virtual pet introduced as the accountability object.", "pet"),
            (12, "Name Pet", "User names the pet before setup is complete.", "input"),
            (13, "Rating Proof", "4.8 rating and testimonial cards.", "trust"),
            (15, "Reminders", "Chooses reminder moments.", "habit"),
            (17, "Eating Habits", "Starts habit survey.", "survey"),
            (18, "Meals Per Day", "Picker based input.", "survey"),
            (19, "Eating Window", "Time range picker with immediate fasting window.", "survey"),
            (22, "Eating Location", "Cook at home, delivery, eat out.", "survey"),
            (24, "Food Limits", "Restrictions and allergies chips.", "survey"),
            (26, "Hydration Education", "Water positioned as part of fat burn and energy.", "education"),
            (27, "Safety Note", "Medical disclaimer before personalization.", "trust"),
            (28, "Goal Selection", "Multiple behavioral goals, not just weight.", "goal"),
            (35, "Gender", "Basic profile capture.", "profile"),
            (36, "Weight", "Current weight wheel picker.", "profile"),
            (37, "Summary", "Personal summary with BMI/activity context.", "profile"),
            (38, "Goal Pace", "Weight-loss pace slider with goal date.", "goal"),
        ],
    },
    {
        "id": "plan-paywall",
        "title": "Plan, Paywall, and Account",
        "summary": "The app turns setup answers into a personalized plan, then asks for subscription and account creation.",
        "nodes": [
            (40, "Realistic Target", "Sets expectations around losing 3 kg.", "plan"),
            (41, "Plan Generation", "Progress loader lists plan calculation steps.", "plan"),
            (42, "Goal Plan", "Projected progress and milestone bullets.", "plan"),
            (43, "Nutrition Targets", "Calories, macros, and fasting schedule.", "plan"),
            (44, "Hydration Targets", "Daily hydration and plan fit.", "plan"),
            (45, "Social Proof", "Large user count and star rating.", "trust"),
            (46, "Trial Paywall", "3-day trial with what-you-get comparison.", "monetize"),
            (47, "Offer", "One-time discount card.", "monetize"),
            (48, "Exit Offer", "Back to offer or skip forever.", "monetize"),
            (49, "Create Account", "Apple and Google account creation.", "account"),
            (50, "Trial Proof", "Benefit comparison plus stories.", "monetize"),
            (52, "Dashboard Load", "Skeleton state after conversion path.", "home"),
        ],
    },
    {
        "id": "home",
        "title": "Today Dashboard and Pet Loop",
        "summary": "The main screen is a pet-centered routine dashboard with calories, water, fasting, nutrition, and weight cards.",
        "nodes": [
            (53, "First Meal Coach", "Overlay asks for first meal with a plus target.", "coach"),
            (54, "Empty Today", "Pet, hearts, streak icons, start fasting, add meal.", "home"),
            (55, "Logged Day", "Calories card filled after food logging.", "home"),
            (58, "Water Empty", "Water card below calories.", "habit"),
            (59, "Routine Stack", "Water, fasting, nutrition score, weight visible.", "home"),
            (61, "Nutrition Score", "Average/low score cards with educational tone.", "insight"),
            (64, "Care Prompt", "Pet care prompt after routine actions.", "pet"),
            (65, "Pet Care", "Encourages feeding and care of Caramel.", "pet"),
            (66, "Streak", "Day streak celebration with share action.", "reward"),
            (68, "Background Picker", "Cosmetic customization for pet habitat.", "customize"),
            (71, "Icon Picker", "Cosmetic pet face variants.", "customize"),
            (164, "Date Picker", "Calendar overlay for reviewing prior days.", "navigation"),
            (165, "Prior Day", "Previous day dashboard state.", "state"),
        ],
    },
    {
        "id": "food-logging",
        "title": "Food Logging and Review",
        "summary": "Food entry supports camera, recent meals, describe-by-text, manual nutrition edits, review, feedback, and education.",
        "nodes": [
            (54, "Add Meal", "Primary plus action on calories card.", "start"),
            (79, "Camera", "Meal scan camera with gallery and type controls.", "input"),
            (81, "Scanning", "Plate scan state with pet peeking.", "input"),
            (82, "Confirm Ingredients", "AI recognized meal with editable ingredients.", "review"),
            (83, "Pet Reaction", "Positive reinforcement while logging.", "pet"),
            (84, "Meal Detail", "Calories, macros, serving, ingredients.", "detail"),
            (87, "Home Updated", "Daily calories updated with success toast.", "home"),
            (85, "Recent Meals", "Camera entry point also offers recent meals.", "shortcut"),
            (96, "Describe Mode", "Text prompt for foods eaten.", "input"),
            (98, "Analyzing", "AI analysis loading state.", "input"),
            (100, "Meal Reaction", "Another pet reaction for text entry.", "pet"),
            (101, "Logged Custom Meal", "Editable meal result.", "detail"),
            (106, "Meal History", "Today sheet with logged meals.", "history"),
            (107, "Meal Detail", "Food photo and macros detail page.", "detail"),
            (108, "Nutrition Detail", "Ingredient and nutrition breakdown.", "insight"),
            (112, "Meal Menu", "Edit, copy, report, delete actions.", "actions"),
            (117, "Report Issue", "Inaccuracy category selection.", "feedback"),
            (122, "Delete Confirm", "Destructive action confirmation.", "actions"),
            (124, "Edit Calories", "Manual correction with optional sync.", "edit"),
            (130, "Ingredient Education", "Ingredient cards become nutrition lessons.", "education"),
        ],
    },
    {
        "id": "fasting",
        "title": "Fasting Setup and Runtime",
        "summary": "Fasting has its own onboarding, duration selection, reminders, runtime timer, completion, cancellation, and settings.",
        "nodes": [
            (144, "Fasting Intro", "Pet framed as making fasting easy and fun.", "intro"),
            (145, "Focus Frame", "Eat window vs fasting window explanation.", "education"),
            (146, "Duration", "12h, 14h, 16h choices.", "setup"),
            (147, "Start Time", "Time picker for 12h fasting.", "setup"),
            (148, "Reminders", "Start support and notification reminder.", "setup"),
            (149, "Ready", "Confirmation with start/end dates.", "setup"),
            (150, "Fasting Card", "Home shows no fasting yet after setup.", "home"),
            (73, "Active Fast", "Timer state on Today dashboard.", "runtime"),
            (74, "Overrun Check", "Confirms fast lasting past 35 hours.", "runtime"),
            (75, "Completed Fast", "Celebration with share actions.", "reward"),
            (76, "Fasting Screen", "Standalone fasting page.", "runtime"),
            (77, "Cancel Modal", "Cancel current fast confirmation.", "actions"),
            (151, "Fasting Settings", "Enable toggle, duration, start time.", "settings"),
            (154, "Start Time Edit", "Bottom sheet time update.", "settings"),
            (157, "Disabled", "Settings state after cancelling fasting matching.", "settings"),
        ],
    },
    {
        "id": "water-weight",
        "title": "Water and Weight Logging",
        "summary": "Secondary routines use bottom sheets, numeric pickers, goals, and immediate success toasts.",
        "nodes": [
            (136, "Water Card", "Empty water state in Today.", "habit"),
            (137, "Log Water", "Numeric bottom sheet.", "input"),
            (139, "Water Updated", "Success toast and filled cups.", "habit"),
            (141, "Daily Goal", "Slider for daily water target.", "goal"),
            (143, "Goal Saved", "Updated target reflected in card.", "state"),
            (158, "Weight Card", "No score/fiber with weight card visible.", "habit"),
            (159, "Log Weight", "Wheel picker bottom sheet.", "input"),
            (161, "Weight Updated", "Toast and updated card.", "state"),
            (162, "Weight Card", "67 kg value persisted.", "state"),
        ],
    },
    {
        "id": "stats-settings",
        "title": "Statistics and Settings",
        "summary": "Reporting focuses on weekly nutrition, calories, macros, ingredient ranking, weight, and preference editing.",
        "nodes": [
            (166, "Stats Overview", "Weekly donut and macro/card summary.", "stats"),
            (167, "Macros", "Macro distribution chart and recommendation.", "stats"),
            (169, "Calories Trend", "Daily calorie bars and fasting average.", "stats"),
            (170, "Protein Trend", "Protein target against daily bars.", "stats"),
            (171, "Foods Ranking", "Ingredient frequency list.", "stats"),
            (172, "Weight Trend", "Current weight and weekly trend.", "stats"),
            (173, "Settings", "Goals, preferences, reminders, support.", "settings"),
            (177, "Calories", "Daily calorie target editor.", "settings"),
            (181, "Macro Balance", "Macro sliders with 100 percent ring.", "settings"),
            (183, "Measurements", "Metric/imperial and unit toggles.", "settings"),
            (185, "Eating Preferences", "Meal timing and restricted products.", "settings"),
            (186, "Language", "Language selector.", "settings"),
            (189, "Terminate", "Delete account confirmation.", "account"),
            (190, "Log Out", "Log out confirmation.", "account"),
        ],
    },
]


OPPORTUNITIES = [
    ("Pet as care loop", "BitePal makes the pet a beneficiary of logging. Koala could make the character react to sleep preparation, streaks, missed routines, and morning outcomes."),
    ("Progressive setup", "The onboarding asks many questions, but each screen has one job. Koala can use short sleep-profile steps to personalize bedtime, sound, wake target, and reminders."),
    ("Every input gets feedback", "Food, water, weight, and fasting all produce a toast, pet line, score, or chart. Koala should give immediate feedback after setting an alarm, starting sleep mode, or reviewing a night."),
    ("Routine cards on one surface", "BitePal stacks daily actions on Today. Koala can use a dense but calm dashboard for sleep goal, wind-down, sound, alarm, and last-night result."),
    ("Education in context", "Nutrition tips appear inside ingredient/report flows. Koala can attach micro-education to sleep consistency, sound choice, caffeine timing, and wake-window decisions."),
]


INDEX_GROUPS = [
    ("000-051", "Onboarding, personalization, plan, paywall, account"),
    ("052-078", "Today dashboard, pet care, fasting runtime, customization"),
    ("079-135", "Food logging, meal review, correction, nutrition education"),
    ("136-165", "Water, fasting setup/settings, weight, day navigation"),
    ("166-191", "Statistics, settings, preferences, account exits"),
]


def node_card(number: int, title: str, note: str, kind: str, images: dict[int, str]) -> str:
    src = images.get(number)
    if src is None:
        raise KeyError(f"Missing prepared image for screenshot {number}")
    return f"""
      <article class="node" id="s{number:03d}" data-kind="{esc(kind)}">
        <button class="shotButton" type="button" data-src="{esc(src)}" data-title="{esc(number):0>3} - {esc(title)}">
          <img src="{esc(src)}" alt="BitePal screenshot {number:03d}: {esc(title)}" loading="lazy">
        </button>
        <div class="nodeMeta">
          <div class="nodeTop">
            <span class="id">{number:03d}</span>
            <span class="kind">{esc(kind)}</span>
          </div>
          <h3>{esc(title)}</h3>
          <p>{esc(note)}</p>
        </div>
      </article>"""


def flow_section(flow: dict, images: dict[int, str]) -> str:
    cards = []
    nodes = flow["nodes"]
    for index, node in enumerate(nodes):
        cards.append(node_card(*node, images=images))
        if index < len(nodes) - 1:
            cards.append('<div class="arrow" aria-hidden="true"><span>next</span></div>')
    return f"""
    <section class="flowSection" id="{esc(flow['id'])}">
      <div class="sectionHead">
        <div>
          <p class="eyebrow">Flow</p>
          <h2>{esc(flow['title'])}</h2>
        </div>
        <p>{esc(flow['summary'])}</p>
      </div>
      <div class="flowStrip">
        {''.join(cards)}
      </div>
    </section>"""


def opportunity_cards() -> str:
    return "".join(
        f"""
        <article class="opportunity">
          <h3>{esc(title)}</h3>
          <p>{esc(copy)}</p>
        </article>"""
        for title, copy in OPPORTUNITIES
    )


def all_screenshot_index(images: dict[int, str]) -> str:
    parts = []
    numbers = sorted(images)
    for label, description in INDEX_GROUPS:
        start, end = [int(part) for part in label.split("-")]
        group_numbers = [number for number in numbers if start <= number <= end]
        items = "".join(
            f"""
            <button class="indexShot" type="button" data-src="{esc(images[number])}" data-title="{number:03d} - BitePal screenshot">
              <img src="{esc(images[number])}" alt="BitePal screenshot {number:03d}" loading="lazy">
              <span>{number:03d}</span>
            </button>"""
            for number in group_numbers
        )
        parts.append(
            f"""
            <section class="indexGroup">
              <h3>{esc(label)}</h3>
              <p>{esc(description)}</p>
              <div class="indexGrid">{items}</div>
            </section>"""
        )
    return "".join(parts)


def nav_links(flows: Iterable[dict]) -> str:
    return "".join(f'<a href="#{esc(flow["id"])}">{esc(flow["title"].split(" and ")[0])}</a>' for flow in flows)


def render_html(images: dict[int, str]) -> str:
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>BitePal - App Flow Map</title>
  <style>
    :root {{
      --bg: #f4f4f6;
      --panel: #ffffff;
      --ink: #1c1d24;
      --muted: #626575;
      --line: #d9dbe4;
      --green: #36a66b;
      --blue: #4f7dde;
      --yellow: #d59b24;
      --red: #d95d58;
      --purple: #8065d8;
      --radius: 8px;
    }}
    * {{ box-sizing: border-box; }}
    html {{ scroll-behavior: smooth; }}
    body {{
      margin: 0;
      background: var(--bg);
      color: var(--ink);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Inter, system-ui, sans-serif;
    }}
    a {{ color: inherit; }}
    .page {{
      width: min(100%, 1920px);
      margin: 0 auto;
      padding: 32px 28px 56px;
    }}
    .hero {{
      display: grid;
      grid-template-columns: minmax(280px, 1fr) minmax(360px, 0.9fr);
      gap: 24px;
      align-items: start;
      margin-bottom: 24px;
    }}
    h1, h2, h3, p {{ margin: 0; }}
    h1 {{ font-size: 38px; line-height: 1.05; }}
    h2 {{ font-size: 24px; line-height: 1.15; }}
    h3 {{ font-size: 15px; line-height: 1.2; }}
    p {{ color: var(--muted); font-size: 14px; line-height: 1.45; }}
    .lede {{ max-width: 760px; margin-top: 12px; font-size: 16px; }}
    .stats {{
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 10px;
    }}
    .stat {{
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: var(--radius);
      padding: 14px;
      min-height: 84px;
    }}
    .stat strong {{ display: block; font-size: 24px; line-height: 1; margin-bottom: 8px; }}
    .stat span {{ color: var(--muted); font-size: 13px; }}
    .nav {{
      position: sticky;
      top: 0;
      z-index: 10;
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      background: rgba(244, 244, 246, 0.94);
      border-bottom: 1px solid var(--line);
      padding: 12px 0;
      backdrop-filter: blur(12px);
    }}
    .nav a {{
      display: inline-flex;
      align-items: center;
      min-height: 34px;
      padding: 0 12px;
      border: 1px solid var(--line);
      border-radius: 999px;
      background: var(--panel);
      color: var(--muted);
      font-size: 13px;
      text-decoration: none;
    }}
    .opportunities {{
      display: grid;
      grid-template-columns: repeat(5, minmax(180px, 1fr));
      gap: 12px;
      margin: 18px 0 32px;
    }}
    .opportunity {{
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: var(--radius);
      padding: 14px;
      min-height: 148px;
    }}
    .opportunity h3 {{ margin-bottom: 8px; }}
    .flowSection {{
      margin: 32px 0;
      border-top: 1px solid var(--line);
      padding-top: 24px;
    }}
    .sectionHead {{
      display: grid;
      grid-template-columns: 360px minmax(280px, 680px);
      gap: 28px;
      align-items: start;
      margin-bottom: 18px;
    }}
    .eyebrow {{
      color: var(--green);
      font-size: 12px;
      font-weight: 700;
      margin-bottom: 6px;
      text-transform: uppercase;
    }}
    .flowStrip {{
      display: flex;
      gap: 14px;
      align-items: stretch;
      overflow-x: auto;
      padding: 4px 2px 18px;
      scroll-snap-type: x proximity;
    }}
    .node {{
      flex: 0 0 230px;
      scroll-snap-align: start;
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: var(--radius);
      overflow: hidden;
      box-shadow: 0 10px 24px rgba(19, 20, 28, 0.08);
    }}
    .shotButton {{
      appearance: none;
      border: 0;
      padding: 0;
      display: block;
      width: 100%;
      background: #ebedf1;
      cursor: zoom-in;
    }}
    .node img {{
      display: block;
      width: 100%;
      aspect-ratio: 1180 / 2676;
      object-fit: cover;
    }}
    .nodeMeta {{ padding: 12px; }}
    .nodeTop {{
      display: flex;
      justify-content: space-between;
      gap: 8px;
      align-items: center;
      margin-bottom: 8px;
    }}
    .id {{
      font-variant-numeric: tabular-nums;
      font-size: 12px;
      color: var(--ink);
      font-weight: 700;
    }}
    .kind {{
      border: 1px solid var(--line);
      border-radius: 999px;
      color: var(--muted);
      font-size: 11px;
      padding: 3px 7px;
      max-width: 104px;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }}
    .node p {{ margin-top: 7px; font-size: 12px; }}
    .arrow {{
      flex: 0 0 54px;
      display: flex;
      align-items: center;
      justify-content: center;
      color: var(--muted);
      position: relative;
    }}
    .arrow::before {{
      content: "";
      width: 100%;
      height: 2px;
      background: var(--line);
      position: absolute;
      left: 0;
      top: 46%;
    }}
    .arrow::after {{
      content: "";
      border-top: 6px solid transparent;
      border-bottom: 6px solid transparent;
      border-left: 9px solid var(--line);
      position: absolute;
      right: 0;
      top: calc(46% - 5px);
    }}
    .arrow span {{
      position: relative;
      z-index: 1;
      background: var(--bg);
      padding: 2px 4px;
      font-size: 10px;
      text-transform: uppercase;
    }}
    .legend {{
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin-top: 14px;
    }}
    .legend span {{
      display: inline-flex;
      align-items: center;
      gap: 7px;
      color: var(--muted);
      font-size: 13px;
    }}
    .dot {{
      width: 10px;
      height: 10px;
      border-radius: 999px;
      background: var(--green);
      display: inline-block;
    }}
    .dot.blue {{ background: var(--blue); }}
    .dot.yellow {{ background: var(--yellow); }}
    .dot.red {{ background: var(--red); }}
    .dot.purple {{ background: var(--purple); }}
    .indexArea {{
      margin-top: 40px;
      border-top: 1px solid var(--line);
      padding-top: 24px;
    }}
    .indexArea > p {{ max-width: 820px; margin-top: 8px; }}
    .indexGroup {{
      margin-top: 22px;
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: var(--radius);
      padding: 16px;
    }}
    .indexGroup h3 {{ font-size: 18px; margin-bottom: 4px; }}
    .indexGrid {{
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(74px, 1fr));
      gap: 10px;
      margin-top: 14px;
    }}
    .indexShot {{
      appearance: none;
      display: block;
      position: relative;
      border-radius: 6px;
      overflow: hidden;
      border: 1px solid var(--line);
      background: #eef0f3;
      cursor: zoom-in;
      padding: 0;
      text-decoration: none;
    }}
    .indexShot img {{
      display: block;
      width: 100%;
      aspect-ratio: 1180 / 2676;
      object-fit: cover;
    }}
    .indexShot span {{
      position: absolute;
      left: 4px;
      top: 4px;
      background: rgba(255,255,255,.9);
      color: var(--ink);
      font-size: 10px;
      font-weight: 700;
      padding: 2px 4px;
      border-radius: 4px;
      font-variant-numeric: tabular-nums;
    }}
    .modal {{
      position: fixed;
      inset: 0;
      display: none;
      place-items: center;
      background: rgba(20, 21, 28, 0.72);
      z-index: 30;
      padding: 28px;
    }}
    .modal.open {{ display: grid; }}
    .modalPanel {{
      display: grid;
      grid-template-rows: auto minmax(0, 1fr);
      gap: 12px;
      max-height: 94vh;
      max-width: min(92vw, 620px);
    }}
    .modalTop {{
      display: flex;
      justify-content: space-between;
      gap: 12px;
      align-items: center;
      color: white;
    }}
    .modalTop button {{
      border: 1px solid rgba(255,255,255,.35);
      border-radius: 999px;
      background: rgba(255,255,255,.1);
      color: white;
      min-height: 34px;
      padding: 0 12px;
      cursor: pointer;
    }}
    .modal img {{
      max-width: 100%;
      max-height: calc(94vh - 54px);
      border-radius: 12px;
      box-shadow: 0 16px 40px rgba(0,0,0,.3);
    }}
    @media (max-width: 920px) {{
      .page {{ padding: 22px 14px 44px; }}
      .hero, .sectionHead {{ grid-template-columns: 1fr; }}
      .opportunities {{ grid-template-columns: 1fr; }}
      h1 {{ font-size: 32px; }}
      .stats {{ grid-template-columns: 1fr; }}
      .node {{ flex-basis: 208px; }}
    }}
  </style>
</head>
<body>
  <main class="page">
    <section class="hero">
      <div>
        <h1>BitePal - App Flow Map</h1>
        <p class="lede">A static HTML reconstruction of the major flows in the BitePal iOS screenshot set. Representative screens are mapped as horizontal flows, with all 192 screenshots indexed below for reference.</p>
        <div class="legend">
          <span><i class="dot"></i> setup</span>
          <span><i class="dot blue"></i> daily tracking</span>
          <span><i class="dot yellow"></i> insight</span>
          <span><i class="dot red"></i> paywall/account</span>
          <span><i class="dot purple"></i> settings</span>
        </div>
      </div>
      <div class="stats">
        <div class="stat"><strong>192</strong><span>screenshots indexed</span></div>
        <div class="stat"><strong>7</strong><span>mapped flow groups</span></div>
        <div class="stat"><strong>5</strong><span>KoalaSleep opportunities</span></div>
      </div>
    </section>

    <nav class="nav" aria-label="Flow sections">
      {nav_links(FLOWS)}
      <a href="#index">All Screens</a>
    </nav>

    <section aria-labelledby="opportunities-title">
      <div class="sectionHead">
        <div>
          <p class="eyebrow">Competitor patterns</p>
          <h2 id="opportunities-title">KoalaSleep Opportunities</h2>
        </div>
        <p>These are product patterns from BitePal that look directly transferable to a sleep app without copying the nutrition domain.</p>
      </div>
      <div class="opportunities">
        {opportunity_cards()}
      </div>
    </section>

    {''.join(flow_section(flow, images) for flow in FLOWS)}

    <section class="indexArea" id="index">
      <h2>All Screens Index</h2>
      <p>This gallery preserves the full screenshot set in numeric order. Each thumbnail opens a larger preview.</p>
      {all_screenshot_index(images)}
    </section>
  </main>

  <div class="modal" id="modal" role="dialog" aria-modal="true" aria-label="Screenshot preview">
    <div class="modalPanel">
      <div class="modalTop">
        <h3 id="modalTitle">Screenshot</h3>
        <button type="button" id="modalClose">Close</button>
      </div>
      <img id="modalImage" alt="">
    </div>
  </div>

  <script>
    const modal = document.getElementById('modal');
    const modalImage = document.getElementById('modalImage');
    const modalTitle = document.getElementById('modalTitle');
    const closeButton = document.getElementById('modalClose');
    document.querySelectorAll('.shotButton, .indexShot').forEach((button) => {{
      button.addEventListener('click', () => {{
        modalImage.src = button.dataset.src;
        modalImage.alt = button.dataset.title;
        modalTitle.textContent = button.dataset.title;
        modal.classList.add('open');
      }});
    }});
    function closeModal() {{
      modal.classList.remove('open');
      modalImage.removeAttribute('src');
    }}
    closeButton.addEventListener('click', closeModal);
    modal.addEventListener('click', (event) => {{
      if (event.target === modal) closeModal();
    }});
    window.addEventListener('keydown', (event) => {{
      if (event.key === 'Escape') closeModal();
    }});
  </script>
</body>
</html>
"""


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate the BitePal app flow HTML map.")
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    args.output.mkdir(parents=True, exist_ok=True)
    images = prepare_images(args.source, args.output)
    html_text = render_html(images)
    target = args.output / "flow.html"
    target.write_text(html_text, encoding="utf-8")
    print(f"Wrote {target}")
    print(f"Prepared {len(images)} screen assets in {args.output / 'screens'}")


if __name__ == "__main__":
    main()
