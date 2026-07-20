# AI UGC Ad Pipeline — Research & Architecture

Research date: 2026-07-02. Goal: replicate Superscale's consistent-character UGC video ads on fal.ai at a fraction of the cost, integrated into `internal/content-studio`.

Decisions locked in:

- Mimic workflow: competitor ad video → auto-analyzed into an **editable brief** → generate.
- Characters: **2–5 persistent Koala personas** reused across all ads.
- Priority format: **UGC talking-head + app b-roll** for TikTok/Meta.
- Build shape: **extend content-studio** (Next.js + SQLite + fal.ai).

## 1. How Superscale actually works

Superscale is an **orchestration layer over third-party models**, not a proprietary-model shop. Evidence by confidence:

High confidence (their own pages / our in-app screenshot):

- Their template picker names the underlying models outright: "Full Seedance Video Ad" (ByteDance Seedance), "Sora 2 Video" (OpenAI, ≤12–20s clips), plus "Talking Head" and "Speaking Character" templates.
- Their own guide (`superscale.ai/learn/mastering-ai-ugc-with-superscale`) states they use **ElevenLabs** for voices (auto-matched per character) and **Higgsfield** as the speaking-character/lipsync backbone.
- Talking-head pipeline is architected as **separate TTS stage + lipsync stage** (25+ languages), not native-audio video generation.
- End-to-end agentic flow: paste product link → researches winning competitor ads → insights → ready-to-launch ads (same shape as our planned pipeline).

Medium confidence (third-party reviews, some conflicts):

- Character consistency = **curated library (300+ characters) + custom "character cloning" from a single reference image**, restyleable via scene/clothing prompts. No LoRA training or multi-image set is mentioned anywhere — this is reference-image identity conditioning.
- Custom characters are tier-gated (~5 on the $99 plan, 10 on $199, unlimited on $399).
- Seedance is the default video model (15s hook-driven outputs); Speaking Character templates go up to 120s.

### Superscale cost, decoded

Tiers (consistent across Capterra/aimojo/ad-stack): Starter $49/mo = 4,000 credits, Advanced $99 = 8,000, Pro $199 = 16,000, Scale $399 = 32,000 → **~$0.0122/credit at every tier**. Credit costs from our own in-app screenshot:

| Template | Credits | ≈ USD |
|---|---|---|
| Speaking Character (≤1.5 min) | 970 | ~$11.90 |
| Talking Head (≤1.5 min) | 900 | ~$11.00 |
| Full Seedance Video Ad (≤45s) | 500 | ~$6.10 |
| Sora 2 Video (≤20s) | 720 | ~$8.80 |

Plus the subscription floor ($49–399/mo whether you generate or not). Their own marketing says "under $10 per speaking character ad", which matches.

## 2. SOTA character consistency — what production tools actually do

Diffusion models have no shared state between generations, so consistency must be injected. Four techniques, in order of production adoption:

1. **Reference-image conditioning (the industry default, incl. Superscale).** Keep one canonical portrait per persona; every generation starts from that image. Audio-driven avatar models (Kling AI Avatar, OmniHuman) animate *the exact input image*, so identity is preserved by construction. Cross-ad consistency = always start from the same image.
2. **Identity-preserving image editing** for variety: Seedream 4 Edit / nano-banana (Gemini image) take the canonical portrait + a prompt ("same woman, sitting in a dim bedroom holding an iPhone") and return the persona in a new scene/outfit with the face intact. This is how one reference photo becomes an entire wardrobe of first frames.
3. **Character LoRA training** (Flux/WAN trainers, $2/run on fal): heavier, but gives arbitrary poses/compositions at max fidelity. Production tools mostly *don't* do this per user character — it's the upgrade path if edit-based restyling drifts (e.g. full-body shots holding the product).
4. **Native multi-reference video conditioning** (Kling "Elements"-style, Veo reference images): useful for b-roll featuring the persona, still weaker than image-first + avatar animation for talking heads.

