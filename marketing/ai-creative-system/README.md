# Koala Sleep AI Creative System

A repo-backed system for quickly generating ultra-realistic Koala Sleep ad creatives with consistent reusable characters.

It is designed for tools like Superscale, usefastlane.ai, Seedance-style text/image-to-video workflows, and any editor where you paste a structured prompt.

## Quick start

```sh
# From the repo root
python3 tools/creative_factory.py list

# Generate a ready-to-paste prompt batch
python3 tools/creative_factory.py make \
  --concept score_without_shame \
  --concept no_wearable_phone_first \
  --character kappy_plush \
  --character maya_ugc \
  --seed 2400 \
  --out marketing/ai-creative-system/batches/first-test
```

Outputs:

- `prompt_sheet.md` — human-friendly paste sheet.
- `prompts.csv` — uploadable/importable prompt table.
- `batch.json` — source-of-truth manifest for the batch.

For a no-terminal workflow, open:

```text
marketing/ai-creative-system/lab.html
```

The lab runs locally in the browser and lets you select concept, character, style, hook, CTA, and seed.

## What this system gives you

1. **Consistent characters** — the locked-trait blocks in `character-bible.md` and `creative-recipes.json` keep Kappy, Maya, Leo, and hands-only demos repeatable.
2. **Paste-ready prompts** — the Python generator formats each idea into a Superscale/Seedance prompt with hook, shot beats, app moments, camera rules, negative prompt, and guardrails.
3. **Fast variant creation** — one command creates all hook × character variants for a concept.
4. **Brand and safety guardrails** — every prompt repeats Koala truths and avoids clinical/medical claims.
5. **Review loop** — use `review-checklist.md` before approving a generated creative.

## Files

| Path | Purpose |
|---|---|
| `creative-recipes.json` | Machine-readable source for concepts, characters, styles, hooks, beats, CTAs, and guardrails. |
| `character-bible.md` | Human-readable consistency bible for Kappy and reusable UGC characters. |
| `seedance-superscale-workflow.md` | SOP for Superscale/usefastlane/Seedance-style generation. |
| `review-checklist.md` | Approval checklist for realism, brand fit, app accuracy, and compliance. |
| `lab.html` | Local browser prompt builder. |
| `tools/creative_factory.py` | CLI batch generator. |
| `tests/test_creative_factory.py` | Unit tests for the generator. |

## Recommended daily workflow

1. Pick one concept from `creative-recipes.json`.
2. Generate 4-12 variants with the CLI or lab.
3. Attach reference assets from the character block when the generation tool supports them.
4. Generate at least 3 hooks per concept.
5. Approve only variants that pass the review checklist.
6. Upload winning creatives to Superscale/Meta/TikTok and save exports into a dated batch folder.
7. Log performance back into the existing growth/content system.

## Naming convention

```text
YYYY-MM-DD__concept-id__character-id__hook-N__seed-NNNN.mp4
```

Example:

```text
2026-06-30__score_without_shame__maya_ugc__hook-2__seed-2403.mp4
```

## Source assets to reuse

- Kappy reference: `docs/assets/koala-character.png`
- App mascot standing: `Koala/Assets.xcassets/KoalaCharacter.imageset/KoalaCharacter.png`
- App mascot sitting: `Koala/Assets.xcassets/KoalaCharacterSitting.imageset/KoalaCharacterSitting.png`
- App screens: `design/figma-export/screens/`
- Existing ad concepts: `marketing/koala sleep ad concepts/concepts-brief.md`
