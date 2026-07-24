# Koala Sleep badge system v2

## Audit

The previous asset catalog contained 12 embroidered PNGs, but the Challenges UI still rendered SF Symbols and only nine achievement rules. Three images—Early Bedtime, Morning Rhythm, and Quiet Night—had no unlock logic. Sleep streak celebrations existed at 3, 7, 14, and 30 nights, while only the 7-night milestone became a permanent badge. League tiers also reused achievement art, which made weekly progression visually ambiguous.

V2 resolves those gaps with:

- 15 data-backed achievement badges shown directly in Challenges and unlock celebrations.
- Permanent streak badges at 3, 7, 14, and 30 consecutive nights.
- Four separate, higher-prestige league crests.
- 512 × 512 RGBA masters with transparent backgrounds and balanced patch silhouettes.
- Existing stored league indices preserved; only the customer-facing names and artwork change.

## Achievement roster

| Badge | Unlock rule | Asset | Shape |
| --- | --- | --- | --- |
| First night | Track one sleep session | `Achievement-first-night` | True circle |
| First spark | Track 3 consecutive nights | `Achievement-first-spark` | Triangle |
| Week streak | Track 7 consecutive nights | `Achievement-week-streak` | Diamond |
| Rhythm keeper | Track 14 consecutive nights | `Achievement-rhythm-keeper` | Triangle |
| Moon keeper | Track 30 consecutive nights | `Achievement-moon-keeper` | True circle |
| Top marks | Reach a sleep score of 90 | `Achievement-top-marks` | True circle |
| Deep diver | Log one hour of deep sleep | `Achievement-deep-diver` | Teardrop |
| Goal getter | Meet the sleep goal on 5 nights | `Achievement-goal-getter` | Regular hexagon |
| Well rested | Log a night with zero wake-ups | `Achievement-well-rested` | True circle |
| Marathon | Sleep for nine hours | `Achievement-marathon` | Arch |
| Routine pro | Keep a habit streak for 7 days | `Achievement-routine-pro` | Rounded square |
| Dedicated | Track 30 total nights | `Achievement-dedicated` | Rounded rectangle |
| Early bedtime | Reach the configured target bedtime on 3 nights | `Achievement-early-bedtime` | Shield |
| Morning rhythm | Wake within one 30-minute window 5 times | `Achievement-consistent-wake-time` | True circle |
| Quiet night | Log 3 nights with one or fewer wake-ups | `Achievement-quiet-night` | True circle |

## League progression

The raw stored tier cases remain `seedling`, `sprout`, `canopy`, and `moonlight` so existing users keep their progress.

| Stored tier | Display name | Asset | Visual direction |
| --- | --- | --- | --- |
| `seedling` | Moonbeam League | `League-moonbeam` | Blue circular moonbeam medallion |
| `sprout` | Stardust League | `League-stardust` | Teal shooting-star hexagon |
| `canopy` | Dreamscape League | `League-dreamscape` | Purple cloud-and-moon arch |
| `moonlight` | Aurora League | `League-aurora` | Gold-trimmed aurora shield |

## Image-generation prompt set

All 19 assets were generated individually with the built-in ImageGen tool in reference-image mode. The style reference was `design/achievement-badge-concepts/koala-sleep-merit-badge-sheet-v1.png`.

Shared prompt:

> Create one production-ready iOS badge using the provided image only as a visual style reference. Premium embroidered scout patch made from cream twill with dense tactile thread, clean stitched borders, orthographic front view. Exactly one badge centered at about 76% of a square canvas. Keep the requested geometry perfectly balanced and never oval, skewed, or stretched. Use a flat chroma-key background to every edge with no cast shadow, glow, floor, vignette, gradient, or reflection outside the patch. No text, letters, numbers, watermark, extra badge, mockup, pin, ribbon, or banner.

Per-asset prompt variables:

| Asset | Geometry and emblem | Palette | Key |
| --- | --- | --- | --- |
| First night | True circle; blue crescent and stars | Sky blue, cream | Green |
| Top marks | True circle; gold star and laurels | Gold, cream | Green |
| First spark | Triangle; small flame | Coral, cream | Green |
| Week streak | Diamond; moon and central sparkle | Teal, blue, cream | Green |
| Rhythm keeper | Triangle; larger flame with stitch marks | Coral, cream | Green |
| Moon keeper | True circle; crescent, stars, and laurels | Navy, gold, cream | Green |
| Deep diver | Teardrop; crescent over waves | Purple, navy | Green |
| Goal getter | Regular hexagon; moon target | Forest green, cream | Magenta |
| Well rested | True circle; clouds and heart | Pink, cream | Green |
| Marathon | Arch; bed under crescent and stars | Purple, lavender | Green |
| Routine pro | Rounded square; three-item checklist | Lavender, blue | Green |
| Dedicated | Rounded rectangle; moon calendar | Sky blue, gold | Green |
| Early bedtime | Shield; sunset under crescent | Orange, navy | Green |
| Morning rhythm | True circle; alarm clock sunrise | Gold, blue | Green |
| Quiet night | True circle; closed eye and stars | Navy, lavender | Green |
| Moonbeam | True circle; crescent casting three beams | Blue, silver | Green |
| Stardust | Regular hexagon; shooting star and constellation | Teal, silver | Magenta |
| Dreamscape | Tall arch; dream cloud beneath crescent | Violet, silver | Green |
| Aurora | Symmetrical shield; aurora ribbons and gold star | Emerald, teal, violet, gold | Magenta |

The generated keyed sources are preserved in `generated-sources/`. Final chroma-cleaned masters are in `individual-png/`; they were processed with the ImageGen skill’s `remove_chroma_key.py`, contracted by one edge pixel, resized to 512 × 512, and validated as RGBA. Circular patches were then normalized to a square alpha bounding box (maximum measured width/height drift: 0.5%) so they remain visibly round at small UI sizes.