**Recommended persona system for Koala:** per persona, store (a) canonical portrait, (b) a reference pack of 4–6 Seedream-edited variants (angles/outfits/settings), (c) a pinned voice ID. Optionally later: a $2 Flux LoRA per persona. This matches or beats Superscale's single-reference cloning.

## 3. Verified fal.ai stack + pricing (checked 2026-07-02, primary pages)

| Stage | Model (fal endpoint) | Price (verbatim from fal) | Notes |
|---|---|---|---|
| Talking head — budget | `fal-ai/kling-video/ai-avatar/v2/standard` | **$0.0562/s** | image+audio → video; duration auto-matches audio |
| Talking head — quality | `fal-ai/bytedance/omnihuman` | **$0.14/s** | image+audio, ≤30s per clip; v1.5 ≈ $0.16/s, 60s@720p |
| Talking head — long-form alt | `fal-ai/infinitalk` (note spelling) | $0.20/s 480p / $0.40/s 720p | unlimited-length identity hold; pricier on fal — skip unless needed |
| Lipsync onto existing video | `fal-ai/sync-lipsync/v2` | **$3/min** ($5/min pro) | re-dub winning ads into variants without regenerating |
| Persona stills / restyling | `fal-ai/bytedance/seedream/v4/edit` | **$0.03/image** | multi-reference input |
| Persona stills alt | `fal-ai/nano-banana/edit` | **$0.039/image** | Gemini-based editing |
| B-roll (generated) | `fal-ai/bytedance/seedance/v1/pro/image-to-video` | **~$0.74 / 5s @1080p** ($3/M video tokens); Lite: $0.18/5s @720p | same model family Superscale defaults to |
| Premium scene gen | `fal-ai/veo3.1` | $0.20/s, **$0.40/s with native audio** | 8s/gen, extendable ~148s; native dialogue+lipsync in one pass |
| TTS — budget | `fal-ai/minimax/speech-02-hd` | **$0.10 / 1k chars** | 300+ voices, emotion control |
| TTS — quality (industry std) | `fal-ai/elevenlabs/tts/eleven-v3` (or `turbo-v2.5`) | $0.10 / 1k chars (turbo: $0.05) | Arcads runs entirely on ElevenLabs voices |
| Transcription | `fal-ai/elevenlabs/speech-to-text` (Scribe) | ~$0.008/min | for caption timing + competitor transcripts |
| Persona LoRA (optional) | `fal-ai/flux-lora-fast-training` | **$2/run** (1000 steps) | per-persona upgrade path |

Analysis stage (off-fal): **Gemini video understanding** — one API call on a competitor mp4 returns transcript + visual description + timestamped structure (samples 1fps video, 1Kbps audio). Cents per ad. Fallback: Whisper/Scribe transcript + keyframes → Claude.

## 4. Cost per finished 30s talking-head UGC ad

Assume ~20s of persona on camera, ~10s app b-roll, ~500-char script.

| Item | Budget stack | Quality stack |
|---|---|---|
| Competitor-ad analysis (Gemini) | ~$0.03 | ~$0.03 |
| Scene still (Seedream edit ×2) | $0.06 | $0.06 |
| TTS 500 chars | $0.05 (MiniMax) | $0.10 (ElevenLabs v3) |
| Talking-head 30s | $1.69 (Kling std) | $4.20 (OmniHuman) |
| **Total** | **~$1.83** | **~$4.39** |

vs Superscale ~$11/talking-head ad + $49–399/mo floor. **Roughly 3–8× cheaper per ad, no subscription, and 3–5 hook/script variants of one ad cost ~$1.50 each** (re-TTS + re-animate only, stills reused). A/B variant spam — the whole point of UGC ads — is where the economics really win.

The current MVP deliberately outputs a single talking-head video. App captures
remain useful for briefs and manual edits, but are not composited during generation.

