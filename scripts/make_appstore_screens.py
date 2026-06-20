#!/usr/bin/env python3
"""Generate App Store marketing screenshots from raw device captures.

Brand-navy gradient background + bold headline/subhead + framed screenshot with a
soft shadow, exported at the required iPhone sizes (6.7" and 6.9"), flattened RGB.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HOME = os.path.expanduser("~")
SRC = os.path.join(HOME, "Downloads")
OUT = os.path.join(HOME, "Projects/KoalaSleep/marketing/appstore")

# (source file, output basename, headline lines, subhead)
SHOTS = [
    ("IMG_3269.PNG", "01-score",
     ["Finally, a sleep", "score that's kind"],
     "Wake up knowing how you slept — no shame."),
    ("IMG_3270.PNG", "02-stats",
     ["Watch your", "night take shape"],
     "Your sleep pattern, stages and trends — one swipe."),
    ("IMG_3271.PNG", "03-habits",
     ["Tiny habits,", "calmer nights"],
     "Gentle streaks and wins that actually stick."),
]

# App Store iPhone sizes (portrait): (width, height, label)
SIZES = [(1242, 2688, "1242x2688"), (1284, 2778, "1284x2778")]

# Brand palette (from KoalaTheme)
GRAD = [(0x0c, 0x10, 0x30), (0x1b, 0x21, 0x54), (0x3a, 0x3f, 0x86), (0x2e, 0x33, 0x6e)]
WHITE = (245, 246, 248)
SUB = (181, 187, 214)

ROUNDED = "/System/Library/Fonts/SFCompactRounded.ttf"
PLAIN = "/System/Library/Fonts/SFNS.ttf"
ARIAL_BOLD = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"


def load_font(path, size, variation=None):
    f = ImageFont.truetype(path, size)
    if variation:
        try:
            f.set_variation_by_name(variation)
        except Exception:
            pass
    return f


def headline_font(size):
    # Prefer SF Compact Rounded Heavy; fall back to Arial Bold.
    try:
        f = ImageFont.truetype(ROUNDED, size)
        try:
            f.set_variation_by_name("Heavy")
        except Exception:
            try:
                f.set_variation_by_name("Bold")
            except Exception:
                pass
        return f
    except Exception:
        return ImageFont.truetype(ARIAL_BOLD, size)


def subhead_font(size):
    try:
        f = ImageFont.truetype(PLAIN, size)
        try:
            f.set_variation_by_name("Semibold")
        except Exception:
            pass
        return f
    except Exception:
        return ImageFont.truetype(ARIAL_BOLD, size)


def vgradient(w, h, stops):
    base = Image.new("RGB", (w, h))
    px = base.load()
    n = len(stops) - 1
    for y in range(h):
        t = y / (h - 1)
        seg = min(int(t * n), n - 1)
        lt = t * n - seg
        a, b = stops[seg], stops[seg + 1]
        col = tuple(int(a[i] + (b[i] - a[i]) * lt) for i in range(3))
        for x in range(w):
            px[x, y] = col
    return base


def add_stars(img):
    import hashlib
    d = ImageDraw.Draw(img, "RGBA")
    w, h = img.size
    # deterministic pseudo-random scatter in the top third
    seeds = [(0.12, 0.10), (0.82, 0.08), (0.30, 0.05), (0.66, 0.13), (0.20, 0.16),
             (0.90, 0.18), (0.46, 0.04), (0.74, 0.20), (0.08, 0.21), (0.56, 0.17),
             (0.38, 0.12), (0.95, 0.11)]
    for i, (fx, fy) in enumerate(seeds):
        x, y = int(fx * w), int(fy * h)
        r = 3 + (i % 3)
        a = 70 + (i * 13) % 90
        d.ellipse([x - r, y - r, x + r, y + r], fill=(205, 214, 255, a))


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.size[0], img.size[1]], radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def render(src, lines, sub, W, H):
    canvas = vgradient(W, H, GRAD)
    # soft glow top-center
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W * 0.18, -H * 0.10, W * 0.82, H * 0.22], fill=(124, 108, 240, 70))
    glow = glow.filter(ImageFilter.GaussianBlur(120))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), glow).convert("RGB")
    add_stars(canvas)

    draw = ImageDraw.Draw(canvas)

    # --- text block ---
    hf = headline_font(int(W * 0.078))
    sf = subhead_font(int(W * 0.036))
    line_gap = int(W * 0.012)
    y = int(H * 0.058)
    for ln in lines:
        bb = draw.textbbox((0, 0), ln, font=hf)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        draw.text(((W - tw) / 2 - bb[0], y - bb[1]), ln, font=hf, fill=WHITE)
        y += th + line_gap
    y += int(W * 0.018)
    bb = draw.textbbox((0, 0), sub, font=sf)
    tw = bb[2] - bb[0]
    draw.text(((W - tw) / 2 - bb[0], y - bb[1]), sub, font=sf, fill=SUB)
    text_bottom = y + (bb[3] - bb[1])

    # --- screenshot ---
    shot = Image.open(src).convert("RGB")
    target_w = int(W * 0.80)
    scale = target_w / shot.width
    target_h = int(shot.height * scale)
    shot = shot.resize((target_w, target_h), Image.LANCZOS)
    radius = int(target_w * 0.045)
    shot_r = rounded(shot, radius)

    sx = (W - target_w) // 2
    sy = int(text_bottom + H * 0.045)
    # if it would overflow too far, nudge up so at most ~6% bleeds off bottom
    max_bottom = H + int(H * 0.02)
    if sy + target_h > max_bottom:
        sy = max_bottom - target_h

    # shadow
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([sx, sy + 26, sx + target_w, sy + target_h + 26], radius,
                         fill=(0, 0, 0, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(45))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), shadow)
    canvas.paste(shot_r, (sx, sy), shot_r)
    return canvas.convert("RGB")


def main():
    for w, h, label in SIZES:
        d = os.path.join(OUT, label)
        os.makedirs(d, exist_ok=True)
        for src_name, base, lines, sub in SHOTS:
            src = os.path.join(SRC, src_name)
            if not os.path.exists(src):
                print("MISSING:", src)
                continue
            img = render(src, lines, sub, w, h)
            out = os.path.join(d, f"{base}.png")
            img.save(out, "PNG")
            print(f"{label}  {img.size[0]}x{img.size[1]}  ->  {out}")


if __name__ == "__main__":
    main()
