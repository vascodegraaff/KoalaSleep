# Higgsfield setup

## Create three separate characters

### Kappy

Upload `../../assets/kappy-master-square.png` first. Add `kappy-standing.png`, `kappy-sitting.png`, and `kappy-hero-vertical.png` from the same folder as supporting references if the workflow permits multiple images. Treat the master square as the face and finish authority.

For animation, use `../10-rive-characters/project_koala-master-current.riv`. If the workflow cannot ingest Rive, attach `rive-gallery-demo.mp4` as motion reference and one matching image from `frames/` as the action/expression reference. The Rive manifest maps all ten native triggers to ad use cases.

### Maya

Upload only `maya-ugc-reference.png` for Maya's identity. Use her for morning confession, parked-car, and gentle testimonial content.

### Leo

Upload only `leo-ugc-reference.png` for Leo's identity. Use him for doomscrolling, late-night desk, phone-first, and dry-humor content.

Do not place Maya and Leo in the same automated identity slot. Do not use Kappy's hero illustration as a human style reference.

Do not ask a video model to redraw a Rive action that can be rendered natively. Prefer compositing a native Rive render over generative character motion whenever the platform workflow allows it.

## Add brand context

Use `brand-profile.json` when structured JSON is accepted. Use `knowledge-base.txt` when the interface expects plain text. Paste `../09-prompts/master-brand-prompt.md` into the reusable global prompt and `../09-prompts/negative-prompt.txt` into the default negative field.

## Product screenshots

Use screenshots as inserts or tracked-screen composites. Do not ask Higgsfield to redraw them. The numbered set covers home, sleep mode, stats, stages, sound events, challenges, onboarding, and paywall.

## Recommended automation variables

- `character`: kappy | maya_ugc | leo_ugc | hands_only
- `angle`: anti_shame | no_wearable | sound_discovery | tiny_habits | smart_wake | privacy
- `hook`: one line from `../09-prompts/hook-bank.csv`
- `proof_screen`: one filename from `../05-product-screens`
- `cta`: Meet Kappy | Track tonight | Try Koala free | Sleep a little kinder
- `duration`: 10 | 12 | 15 | 18
- `seed`: fixed per character and setting

## Quality-control gate

Reject a render if any of these are true:

- Kappy's nose, eyes, ears, blush, or tufts changed
- Generated or unreadable app UI appears
- A human face, hand, phone, or room is warped
- The video looks like a glossy corporate commercial
- Copy falls inside the platform UI zones
- A medical claim or guaranteed outcome appears
- The hook takes longer than 1.5 seconds to understand
- More than one core promise competes in the same asset
