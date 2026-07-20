# Internal Tooling Plan

This is the plan for turning Koala's growth work into an internal content operating system. The goal is not just to collect ideas. The goal is to make every strong external reference easy to break down, adapt to Koala, produce, post, measure, and repeat.

## North Star

Build a small internal toolchain that helps the team answer one question every day:

```text
What proven content pattern should we recreate next, and what exact app moment do we need to capture for it?
```

The toolchain should connect:

- Reference videos from TikTok, Instagram Reels, Shorts, and competitor apps.
- App Store Tracker snapshots for sleep, alarm, and wellness competitors.
- Koala-specific adaptations: hook, angle, shot list, screen flow, caption, CTA.
- App screenshots, flows, and editable annotations from the Figma exporter.
- Production status from idea to posted video.
- Performance data that decides whether a format gets repeated or killed.

## Tool 1: Content Ideas Canvas

Purpose:

- Save content references fast.
- Break each reference into reusable creative parts.
- Turn swipe-file links into Koala-ready briefs.

MVP behavior:

- Paste a TikTok, Instagram Reel, YouTube Short, or X link.
- Create a draggable idea card on a canvas.
- Capture platform, creator, format, hook, visual pattern, emotional angle, CTA, and why it worked.
- Write a Koala adaptation: first frame, voiceover, on-screen text, app screen needed, caption, pinned comment.
- Mark status: Inbox, Adapted, Scripted, Needs app capture, Ready to film, Editing, Scheduled, Posted, Repeat, Kill.
- Score pain clarity, Koala fit, native feel, filming ease, and repeatability.
- Export a production brief as Markdown or JSON.
- Persist locally first with `localStorage`; move to a real shared datastore only after the workflow is proven.

Good canvas primitives:

- Cards for individual reference videos.
- Lanes for workflow status.
- Clusters for pillars: doomscrolling, gentle sleep score, tiny bedtime win, privacy, morning review, sleep sounds.
- Links from idea cards to app-flow frames or required captures.
- Notes for variant ideas: same hook, different visual; same visual, different pain; same CTA, different app moment.

## Tool 2: Editable App Flow Webapp

Purpose:

- Turn the existing `design/figma-export/flow.html` from a static artifact into a working planning surface.
- Let content production choose exact app screens without opening Xcode or Figma.

MVP behavior:

- Load the generated app-flow board and screenshots.
- Select a screen/frame and edit internal notes: content use, screen state, capture difficulty, animation notes, CTA fit.
- Move frames or group them into content moments without touching the source manifest.
- Export updated annotations as JSON or Markdown.
- Copy selected screens into a "content brief" bundle.
- Keep the generated flow intact by putting the editable tool in a separate file if needed, for example `design/figma-export/editor.html`.

Future behavior:

- Read from the flow manifest as the source of truth.
- Save editor annotations separately, for example `design/figma-export/annotations.json`.
- Link a content idea to one or more app-flow frames.
- Mark missing captures needed for a video.
- Generate a shot list from selected app frames.

## Tool 3: Production Queue

Purpose:

- Make daily posting operational.
- Prevent promising ideas from getting stuck after inspiration.

MVP behavior:

- One queue item per video.
- Required fields: idea link, Koala adaptation, format, pillar, hook, shot list, app captures, caption, pinned comment, CTA, owner, status, target platform, target date.
- Statuses match the idea canvas so cards can move straight into production.
- Export queue rows to CSV or Markdown for manual scheduling.

Later:

- Import 24h and 72h post metrics.
- Show weekly review rankings.
- Generate repeat prompts for winners.
- Generate kill/rework notes for weak posts.

## Tool 4: Metrics Review Board

Purpose:

- Close the loop from posted content back into creative decisions.

MVP behavior:

- Manual entry for platform metrics: views, likes, comments, saves, shares, profile visits, link clicks, downloads, app-intent comments.
- Compute the existing 0-10 post score from `metrics-and-scaling.md`.
- Group posts by format and pillar.
- Flag repeat candidates after 72 hours.

Decision outputs:

- Repeat this exact format.
- Make five variants.
- Rework hook.
- Rework app moment.
- Kill format.

## Tool 5: Competitor Tracker

Purpose:

- Build a local database of niche apps, current App Store momentum, and marketing-channel evidence.
- Separate live market stats from manually researched campaign notes.
- Turn competitor research into Koala positioning and scaling ideas.

MVP behavior:

