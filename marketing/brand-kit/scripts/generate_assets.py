#!/usr/bin/env python3
"""Generate Koala Sleep's deterministic brand-kit assets.

The source of truth stays in this script so logos and marketing templates can be
regenerated without depending on a design application.
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT.parent / "assets"
LOGOS = ROOT / "02-logos"
COLORS = ROOT / "03-colors"
CHARACTERS = ASSETS
TEMPLATES = ROOT / "07-templates"
RIVE = ROOT / "10-rive-characters"

FONT_ROUNDED = Path("/System/Library/Fonts/SFNSRounded.ttf")
FONT_TEXT = Path("/System/Library/Fonts/SFNS.ttf")

PALETTE = {
    "night_deep": "#0C1030",
    "night": "#232856",
    "night_mid": "#2E336E",
    "iris": "#7C6CF0",
    "lavender": "#948CE0",
    "teal": "#5EC7C2",
    "star_glow": "#CDD6FF",
    "moon_cream": "#FFF3C7",
    "cloud": "#F2F5F2",
    "ink": "#1B1D2A",
    "coral": "#ED6E5C",
    "good_green": "#2BB673",
}


def rgba(hex_value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    value = hex_value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4)) + (alpha,)


def font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(path), size=size)


def ensure_dirs() -> None:
    for path in (ASSETS, LOGOS, COLORS, TEMPLATES):
        path.mkdir(parents=True, exist_ok=True)


def linear_gradient(size: tuple[int, int], top: str, bottom: str) -> Image.Image:
    width, height = size
    start = rgba(top)
    end = rgba(bottom)
    strip = Image.new("RGBA", (1, height))
    px = strip.load()
    for y in range(height):
        t = y / max(1, height - 1)
        px[0, y] = tuple(round(start[i] * (1 - t) + end[i] * t) for i in range(4))
    return strip.resize((width, height))


def add_stars(image: Image.Image, scale: float = 1.0) -> None:
    draw = ImageDraw.Draw(image)
    stars = [
        (0.10, 0.13, 3), (0.20, 0.23, 5), (0.32, 0.09, 3),
        (0.48, 0.18, 3), (0.61, 0.10, 4), (0.78, 0.22, 3),
        (0.90, 0.12, 5), (0.85, 0.38, 3), (0.14, 0.42, 4),
        (0.42, 0.34, 2), (0.67, 0.46, 4), (0.93, 0.56, 3),
    ]
    width, height = image.size
    for x, y, radius in stars:
        r = max(2, int(radius * scale))
        cx, cy = int(x * width), int(y * height)
        color = rgba(PALETTE["moon_cream"], 215)
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=color)


def add_moon(image: Image.Image, center: tuple[int, int], radius: int) -> None:
    glow = Image.new("RGBA", image.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx, cy = center
    gd.ellipse((cx - radius * 1.25, cy - radius * 1.25, cx + radius * 1.25, cy + radius * 1.25), fill=rgba(PALETTE["moon_cream"], 120))
    glow = glow.filter(ImageFilter.GaussianBlur(max(8, radius // 3)))
    image.alpha_composite(glow)

    draw = ImageDraw.Draw(image)
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=rgba(PALETTE["moon_cream"]))
    cut = int(radius * 0.44)
    draw.ellipse((cx - radius + cut, cy - radius - cut // 2, cx + radius + cut, cy + radius - cut // 2), fill=rgba(PALETTE["night_deep"]))


def transparent_logo(width: int, height: int, light: bool) -> Image.Image:
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    color = PALETTE["cloud"] if light else PALETTE["night_deep"]
    accent = PALETTE["moon_cream"] if light else PALETTE["iris"]
    r = int(height * 0.30)
    cx, cy = int(height * 0.42), height // 2
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=rgba(accent))
    draw.ellipse((cx - r + int(r * 0.42), cy - r - int(r * 0.10), cx + r + int(r * 0.42), cy + r - int(r * 0.10)), fill=(0, 0, 0, 0))
    word_font = font(FONT_ROUNDED, int(height * 0.42))
    sub_font = font(FONT_TEXT, int(height * 0.14))
    text_x = int(height * 0.82)
    draw.text((text_x, int(height * 0.20)), "Koala Sleep", font=word_font, fill=rgba(color), stroke_width=0)
    draw.text((text_x + 3, int(height * 0.68)), "SLEEP A LITTLE KINDER", font=sub_font, fill=rgba(color, 190), stroke_width=0)
    return image


def logo_svgs() -> None:
    svg_template = """<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="300" viewBox="0 0 1200 300">
  <defs><mask id="crescent"><rect width="300" height="300" fill="white"/><circle cx="160" cy="126" r="82" fill="black"/></mask></defs>
  <circle cx="126" cy="150" r="82" fill="{accent}" mask="url(#crescent)"/>
  <text x="245" y="155" font-family="SF Pro Rounded, Avenir Next, Arial Rounded MT Bold, sans-serif" font-size="114" font-weight="800" fill="{text}">Koala Sleep</text>
  <text x="252" y="215" font-family="SF Pro Text, Inter, Arial, sans-serif" font-size="28" font-weight="600" letter-spacing="5" fill="{sub}">SLEEP A LITTLE KINDER</text>
