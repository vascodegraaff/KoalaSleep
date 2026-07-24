# Koala Sleep brand kit

This is the production-ready identity and automation kit for Koala Sleep. It is built from the current app, marketing copy, Kappy character bible, and real product screens.

## Fastest Higgsfield setup

1. Upload `../assets/kappy-master-square.png` as the primary mascot reference.
2. Upload `../assets/maya-ugc-reference.png` and `../assets/leo-ugc-reference.png` as separate human character references. Never blend their identities.
3. Upload the eight files in `05-product-screens/` as product/UI references.
4. Add `10-rive-characters/project_koala-master-current.riv` as the native animated mascot source. If `.riv` is unsupported, use the demo MP4 and rendered state frames in that folder.
5. Add `08-higgsfield/brand-profile.json` and `08-higgsfield/knowledge-base.txt` to the brand knowledge/context area.
6. Paste `09-prompts/master-brand-prompt.md` into your reusable brand prompt.
7. Add `09-prompts/negative-prompt.txt` as the default negative prompt.
8. Use `09-prompts/video-recipes.csv` for the first automation batch.

## What is included

- Vector and transparent PNG logo lockups
- 12-color production palette and machine-readable tokens
- Kappy master, standing, sitting, app icon, and vertical hero references
- Maya and Leo reusable UGC identity references
- Eight current product-screen references
- Hands-only bedside product scene
- 9:16, 4:5, 1:1, and 16:9 night backgrounds
- 9:16 and 1:1 end cards
- 9:16 Reels/TikTok safe-zone overlay
- Brand profile, character locks, prompt blocks, hook bank, and video recipes
- A one-page preview and complete usage guide
- Current Rive master and native-head binaries, demo video, state manifest, and rendered state references

## Source of truth

The tagline is **A kinder way to track sleep.**

The campaign sign-off is **Sleep a little kinder.**

The brand promise is a gentle, phone-first way to understand sleep without shame or wearable hardware. Koala Sleep is a wellness app, not a medical device.

## Folder map

| Folder | Use |
|---|---|
| `01-guidelines` | Visual, verbal, and compliance rules |
| `02-logos` | Logo lockups, mark, and watermark |
| `03-colors` | Palette preview and tokens |
| `../assets` | Flat library of Kappy, Maya, Leo, Rive state, and background images |
| `05-product-screens` | Real UI references for compositing |
| `06-scenes` | Reusable scene/reference photography |
| `07-templates` | Backgrounds, end cards, and safe zones |
| `08-higgsfield` | Import instructions and machine-readable profile |
| `09-prompts` | Master prompt, negatives, hooks, and recipes |
| `10-rive-characters` | Current animated Kappy source, actions, and rendered references |
| `scripts` | Deterministic asset regeneration |

Do not rename the asset or product-screen files after importing them; the prompt pack refers to these filenames.
