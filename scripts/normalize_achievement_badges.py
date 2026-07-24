#!/usr/bin/env python3
"""Normalize regenerated achievement badge silhouettes on transparent canvases."""

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
BADGE_DIR = ROOT / "design/achievement-badge-concepts/individual-png"

# Width-to-height targets for physical patch silhouettes. Circle and square badges
# are exactly 1:1; a point-up regular hexagon is sqrt(3):2; the calendar is 4:5.
TARGET_RATIOS = {
    "achievement-first-night.png": 1.0,
    "achievement-top-marks.png": 1.0,
    "achievement-well-rested.png": 1.0,
    "achievement-consistent-wake-time.png": 1.0,
    "achievement-quiet-night.png": 1.0,
    "achievement-routine-pro.png": 1.0,
    "achievement-goal-getter.png": 3**0.5 / 2,
    "achievement-dedicated.png": 4 / 5,
}


def normalize(path: Path, target_ratio: float) -> None:
    source = Image.open(path).convert("RGBA")
    alpha_bounds = source.getchannel("A").getbbox()
    if alpha_bounds is None:
        raise RuntimeError(f"No visible badge pixels in {path}")

    badge = source.crop(alpha_bounds)
    current_width, current_height = badge.size

    if target_ratio == 1.0:
        target_size = min(max(current_width, current_height), 440)
        target_width = target_size
        target_height = target_size
    else:
        target_height = min(current_height, 440)
        target_width = round(target_height * target_ratio)

    badge = badge.resize((target_width, target_height), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    offset = ((512 - target_width) // 2, (512 - target_height) // 2)
    canvas.alpha_composite(badge, offset)
    canvas.save(path, format="PNG", optimize=True)

    bounds = canvas.getchannel("A").getbbox()
    assert bounds is not None
    width = bounds[2] - bounds[0]
    height = bounds[3] - bounds[1]
    print(f"{path.name}: {width}x{height} ratio={width / height:.4f}")


def main() -> None:
    for filename, ratio in TARGET_RATIOS.items():
        normalize(BADGE_DIR / filename, ratio)


if __name__ == "__main__":
    main()