## 5. Pipeline architecture (content-studio extension)

```
[Competitor Tracker]                [Persona Studio]
 Meta Ad Library snapshot            canonical portrait (Seedream/Flux)
   │  Apify actor / manual mp4        + reference pack (Seedream v4 edit)
   ▼                                  + pinned voice ID (ElevenLabs/MiniMax)
[1. INGEST]  ad video file                     │
   ▼                                           │
[2. ANALYZE] Gemini video understanding        │
   → hook, transcript, shot list, on-screen    │
     text, pacing, CTA (timestamped JSON)      │
   ▼                                           │
[3. BRIEF]   editable Koala adaptation ◄───────┘
   (reuses the brief shape from internal-tooling-plan.md:
    hook / script / shots / app frames / caption / CTA)
   ▼
[4. GENERATE] job DAG per variant, via fal queue API + webhooks
    a. TTS script segments        (MiniMax / ElevenLabs)
    b. scene first-frame          (Seedream v4 edit on persona)
    c. finished talking-head video (Kling Avatar v2 → OmniHuman for hero ads)
    d. save provider output directly as the render
   ▼
[5. REVIEW]  variants in UI → approve → export to Production Queue / Meta
```

Data model (same SQLite DB, JSON-blob pattern like `competitors`):

- `personas` — id, name, canonical_image, reference_pack[], voice_id, style notes, lora_id?
- `ad_briefs` — id, source (competitor ad ref / manual), analysis_json, editable brief fields, status
- `generation_jobs` — id, brief_id, persona_id, stage, fal_request_ids[], costs, status, error
- `ad_renders` — id, job_id, variant label, file path, duration, total_cost, review status

API routes: `/api/personas`, `/api/analyze-ad`, `/api/generate-ad`, `/api/generation-jobs/[id]`. Client: `@fal-ai/client` with `FAL_KEY` env, queue mode + webhook (or polling in dev).

### Build sequence

1. **Persona studio** (highest leverage, cheapest to validate): create 2–3 personas, generate reference packs, eyeball consistency across 10 Seedream edits. ~$1 of API spend.
2. **Generation happy path as a script first**: brief JSON → TTS → Kling Avatar → save the provider output directly. Validate quality vs a real Superscale output before adding editing infrastructure.
3. **Analyze stage**: Gemini on 3 competitor ads from the tracker; tune the brief JSON schema.
4. **Wire into content-studio**: routes + tables + a minimal generate/review page; hook ad-video ingest to the existing Apify token (Ad Library snapshot video scraper actor).
5. **Variant engine**: same brief × N hooks × M personas; track cost per render in `generation_jobs`.

### Quality escalation path

Kling Avatar std ($0.0562/s) for volume/testing → OmniHuman ($0.14/s) for winners → Veo 3.1 native-audio ($0.40/s) for hero spots. Same brief drives all three, so upgrading a winning ad is a re-render, not a rebuild.

## 6. Open questions / risks

- **Superscale pricing page is JS-rendered**; tier numbers came from secondary sources (Capterra vs aimojo conflict on generations/mo: 50 vs 100 at Starter). Credit-per-template numbers from our own screenshot are solid.
- **InfiniteTalk on fal is mispriced vs other hosts** ($0.20/s on fal vs ~$0.015–0.03/s on Kie/WaveSpeed per third-party claims — unverified). If >60s continuous talking becomes a need, compare hosts then.
- **Meta Ad Library API doesn't return video files** — the Apify snapshot-scraper step needs a one-time test to confirm video URL extraction still works.
- No strong open-source end-to-end UGC-ad pipeline exists to fork. If automated b-roll and captions return later, use a managed media transformation or rendering service instead of coupling the web app to local media binaries.
- Verification caveat: fal prices in §3 marked **bold** were read verbatim off fal.ai model pages today; unbolded figures came via search results or secondary sources.