</svg>
"""
    (LOGOS / "koala-sleep-horizontal-dark.svg").write_text(svg_template.format(accent=PALETTE["iris"], text=PALETTE["night_deep"], sub=PALETTE["night_mid"]), encoding="utf-8")
    (LOGOS / "koala-sleep-horizontal-light.svg").write_text(svg_template.format(accent=PALETTE["moon_cream"], text=PALETTE["cloud"], sub=PALETTE["star_glow"]), encoding="utf-8")

    mark_svg = f"""<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop stop-color="{PALETTE['night_deep']}"/><stop offset="1" stop-color="{PALETTE['night_mid']}"/></linearGradient></defs>
  <rect width="512" height="512" rx="122" fill="url(#g)"/>
  <circle cx="238" cy="246" r="126" fill="{PALETTE['moon_cream']}"/>
  <circle cx="292" cy="210" r="126" fill="{PALETTE['night']}"/>
  <path d="M384 114l10 23 24 10-24 10-10 24-10-24-24-10 24-10z" fill="{PALETTE['moon_cream']}"/>
</svg>
"""
    (LOGOS / "koala-sleep-brand-mark.svg").write_text(mark_svg, encoding="utf-8")


def logo_pngs() -> None:
    transparent_logo(1200, 300, light=False).save(LOGOS / "koala-sleep-horizontal-dark.png")
    transparent_logo(1200, 300, light=True).save(LOGOS / "koala-sleep-horizontal-light.png")

    mark = linear_gradient((512, 512), PALETTE["night_deep"], PALETTE["night_mid"])
    mark = mark.resize((512, 512))
    mask = Image.new("L", (512, 512), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 511, 511), radius=122, fill=255)
    mark.putalpha(mask)
    add_moon(mark, (238, 246), 126)
    d = ImageDraw.Draw(mark)
    d.regular_polygon((384, 145, 4), n_sides=4, rotation=0, fill=rgba(PALETTE["moon_cream"]))
    mark.save(LOGOS / "koala-sleep-brand-mark.png")

    watermark = transparent_logo(800, 200, light=True)
    alpha = watermark.getchannel("A").point(lambda p: int(p * 0.72))
    watermark.putalpha(alpha)
    watermark.save(LOGOS / "koala-sleep-watermark-white.png")


def palette_assets() -> None:
    width, height = 1800, 980
    image = Image.new("RGB", (width, height), rgba(PALETTE["cloud"])[0:3])
    draw = ImageDraw.Draw(image)
    title = font(FONT_ROUNDED, 74)
    label = font(FONT_ROUNDED, 31)
    mono = font(FONT_TEXT, 24)
    draw.text((90, 70), "Koala Sleep color system", font=title, fill=rgba(PALETTE["night_deep"])[0:3])
    entries = list(PALETTE.items())
    cols = 4
    card_w, card_h = 380, 205
    gap_x, gap_y = 40, 38
    start_x, start_y = 90, 205
    for index, (name, value) in enumerate(entries):
        row, col = divmod(index, cols)
        x = start_x + col * (card_w + gap_x)
        y = start_y + row * (card_h + gap_y)
        draw.rounded_rectangle((x, y, x + card_w, y + card_h), radius=28, fill=rgba(value)[0:3])
        luminance = sum(rgba(value)[i] * (0.2126, 0.7152, 0.0722)[i] for i in range(3))
        text_color = rgba(PALETTE["night_deep"])[0:3] if luminance > 160 else rgba(PALETTE["cloud"])[0:3]
        draw.text((x + 24, y + 112), name.replace("_", " ").title(), font=label, fill=text_color)
        draw.text((x + 26, y + 157), value.upper(), font=mono, fill=text_color)
    image.save(COLORS / "koala-sleep-palette.png")


def typography_asset() -> None:
    width, height = 1800, 1120
    image = Image.new("RGB", (width, height), rgba(PALETTE["cloud"])[0:3])
    draw = ImageDraw.Draw(image)
    draw.text((90, 70), "Koala Sleep typography", font=font(FONT_ROUNDED, 72), fill=rgba(PALETTE["night_deep"])[0:3])
    draw.text((90, 200), "A kinder way to track sleep", font=font(FONT_ROUNDED, 104), fill=rgba(PALETTE["night"])[0:3])
    draw.text((94, 335), "SF Pro Rounded · Heavy · sentence case", font=font(FONT_TEXT, 30), fill=rgba(PALETTE["night_mid"])[0:3])
    draw.text((90, 465), "Wake up knowing how you slept — no shame.", font=font(FONT_ROUNDED, 63), fill=rgba(PALETTE["iris"])[0:3])
    body = "Gentle sleep insights, tiny habits, and calmer mornings.\nYour phone is enough. Your sleep stays yours."
    draw.multiline_text((94, 610), body, font=font(FONT_TEXT, 44), fill=rgba(PALETTE["ink"])[0:3], spacing=20)
    draw.rounded_rectangle((90, 850, 760, 990), radius=70, fill=rgba(PALETTE["iris"])[0:3])
    draw.text((260, 884), "Meet Kappy", font=font(FONT_ROUNDED, 54), fill=rgba(PALETTE["cloud"])[0:3])
    draw.text((900, 865), "Fallbacks", font=font(FONT_ROUNDED, 42), fill=rgba(PALETTE["night"])[0:3])
    draw.text((900, 925), "Avenir Next / Inter", font=font(FONT_TEXT, 38), fill=rgba(PALETTE["night_mid"])[0:3])
    image.save(ROOT / "01-guidelines" / "typography-specimen.png")


def background(size: tuple[int, int], filename: str) -> None:
    image = linear_gradient(size, PALETTE["night_deep"], PALETTE["night_mid"])
    scale = min(size) / 1080
    add_stars(image, scale=scale)
    add_moon(image, (int(size[0] * 0.79), int(size[1] * 0.16)), int(min(size) * 0.08))
    image.save(ASSETS / filename)


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def end_card(size: tuple[int, int], filename: str) -> None:
    image = linear_gradient(size, PALETTE["night_deep"], PALETTE["night_mid"])
    add_stars(image, scale=min(size) / 1080)
    draw = ImageDraw.Draw(image)
    width, height = size
    icon_src = Image.open(CHARACTERS / "app-icon-current-1024.png").convert("RGBA")
    icon_size = int(min(width * 0.45, height * 0.30))
    icon = icon_src.resize((icon_size, icon_size), Image.Resampling.LANCZOS)
    icon.putalpha(rounded_mask(icon.size, int(icon_size * 0.23)))
    icon_x = (width - icon_size) // 2
    icon_y = int(height * 0.17)
    image.alpha_composite(icon, (icon_x, icon_y))

    headline_font = font(FONT_ROUNDED, int(min(width * 0.085, height * 0.054)))
    sub_font = font(FONT_TEXT, int(min(width * 0.038, height * 0.024)))
    button_font = font(FONT_ROUNDED, int(min(width * 0.044, height * 0.028)))
    headline = "Sleep a little kinder"
    subtitle = "Gentle tracking. No wearable. No shame."
    hb = draw.textbbox((0, 0), headline, font=headline_font)
    sb = draw.textbbox((0, 0), subtitle, font=sub_font)
    headline_y = icon_y + icon_size + int(height * 0.055)
    draw.text(((width - (hb[2] - hb[0])) / 2, headline_y), headline, font=headline_font, fill=rgba(PALETTE["cloud"]))
    draw.text(((width - (sb[2] - sb[0])) / 2, headline_y + int(height * 0.075)), subtitle, font=sub_font, fill=rgba(PALETTE["star_glow"]))

    button_w, button_h = int(width * 0.52), int(height * 0.068)
    button_x = (width - button_w) // 2
    button_y = int(height * 0.77)
    draw.rounded_rectangle((button_x, button_y, button_x + button_w, button_y + button_h), radius=button_h // 2, fill=rgba(PALETTE["iris"]))
    cta = "Meet Kappy"
    cb = draw.textbbox((0, 0), cta, font=button_font)
    draw.text(((width - (cb[2] - cb[0])) / 2, button_y + (button_h - (cb[3] - cb[1])) / 2 - cb[1]), cta, font=button_font, fill=rgba(PALETTE["cloud"]))

    note = "KOALA SLEEP"
    nb = draw.textbbox((0, 0), note, font=sub_font)
    draw.text(((width - (nb[2] - nb[0])) / 2, int(height * 0.90)), note, font=sub_font, fill=rgba(PALETTE["star_glow"], 190))
    image.save(TEMPLATES / filename)


def safe_zone_overlay() -> None:
    width, height = 1080, 1920
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, width, 250), fill=(237, 110, 92, 45), outline=rgba(PALETTE["coral"], 190), width=5)
    draw.rectangle((0, height - 320, width, height), fill=(237, 110, 92, 45), outline=rgba(PALETTE["coral"], 190), width=5)
    draw.rounded_rectangle((80, 250, width - 80, height - 320), radius=28, outline=rgba(PALETTE["teal"], 220), width=6)
    label_font = font(FONT_ROUNDED, 34)
    draw.text((42, 40), "KEEP COPY OUT — PLATFORM UI", font=label_font, fill=rgba(PALETTE["cloud"], 220))
    draw.text((42, height - 280), "KEEP CTA OUT — PLATFORM UI", font=label_font, fill=rgba(PALETTE["cloud"], 220))
    draw.text((110, 280), "SAFE CONTENT AREA", font=label_font, fill=rgba(PALETTE["teal"], 240))
    image.save(TEMPLATES / "safe-zone-overlay-1080x1920.png")


def contact_sheet() -> None:
    items = [
        (CHARACTERS / "kappy-master-square.png", "Kappy master"),
        (CHARACTERS / "kappy-hero-vertical.png", "Kappy hero"),
        (CHARACTERS / "maya-ugc-reference.png", "Maya UGC"),
        (CHARACTERS / "leo-ugc-reference.png", "Leo UGC"),
        (ROOT / "06-scenes" / "hands-phone-bedside-vertical.png", "Hands-only"),
        (ROOT / "05-product-screens" / "03-stats-overview.png", "Stats screen"),
    ]
    canvas = Image.new("RGB", (1800, 1320), rgba(PALETTE["cloud"])[0:3])
    draw = ImageDraw.Draw(canvas)
    title_font = font(FONT_ROUNDED, 68)
    label_font = font(FONT_ROUNDED, 30)
    draw.text((70, 48), "Koala Sleep — brand kit preview", font=title_font, fill=rgba(PALETTE["night_deep"])[0:3])
    card_w, card_h = 500, 500
    thumb_w, thumb_h = 440, 390
    for index, (path, label) in enumerate(items):
        row, col = divmod(index, 3)
        x = 70 + col * 570
        y = 160 + row * 555
        draw.rounded_rectangle((x, y, x + card_w, y + card_h), radius=30, fill=(255, 255, 255), outline=rgba(PALETTE["star_glow"])[0:3], width=3)
        source = Image.open(path).convert("RGB")
        source.thumbnail((thumb_w, thumb_h), Image.Resampling.LANCZOS)
        tx = x + (card_w - source.width) // 2
        ty = y + 28 + (thumb_h - source.height) // 2
        canvas.paste(source, (tx, ty))
        draw.text((x + 28, y + 430), label, font=label_font, fill=rgba(PALETTE["night"])[0:3])
    canvas.save(ROOT / "brand-kit-preview.jpg", quality=92)


def rive_contact_sheet() -> None:
    paths = sorted(path for path in ASSETS.glob("rive-*.jpg") if path.name != "rive-states-contact-sheet.jpg")
    if not paths:
        return
    canvas = linear_gradient((1800, 1240), PALETTE["night_deep"], PALETTE["night_mid"])
    draw = ImageDraw.Draw(canvas)
    draw.text((70, 45), "Current Rive character states", font=font(FONT_ROUNDED, 68), fill=rgba(PALETTE["cloud"]))
    label_font = font(FONT_ROUNDED, 25)
    card_w, card_h = 390, 480
    for index, path in enumerate(paths[:8]):
        row, col = divmod(index, 4)
        x = 70 + col * 430
        y = 150 + row * 520
        draw.rounded_rectangle((x, y, x + card_w, y + card_h), radius=26, fill=rgba(PALETTE["cloud"]), outline=rgba(PALETTE["star_glow"]), width=3)
        source = Image.open(path).convert("RGB")
        source.thumbnail((330, 370), Image.Resampling.LANCZOS)
        canvas.paste(source, (x + (card_w - source.width) // 2, y + 25 + (370 - source.height) // 2))
        label = path.stem.split("-", 1)[-1].replace("-", " ").title()
        draw.text((x + 25, y + 420), label, font=label_font, fill=rgba(PALETTE["night"])[0:3])
    canvas.convert("RGB").save(ASSETS / "rive-states-contact-sheet.jpg", quality=92)


def main() -> None:
    ensure_dirs()
    logo_svgs()
    logo_pngs()
    palette_assets()
    typography_asset()
    for size, name in [
        ((1080, 1920), "background-night-9x16.png"),
        ((1080, 1350), "background-night-4x5.png"),
        ((1080, 1080), "background-night-1x1.png"),
        ((1920, 1080), "background-night-16x9.png"),
    ]:
        background(size, name)
    end_card((1080, 1920), "end-card-9x16.png")
    end_card((1080, 1080), "end-card-1x1.png")
    safe_zone_overlay()
    contact_sheet()
    rive_contact_sheet()
    print(f"Generated Koala Sleep brand assets in {ROOT}")


if __name__ == "__main__":
    main()