- Seed the tracker with known sleep tracker, alarm, snoring, and sleep-sound competitors.
- Refresh each app from App Store Tracker using the app detail, iTunes metadata, and country rankings endpoints.
- Store rank, rank change, revenue estimate, download estimate, rating, review count, top countries, app metadata, screenshots, and fetch timestamp.
- Track manual channel reads for paid ads, organic social, and UGC/creator activity.
- Fetch active Meta Ad Library snapshots by app name or Facebook Page ID, then store ad count, page names, platforms, hooks, and snapshot links.
- Run Apify Instagram/TikTok actors per competitor profile to sample post formats, hashtags, hooks, and top source links.
- Capture evidence URLs, positioning notes, and Koala opportunity notes.
- Export JSON, CSV, and Markdown briefs.
- Persist competitor records in a local SQLite database, with browser localStorage kept only as a backup/migration source.

## Paused Tool: Acquisition Command Center

Status: paused. The local `/acquisition` page was removed because its sample data
was not accurate enough for scaling decisions.

Purpose if rebuilt:

- Understand exactly where users come from across Meta Ads, Apple Search Ads, App Store organic, creator/UGC, organic social, web, and future attribution imports.
- Separate measured, blended, inferred, manual, and sample data so scale decisions are not made from weak evidence.
- Export a compact audit pack for Claude Ads analysis.

Rebuild requirements:

- Store app, source, event, and audit rows from measured platform exports or live connectors.
- Track connection state for App Store Connect, Apple Search Ads, Meta Ads, SKAN/AdAttributionKit/MMP, Content Studio, and Claude Ads.
- Show channel mix, spend, CPI, paid/organic share, source confidence, and attribution gaps.
- Let the operator add manual evidence rows before automated connectors exist.
- Export a Markdown acquisition audit pack for `/ads apple`, `/ads meta`, `/ads attribution`, `/ads tracking`, and `/ads budget`.
- Do not seed sample rows into the operator-facing dashboard.

## Data Model

Start with plain JSON that can later move to SQLite, Supabase, Airtable, or a small backend.

```json
{
  "id": "idea_001",
  "sourceUrl": "https://www.tiktok.com/...",
  "platform": "TikTok",
  "creator": "",
  "savedAt": "2026-06-23",
  "format": "POV",
  "pillar": "Doomscrolling",
  "hook": "",
  "whyItWorked": "",
  "koalaAdaptation": "",
  "firstFrame": "",
  "shotList": [],
  "appFrames": ["screen/dashboard-populated"],
  "caption": "",
  "pinnedComment": "",
  "cta": "",
  "status": "Inbox",
  "scores": {
    "painClarity": 0,
    "koalaFit": 0,
    "nativeFeel": 0,
    "filmingEase": 0,
    "repeatability": 0
  },
  "posted": {
    "url": "",
    "date": "",
    "metrics": {}
  }
}
```

## Build Sequence

Phase 1: Local MVPs.

- Build the content ideas canvas as a self-contained HTML tool.
- Build the Figma/app-flow editor as a separate self-contained HTML tool.
- Save data locally in the browser.
- Export Markdown and JSON so no data is trapped.

Phase 2: Shared source of truth.

- Move data to a simple repo-backed JSON file or SQLite database.
- Add import/export commands.
- Add a small index page for internal tools.
- Keep static HTML working as a fallback.

Phase 3: Workflow connections.

- Link idea cards to app-flow frames.
- Generate production briefs from selected idea plus selected app screens.
- Add a weekly review board that reads posted metrics.
- Generate repeat variants from winning formats.
- Connect Content Studio campaign IDs to acquisition rows so organic posts can be tied to App Store lift.
- Export acquisition audit packs to Claude Ads and save findings back into the command center.

Phase 4: Team operations.

- Add accounts, owners, due dates, and review states.
- Add lightweight permissions only if needed.
- Add cloud sync after the workflow is stable.
- Connect to analytics or App Store data when measurement infrastructure exists.

## Quality Bar

The tools should feel like working surfaces, not dashboards.

- Fast to open.
- No login for local MVP.
- Keyboard-friendly.
- Canvas interactions should be predictable.
- Export should always be available.
- Data should never be hidden in browser state only.
- The default path should move an idea toward filming, not just archiving.

## Immediate Next Steps

1. Ship the first content ideas canvas page.
2. Ship the first editable app-flow page.
3. Add an internal tools index page that links both.
4. Use the canvas for the next 20 saved references.
5. Use the app-flow editor to tag the 10 most filmable Koala app moments.
6. Review the workflow after one week and decide whether to keep data local or introduce a shared datastore.
7. Replace acquisition sample rows with measured App Store Connect and paid-platform imports.
