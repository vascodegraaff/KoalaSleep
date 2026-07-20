#!/usr/bin/env python3
"""Extract the distinct *settled* screens from a screen recording.

A screen recording dwells on a screen, transitions (slide/fade), dwells on the
next, and so on. This script finds those dwell segments, drops the blurry
in-between transition frames, picks one sharp representative still per screen,
de-duplicates revisited screens, and classifies the motion of each transition
(cut / horizontal slide / vertical slide) as a hint for the navigation graph.

Outputs into OUTDIR:
  screens/screen_NN__<auto>.png  one full-res still per unique screen
  contact_sheet.png              numbered montage of every unique screen
  index.json                     ordered screens, dwell times, dedup map, and
                                 transition hints — the input for the manifest step

Usage:
  extract_screens.py VIDEO OUTDIR [--fps N] [--min-dwell S] [--same F]
                                  [--cut F] [--dedup-bits N] [--analysis-width W]

Tunables (sensible defaults; print summary then adjust if over/under-segmenting):
  --fps           analysis sampling rate (default 6)
  --min-dwell     min seconds a screen must be held to count (default 0.6)
  --same          per-frame mean-abs-diff (0..1) below which two frames are the
                  "same screen" — tolerates ambient animation (default 0.018)
  --cut           diff above which a frame pair is a hard transition (default 0.10)
  --dedup-bits    aHash Hamming distance under which two screens are one node (default 6)
  --analysis-width downscaled width used for diffing/hashing (default 320)
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFont


def run(cmd):
    return subprocess.run(cmd, check=True, capture_output=True, text=True)


def probe(video):
    out = run([
        "ffprobe", "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=width,height,r_frame_rate",
        "-show_entries", "format=duration",
        "-of", "json", video,
    ]).stdout
    info = json.loads(out)
    st = info["streams"][0]
    num, den = (st["r_frame_rate"].split("/") + ["1"])[:2]
    fps = float(num) / float(den) if float(den) else 0.0
    return {
        "width": int(st["width"]),
        "height": int(st["height"]),
        "fps": fps,
        "duration": float(info["format"]["duration"]),
    }


def ahash(gray64):
    """64-bit average hash from a small grayscale frame."""
    small = np.asarray(Image.fromarray(gray64).resize((8, 8), Image.BILINEAR), dtype=np.float64)
    bits = small > small.mean()
    return int("".join("1" if b else "0" for b in bits.flatten()), 2)


def hamming(a, b):
    return bin(a ^ b).count("1")


def sharpness(gray):
    """Gradient energy — higher means crisper (less motion blur)."""
    gx = np.diff(gray.astype(np.float64), axis=1)
    gy = np.diff(gray.astype(np.float64), axis=0)
    return float(gx.var() + gy.var())


def load_gray(path, size):
    img = Image.open(path).convert("L").resize(size, Image.BILINEAR)
    return np.asarray(img, dtype=np.uint8)


def classify_transition(frames_gray):
    """Given the grayscale frames spanning a transition (last-stable .. first-stable),
    return (kind, confidence). kind in {cut, slide-h, slide-v}.

    Tracks the centroid of inter-frame change; horizontal travel vs vertical travel
    of that centroid decides the axis. A 1-2 frame change is a cut/fade."""
    if len(frames_gray) <= 2:
        return "cut", 0.5
    xs, ys = [], []
    for a, b in zip(frames_gray, frames_gray[1:]):
        d = np.abs(a.astype(np.float64) - b.astype(np.float64))
        if d.sum() < 1e-6:
            continue
        col = d.sum(axis=0)
        row = d.sum(axis=1)
        xs.append(np.argmax(col))
        ys.append(np.argmax(row))
    if len(xs) < 2:
        return "cut", 0.5
    h, w = frames_gray[0].shape
    x_travel = (max(xs) - min(xs)) / w
    y_travel = (max(ys) - min(ys)) / h
    if max(x_travel, y_travel) < 0.12:
        return "cut", 0.5
    if x_travel >= y_travel:
        return "slide-h", min(1.0, 0.4 + x_travel)
    return "slide-v", min(1.0, 0.4 + y_travel)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("outdir")
    ap.add_argument("--fps", type=float, default=6.0)
    ap.add_argument("--min-dwell", type=float, default=0.6)
    ap.add_argument("--same", type=float, default=0.018)
    ap.add_argument("--cut", type=float, default=0.10)
    ap.add_argument("--dedup-bits", type=int, default=6)
    ap.add_argument("--analysis-width", type=int, default=320)
    args = ap.parse_args()

    if not os.path.isfile(args.video):
        sys.exit(f"no such video: {args.video}")

    meta = probe(args.video)
    aw = args.analysis_width
    ah_ = max(1, round(aw * meta["height"] / meta["width"]))
    screens_dir = os.path.join(args.outdir, "screens")
    os.makedirs(screens_dir, exist_ok=True)

    tmp = tempfile.mkdtemp(prefix="r2f_")
    try:
        # Pass A: downscaled analysis frames at the sampling rate.
        run([
            "ffmpeg", "-v", "error", "-i", args.video,
            "-vf", f"fps={args.fps},scale={aw}:{ah_}",
            "-q:v", "3", os.path.join(tmp, "a_%05d.jpg"),
        ])
        files = sorted(f for f in os.listdir(tmp) if f.startswith("a_"))
        if not files:
            sys.exit("no frames extracted")
        grays, times = [], []
        for i, f in enumerate(files):
            grays.append(load_gray(os.path.join(tmp, f), (aw, ah_)))
            times.append(i / args.fps)
        n = len(grays)

        # Consecutive normalized diffs.
        diffs = [0.0]
        for i in range(1, n):
            diffs.append(float(np.abs(grays[i].astype(np.int16) - grays[i - 1].astype(np.int16)).mean()) / 255.0)

        # Segment into dwell runs: cut a new segment whenever a frame differs from
        # the previous by >= same-threshold. Transition frames form their own short
        # runs and get filtered by min-dwell.
        segments = []  # list of (start_idx, end_idx_inclusive)
        seg_start = 0
        for i in range(1, n):
            if diffs[i] >= args.same:
                segments.append((seg_start, i - 1))
                seg_start = i
        segments.append((seg_start, n - 1))

        min_frames = max(1, round(args.min_dwell * args.fps))
        kept = [(s, e) for (s, e) in segments if (e - s + 1) >= min_frames]
        if not kept:
            # fall back to the longest few segments
            kept = sorted(segments, key=lambda se: se[1] - se[0], reverse=True)[:8]
            kept.sort()

        # Representative (sharpest) frame per kept segment.
        reps = []
        for (s, e) in kept:
            best_i, best_sh = s, -1.0
            for i in range(s, e + 1):
                sh = sharpness(grays[i])
                if sh > best_sh:
                    best_sh, best_i = sh, i
            reps.append({
                "seg": (s, e),
                "rep": best_i,
                "t": times[best_i],
                "dwell": round((e - s + 1) / args.fps, 2),
                "hash": ahash(grays[best_i]),
            })

        # Dedup revisited screens -> node ids.
        nodes = []  # unique screens, order of first appearance
        for r in reps:
            match = None
            for node in nodes:
                if hamming(r["hash"], node["hash"]) <= args.dedup_bits:
                    match = node
                    break
            if match:
                r["node"] = match["id"]
            else:
                nid = len(nodes) + 1
                node = {"id": nid, "hash": r["hash"], "rep": r["rep"], "t": r["t"], "dwell": r["dwell"]}
                nodes.append(node)
                r["node"] = nid

        # Transition hints between temporally consecutive segments.
        transitions = []
        for a, b in zip(reps, reps[1:]):
            a_end = a["seg"][1]
            b_start = b["seg"][0]
            span = grays[a_end:b_start + 1] if b_start > a_end else grays[a_end:a_end + 2]
            kind, conf = classify_transition(span)
            transitions.append({
                "from_node": a["node"], "to_node": b["node"],
                "kind": kind, "confidence": round(conf, 2),
                "at": round(a["seg"][1] / args.fps, 2),
            })

        # Extract a full-res still for each unique node.
        for node in nodes:
            fname = f"screen_{node['id']:02d}.png"
            out_png = os.path.join(screens_dir, fname)
            run([
                "ffmpeg", "-v", "error", "-y", "-ss", f"{node['t']:.3f}",
                "-i", args.video, "-frames:v", "1", out_png,
            ])
            node["file"] = os.path.join("screens", fname)

        # Contact sheet montage.
        build_contact_sheet(nodes, screens_dir, os.path.join(args.outdir, "contact_sheet.png"))

        index = {
            "video": os.path.abspath(args.video),
            "videoMeta": meta,
            "params": vars(args),
            "screens": [
                {"id": nd["id"], "file": nd["file"], "t": round(nd["t"], 2), "dwell": nd["dwell"]}
                for nd in nodes
            ],
            "sequence": [{"node": r["node"], "t": round(r["t"], 2), "dwell": r["dwell"]} for r in reps],
            "transitions": transitions,
        }
        with open(os.path.join(args.outdir, "index.json"), "w") as f:
            json.dump(index, f, indent=2)

        print(f"video: {meta['width']}x{meta['height']} {meta['duration']:.1f}s @ {meta['fps']:.0f}fps")
        print(f"sampled {n} frames -> {len(segments)} segments -> {len(kept)} dwells -> {len(nodes)} unique screens")
        print("transitions:", ", ".join(f"{t['from_node']}->{t['to_node']}:{t['kind']}" for t in transitions))
        print(f"wrote {len(nodes)} screens, contact_sheet.png, index.json to {args.outdir}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def build_contact_sheet(nodes, screens_dir, out_path, cols=6, thumb_w=240):
    if not nodes:
        return
    thumbs = []
    for node in nodes:
        img = Image.open(os.path.join(os.path.dirname(screens_dir), node["file"])).convert("RGB")
        ratio = thumb_w / img.width
        thumbs.append((node, img.resize((thumb_w, round(img.height * ratio)))))
    th = max(t[1].height for t in thumbs)
    pad, label_h = 16, 28
    rows = (len(thumbs) + cols - 1) // cols
    cell_w = thumb_w + pad
    cell_h = th + label_h + pad
    sheet = Image.new("RGB", (cols * cell_w + pad, rows * cell_h + pad), (244, 244, 246))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 18)
    except OSError:
        font = ImageFont.load_default()
    for i, (node, thumb) in enumerate(thumbs):
        r, c = divmod(i, cols)
        x = pad + c * cell_w
        y = pad + r * cell_h
        draw.text((x + 2, y), f"#{node['id']}  {node['t']:.1f}s", fill=(28, 28, 40), font=font)
        sheet.paste(thumb, (x, y + label_h))
    sheet.save(out_path)


if __name__ == "__main__":
    main()
