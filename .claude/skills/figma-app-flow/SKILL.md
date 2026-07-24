---
name: figma-app-flow
description: >-
  Sync KoalaSleep's real, reachable screens (and their sheets, covers, and key
  animation keyframes) into a Figma "app flow" board — pixel-accurate screenshots
  captured from the iOS simulator, laid out as frames connected by navigation
  arrows, updated in place. Use when the user wants to push the current app pages
  to Figma, refresh the Figma flow to the latest build, or keep design and code in
  sync. Triggers: "update figma", "add the current pages to figma", "refresh the
  app flow", "sync screens to figma".
---

# figma-app-flow

Turns the running KoalaSleep app into a living Figma flow board. Two stages:

1. **Capture** — build + drive the app in the iOS Simulator via the `KoalaUITests`
   harness, screenshotting every reachable screen/sheet/cover and a set of animation
   keyframes. Pixel-accurate, deterministic (seeded demo data), re-runnable.
2. **Sync** — upsert one Figma frame per screenshot, lay groups out left-to-right,
   draw connector arrows from the navigation graph, attach animation notes, and set
   the screenshots as fills. **Update-in-place**: frames are matched by name, so a
   re-run refreshes the board without duplicating it.

Everything is data-driven by `flow-manifest.json`. To add a screen you add one
`snap(...)` step to the harness and one node (plus edges) to the manifest.

## Files

- `flow-manifest.json` — the source of truth: nodes, groups, navigation `edges`,
  `animations`, layout constants, and the list of orphaned (unreachable) views.
- `scripts/capture.sh` — build → run harness → extract PNGs. `scenario` =
  `all` (default) | `main` | `onboarding` | `empty` | `splash` |
  `achievements` | `quests`.
- `scripts/extract_screenshots.py` — pulls named attachments out of the `.xcresult`.
- `scripts/figma_build.js` — the `use_figma` layout builder (frames + arrows + labels).
- `scripts/build_figma_code.py` — injects the manifest (narrowed to captured nodes) into
  `figma_build.js` and writes the final `use_figma` code to `/tmp/koala_figma_build.js`.
- `scripts/build_html_board.py` — builds a self-contained **offline** HTML flow board
  (`design/figma-export/flow.html`) from the same screenshots + manifest. No Figma/MCP
  needed; opens in any browser. Use as a fallback when the Figma quota is exhausted, or
  as a shareable artifact. Includes a toolbar button that copies the captured assets as
  an SVG/HTML clipboard payload for pasting into the Figma page. (`scripts/extract_screenshots.py` is invoked by capture.sh.)
- Capture output → `design/figma-export/screens/<nodeKey with / as __>.png`.
- Figma target is remembered in `design/figma-export/figma.json`
  (`{ "fileKey": "...", "planKey": "...", "url": "..." }`).

The harness itself lives in the app repo (not this skill), so it stays in sync with
the code: `KoalaUITests/KoalaFlowSnapshotTests.swift`, plus the launch hooks in
`AppConfiguration` (KoalaApp.swift), `KoalaStore.makeForLaunch()`, and ContentView.
All hooks are gated behind the `-KOALA_*` launch arguments and are inert in production.

## Procedure

### 1. Capture screenshots

```sh
bash .claude/skills/figma-app-flow/scripts/capture.sh all
```

This regenerates the Xcode project, runs the six capture scenarios on a booted
simulator (set `KOALA_SIM_ID` to pin one), and writes PNGs to
`design/figma-export/screens/`. Each test is defensive — a control that moved just
drops one frame instead of failing the run. After it finishes, sanity-check the count
(expect ~51) and, if a frame is missing, grep the log for `KOALASNAP` to see which
steps fired, then re-run `testDumpTrees` (see Troubleshooting) to re-confirm labels.

### 2. Resolve the Figma target

- If `design/figma-export/figma.json` exists, reuse its `fileKey` (refresh in place).
- Otherwise call `whoami` to get the user's plan(s). If one plan, use its `key`; if
  several, ask which team. Then `create_new_file` (editorType `design`, e.g. name
  "KoalaSleep — App Flow"), and write `figma.json` with the returned `fileKey`,
  `planKey`, and `url`. (Creating a file is an outward action — confirm with the user
  if they haven't already asked for it.)

### 3. Build the board structure

Read `flow-manifest.json` and `scripts/figma_build.js`. Narrow the manifest's `nodes`
to those that actually have a PNG in `screens/` (so missing captures don't leave empty
frames). Substitute the JSON for the `/*__MANIFEST__*/ null` placeholder in
`figma_build.js`, then call `use_figma` with that as `code` and the resolved `fileKey`.

> Before calling `use_figma`, load the `/figma-use` skill (or the
> `skill://figma/figma-use/SKILL.md` resource) — it's mandatory and prevents common
> Plugin-API failures. Pass `skillNames: "resource:figma-use"`.

The builder returns `{ ids: {nodeKey: frameId}, created, updated, pageId }`. Keep the
`ids` map. If the return value isn't surfaced, call `get_metadata` on the file and map
frame **name** (`koala/<nodeKey>`) → **id** yourself.

### 4. Apply the screenshots as fills (quota-frugal)

**Each `upload_assets` / `use_figma` / `get_screenshot` call counts against the Figma
plan's MCP quota (Starter ≈ 20 calls/window); the `curl` POSTs are plain HTTPS and are
free.** So minimize MCP calls: request upload URLs in **batches of 5 without a nodeId**
(each `upload_assets` returns 5 URLs), POST all PNGs to capture their `imageHash`, then
set every frame's fill in **one** `use_figma` call. Full board ≈ `create_new_file` +
build `use_figma` + ⌈N/5⌉ `upload_assets` + 1 fill `use_figma` ≈ 8 MCP calls.

1. Request URLs: call `upload_assets({ fileKey, count: 5 })` ⌈N/5⌉ times (no `nodeId`).
   Collect the `submitUrl`s in a fixed order and pair each with a `nodeKey`.
2. POST each PNG and capture its hash (POSTs are free):
   `curl -sS -X POST "<submitUrl>" --data-binary @<png> -H "Content-Type: image/png"`
   → response `{ "imageHash": "..." }`. Build `{ nodeKey: imageHash }`.
3. One `use_figma` call: for each `nodeKey`, find frame `koala/<nodeKey>` and set
   `fills = [{ type: "IMAGE", imageHash, scaleMode: "FILL" }]` and `strokes = []`. Then
   delete any stray top-level FRAME on the page **not** named `koala/*` (the no-nodeId
   uploads create loose image frames) — safe because the page is dedicated to this board.

The frame aspect (300×650) matches the iPhone 16 screenshot ratio, so `FILL` shows the
whole screen with no crop. Frames carry a transparent + dashed-outline placeholder until
filled, so a partial run is obvious at a glance.

> Do NOT give frames an opaque placeholder fill — it hides the image. (Earlier the
> per-frame `upload_assets(nodeId)` path also worked but cost ~N MCP calls, which blows
> the Starter quota mid-run; prefer the batched approach above.)

### 5. Report

Tell the user the Figma URL, how many frames were created vs updated, and list any
nodes that didn't capture (with the reason from `flow-manifest.json`, e.g. time-driven
alarm states). Offer to open the file.

