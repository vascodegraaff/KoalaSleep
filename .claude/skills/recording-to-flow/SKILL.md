---
name: recording-to-flow
description: >-
  Turn a screen recording of any app into an "app flow" board — the same
  frames-connected-by-navigation-arrows layout as the figma-app-flow export, but
  sourced from a video instead of the simulator. Extracts the distinct settled
  screens (dropping transition blur and duplicate revisits), lays them out in
  grouped columns, and draws navigation arrows inferred from the recording's
  order and motion. Use when the user drops in a screen recording / `.mp4`/`.mov`
  and wants a flow diagram, screen map, or "app flow like the Figma export".
  Triggers: "make an app flow from this recording", "extract the screens from
  this video", "build a flow board from this screen recording", "turn this video
  into a screen map".
---

# recording-to-flow

Turns a screen recording into a living app-flow board. Three stages:

1. **Extract** — `extract_screens.py` finds the screens the recording *dwells*
   on, throws away the blurry in-between transition frames, picks one sharp still
   per screen, de-duplicates revisited screens into one node, and classifies each
   transition's motion (cut / horizontal slide / vertical slide). Output: one PNG
   per unique screen, a numbered contact sheet, and `index.json`.
2. **Label** — *you* (vision) read the contact sheet + stills, name each screen,
   group them, and turn the temporal `sequence` + `transitions` hints into a
   navigation graph. Output: `flow-manifest.json`.
3. **Render** — `build_board.py` renders a single self-contained `flow.html`
   (screens embedded, opens in any browser) with grouped columns and colored
   navigation arrows. Optionally push the same manifest into Figma.

The mechanical script handles "which frames are real screens"; you handle the
semantics ("what is this screen and where does it go") — frames alone can't name
a screen or know that a back-swipe returned to an earlier node.

## Files

- `scripts/extract_screens.py` — ffmpeg sample → stable-dwell segmentation →
  sharp representative per screen → perceptual dedup → transition motion hints.
  Needs `ffmpeg`/`ffprobe`, `numpy`, `Pillow`.
- `scripts/build_board.py` — manifest + screens → self-contained `flow.html`.
  Includes a **Copy to Figma** toolbar button that places an SVG/HTML payload of
  the named screen assets on the clipboard for pasting into a Figma page. Pure
  stdlib.
- `flow-manifest.example.json` — the manifest schema with comments; copy + edit.

Nothing here is app-specific — it works on any recording.

## Procedure

### 1. Locate the video

The user usually drops a path (`.mp4`/`.mov`/`.webm`). If it's a URL, download
first: `curl -L -o /tmp/rec.mp4 "<URL>"`. Pick an output dir (default
`design/app-flow/` in the repo, or `/tmp/<name>` for a throwaway).

### 2. Extract the screens

```sh
python3 .claude/skills/recording-to-flow/scripts/extract_screens.py \
  "<video>" <outdir>
```

Writes `<outdir>/screens/screen_NN.png`, `<outdir>/contact_sheet.png`, and
`<outdir>/index.json`, and prints a one-line summary
(`sampled N frames -> S segments -> D dwells -> U unique screens`).

**Tune if the count looks wrong** (re-run is cheap, ~10s for 2 min @ 60fps):
- Too many near-identical screens / it split one scroll into many → raise
  `--same` (e.g. `0.03`) or `--min-dwell` (e.g. `1.0`).
- Missed a screen the user only paused on briefly → lower `--min-dwell` (e.g.
  `0.4`) or raise `--fps` (e.g. `8`).
- Same screen showing up as two nodes → raise `--dedup-bits` (e.g. `8`); two
  *different* screens merged into one → lower it (e.g. `4`).

### 3. Read the screens and write the manifest

Read `contact_sheet.png` first for the whole flow at a glance. The thumbnails are
small — when on-screen text matters, read the individual `screens/screen_NN.png`
stills (or build a few higher-res montage strips). Then author
`<outdir>/flow-manifest.json` (schema in `flow-manifest.example.json`):

- **Drop junk** — recordings often end on the Home screen, Control Center, or the
  app switcher. Leave those out of `nodes`.
- **Name + type** each screen. `type` colors its incoming arrow and is one of:
  `screen` (push/normal), `tab`, `sheet` (slides up, partial), `cover`
  (full-screen modal), `alert` (system/native dialog), `push`, `dismiss`,
  `replace` (onboarding step), `state` (same screen, different data/scroll).
