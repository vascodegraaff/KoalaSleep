# Seedance / Superscale / usefastlane Workflow

This is the operating procedure for turning Koala concepts into ultra-realistic video creatives with consistent characters.

## 1. Pick the production mode

| Mode | Use when | Character choice |
|---|---|---|
| `ultra_realistic_ugc` | Face-to-camera/car/bedroom confession, founder-style native ad | Maya, Leo, or real filmed creator |
| `cinematic_mascot_realism` | Kappy monologue, mascot end card, cozy story | Kappy / Kappy asleep |
| `app_screen_composite` | Fast demos, screen recordings, no-wearable explanation | hands-only or Kappy overlay |
| `static_meta_story` | Static Meta creative or poster-style story | Kappy / app screen / product render |

## 2. Generate the prompt batch

```sh
python3 tools/creative_factory.py make \
  --concept score_without_shame \
  --character maya_ugc \
  --character kappy_plush \
  --style ultra_realistic_ugc \
  --seed 2400 \
  --out marketing/ai-creative-system/batches/score-test
```

Open `prompt_sheet.md` and paste one prompt per generator run.

## 3. Attach references

For Kappy prompts, attach at least one of:

- `docs/assets/koala-character.png`
- `Koala/Assets.xcassets/KoalaCharacter.imageset/KoalaCharacter.png`
- `Koala/Assets.xcassets/KoalaCharacterSitting.imageset/KoalaCharacterSitting.png`

For app-screen prompts, attach or composite real screens from:

- `design/figma-export/screens/screen__dashboard-populated.png`
- `design/figma-export/screens/cover__sleep-mode-active.png`
- `design/figma-export/screens/screen__stats-populated.png`
- `design/figma-export/screens/screen__stats-audio.png`

For human UGC, first create or shoot a small reference sheet for Maya/Leo, then reuse it across the whole campaign.

## 4. Superscale / usefastlane settings

Suggested defaults:

- Format: vertical 9:16.
- Length: 10-15 seconds.
- First-frame hook: use the generated hook exactly.
- Style: native UGC, not polished commercial.
- Captions: readable with sound off.
- Variants: 3-5 hooks per concept, only one character per batch when testing character consistency.

If the tool has a seed field, use the `Seed:` line from the generated prompt and save the output with the seed in the filename.

## 5. Seedance-style generation settings

- Use image references for Kappy or the human character whenever possible.
- Prompt with shot beats rather than one vague paragraph.
- Keep camera movement small. Overly cinematic movement causes character drift.
- Avoid too many UI details in a fully generated video; composite real app screens after if needed.
- Regenerate short segments rather than asking for a perfect 20s video in one pass.

## 6. Post-generation edit pass

1. Replace hallucinated UI with real app screenshots/screen recordings when needed.
2. Add captions in CapCut/Premiere if generator captions are blurry.
3. Keep Kappy end card consistent.
4. Export MP4 into the batch folder.
5. Run `review-checklist.md` before approving.

## 7. Best first tests

1. `score_without_shame` × `maya_ugc` — direct Superscale-style UGC test.
2. `no_wearable_phone_first` × `hands_only_phone` — easiest product-demo test.
3. `kappy_hot_take` × `kappy_plush` using `cinematic_mascot_realism` — mascot consistency test.
4. `what_kappy_heard` × `hands_only_phone` — highest curiosity angle if the audio card is ready.