## Offline board (no Figma / no quota)

When the Figma quota is exhausted or you just want a quick shareable artifact, run:

```sh
python3 .claude/skills/figma-app-flow/scripts/build_html_board.py
```

It writes `design/figma-export/flow.html` — a single self-contained file (screenshots
embedded) with the same column layout + navigation arrows as the Figma board, openable
in any browser. To render a PNG preview headless:
`"/Applications/Brave Browser.app/Contents/MacOS/Brave Browser" --headless=new --force-device-scale-factor=0.5 --window-size=3360,5740 --screenshot=design/figma-export/flow_preview.png "file://$PWD/design/figma-export/flow.html"`

## What's in the board

- **Launch → Onboarding (5 steps) → Home / Stats / Profile** with Home day/night
  time-of-day environments and their empty-data
  variants, connected by navigation arrows colored by transition type (tab / sheet /
  cover / alert / push / dismiss / state).
- **Stats scroll coverage**: top, audio/key-metrics, and stages/insight scroll
  positions, because the production Stats screen is taller than one viewport.
- **Sheets & covers**: Remember alert, Sleep Mode (active, wake picker, sound picker,
  morning summary), achievement unlock covers, month calendar, sound picker, name sheet,
  alarm editor.
- **Animations** as keyframe rows + notes: smart-wake window toggle, calendar expand,
  sleep→morning, splash intro; plus annotations for ambient loops (koala breathing,
  star twinkle) and the time-driven alarm ring/snooze (see below).

## Known limits / extending

- **Orphaned views** (`SoundsView`, `TrendsView`, `InsightsView`, `RoutineView`,
  `SleepView`, `TrackSleepView`) have no call sites in the shipping app, so they're
  excluded. To include them, wire them into navigation or add a screenshot-host launch
  arg that renders a named view as the root, then add nodes for them.
- **Time-driven alarm states** (`Good morning!` ring, `Snoozing` countdown) only appear
  at the configured wake time, so they're documented as annotations rather than
  captured. To capture them, add a launch hook that forces `SleepModeView.alarmPhase`
  and snap them in the harness.
- **Adding a screen**: add a `snap("type/your-key")` step in
  `KoalaFlowSnapshotTests.swift` (reuse the `tap`/`waitFor`/`snap` helpers), then add a
  matching node (and any `edges`) to `flow-manifest.json`. Re-run capture + sync.

## Troubleshooting

- **A frame is missing after capture**: grep the test log for `KOALASNAP` to see which
  snaps fired. If a tap missed, the control label likely changed — run the label dumper:
  `xcodebuild test ... -only-testing:KoalaUITests/KoalaFlowSnapshotTests/testDumpTrees`
  and grep the output for `===TREE:` to get exact button/identifier strings, then fix
  the `tap("…")`/`waitFor("…")` argument.
- **A capture shows the wrong screen** (e.g. a stuck full-screen cover): the harness
  relaunches the app between the Sleep Mode segment and the tab captures for this
  reason; if you add risky gesture-driven states, isolate them with another relaunch.
- **`use_figma` errors**: ensure the `/figma-use` guidance was loaded first; check the
  Inter font style names ("Semi Bold", not "SemiBold").
- **Stale arrows after a re-run**: the builder tags its arrows with plugin data and
  clears them each run; if you hand-edit arrows, don't tag them with `koalaEdge`.
- **"reached the Figma MCP tool call limit on the Starter plan"**: each `upload_assets`
  call (and `use_figma`/`get_screenshot`) counts against the Figma plan's MCP quota, so a
full 25-frame sync can exhaust the Starter quota mid-run. The board structure and any
  fills that already POSTed are saved. Just re-run the sync once the quota resets (or on a
  higher plan): the builder updates the existing frames in place and you only need to
  re-upload the frames still showing the dark placeholder. The upload submit URLs expire
  after 10 minutes, so POST each PNG promptly after requesting its URL.