- **Group** screens into a handful of columns (`groups`, in flow order) — e.g.
  Onboarding / Home / Settings / Paywall. Aim for ≤7 frames per row.
- **Edges** — start from `index.json`'s `sequence` (temporal order, with revisits)
  and `transitions` (each `kind`: `cut` → `replace`/`tab`/`state`; `slide-h` →
  `push`/`replace`; `slide-v` → `sheet`/`cover`). These are *hints* — you decide
  the real type and add a human label (the button/gesture that triggers it).
  Collapse A→A self-loops and obvious back-navigation; don't draw an edge per raw
  sample.
- Set `frameAspect` to the recording's `[width, height]` (in `index.json`'s
  `videoMeta`) so frames aren't cropped, and mark the key landing screen(s)
  `"primary": true`.

### 4. Render the board

```sh
python3 .claude/skills/recording-to-flow/scripts/build_board.py \
  <outdir>/flow-manifest.json
```

Writes `<outdir>/flow.html`. Open it, or render a PNG preview headless:

```sh
"/Applications/Brave Browser.app/Contents/MacOS/Brave Browser" --headless=new \
  --force-device-scale-factor=0.5 --window-size=2800,6000 \
  --screenshot=<outdir>/flow_preview.png "file://<outdir>/flow.html"
```

(Chrome works too with the same flags. Set `--window-size` height to the canvas
height `build_board.py` prints.) Eyeball it: every frame filled, arrows land on
the right screens, groups read left-to-right in flow order.

To copy the screens into Figma, open `flow.html`, click **Copy to Figma**, then
paste into the desired Figma page. The button exports named screenshot assets as
an SVG/HTML clipboard payload; the HTML board itself remains fully offline.

### 5. Report

Tell the user where `flow.html` is, how many screens it contains, which frames
you dropped as junk, and any transitions you were unsure about (so they can fix
the type/label). Offer to open it or push it to Figma.

## Optional: push to Figma

The manifest is schema-compatible with the `figma-app-flow` skill (`app`,
`groups`, `nodes` with `title`/`type`/`group`, `edges`). To put this board in a
real Figma file, reuse that skill's **batched upload** technique
(`.claude/skills/figma-app-flow/SKILL.md`, step 4): create a file, build one
frame per node named `<prefix>/<nodeKey>`, request `upload_assets` URLs in
batches of 5 (no `nodeId`), `curl`-POST each PNG to get its `imageHash`, then set
all fills in one `use_figma` call. Load `/figma-use` first. Each `upload_assets`/
`use_figma` call counts against the Figma MCP quota; the `curl` POSTs are free.

## How extraction works (so you can debug it)

- **Sampling** at `--fps` (6) gives evenly spaced low-res frames.
- **Dwell segmentation**: consecutive frames whose mean abs-diff is `< --same`
  belong to the same screen; a jump `>= --same` starts a new segment. Segments
  shorter than `--min-dwell` are transition flicker and get dropped — this is
  what removes mid-slide blur. Ambient motion (a looping animation, a blinking
  cursor) stays under `--same`, so it doesn't fragment a screen.
- **Representative**: within each kept dwell, the frame with the highest gradient
  energy (sharpest, least motion blur) is the still, extracted full-res via
  `ffmpeg -ss`.
- **Dedup**: 64-bit average hash per still; stills within `--dedup-bits` Hamming
  distance are the same node (handles back-navigation revisiting a screen).
- **Transition hints**: across the frames between two dwells, the centroid of
  inter-frame change is tracked; more horizontal travel → `slide-h`, more
  vertical → `slide-v`, a 1–2 frame change → `cut`. Low authority — confirm
  against the actual screens.

## Limits

- **Naming and routing are yours.** The script never invents screen names or the
  true navigation type — read the frames. `transitions` are motion hints, not
  ground truth (a fade looks like a `cut`; a tab switch can look like a `cut` or
  a `slide-h`).
- **Scroll vs. new screen**: a long scroll within one screen reads as several
  distinct stills (large frame diff). That's often desired (like the Stats
  scroll positions in figma-app-flow); merge them into one `state` chain or one
  node if you'd rather show the screen once.
- **Off-screen branches**: a flow board only shows what the recording walked
  through. Paths the user didn't tap won't appear — note that in the report.
- **Aspect**: set `frameAspect` from `videoMeta`; otherwise frames default to a
  393×852 phone ratio and a tablet/desktop recording will crop.
