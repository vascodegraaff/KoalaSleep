# Koala Sleep Competitor Intelligence Report

Generated: 2026-06-28 23:23 Asia/Bangkok

## Run Summary

I ran the repo's internal competitor workflow through `internal/content-studio` on `http://localhost:3007`.

- Loaded 71 saved competitors from `internal/content-studio/data/koala-growth.sqlite`.
- Exported the acquisition audit pack through `/api/acquisition`.
- Refreshed the top 20 competitors through `/api/appstore-tracker`; all 20 refreshes succeeded.
- Read the 2026 paid-media benchmark reference at `/Users/vascodegraaff/.codex/skills/ads/references/benchmarks.md`.
- Used the existing creative teardown in `marketing/koala sleep ad concepts/concepts-brief.md` as secondary creative context.

## Data Quality

The App Store competitor read is usable for directional ranking, revenue, download, rating, and positioning work. The paid-ad read is incomplete.

| Area | Status | Detail |
| --- | --- | --- |
| Competitors tracked | Available | 71 competitors in SQLite. |
| App Store Tracker refresh | Partial current | Top 20 refreshed on 2026-06-28; older long-tail rows remain from 2026-06-23 to 2026-06-24. |
| Meta Ad Library snapshots | Blocked | 0 snapshots fetched. `META_ADS_ACCESS_TOKEN` or `META_AD_LIBRARY_ACCESS_TOKEN` is not configured. |
| Instagram/TikTok samples | Blocked for broad pull | Apify token is not configured. One old saved BitePal Instagram sample exists, but it is not enough for market-level conclusions. |
| Koala acquisition data | Sample only | 584 installs and $1,220 spend are marked `sample`; attribution confidence is 15/100 and App Store Connect truth is missing. |
| Spend estimates | Not available | No live ad-library or platform export data exists, so ad spend should not be inferred from App Store revenue estimates. |

Important interpretation: `Saved Meta ads = 0` means "not fetched", not "competitor has no active Meta ads."

## Market Landscape

Koala's relevant field is split across four clusters:

1. Sleep tracking and score apps: Sleep Cycle, ShutEye, RISE, Pillow, SleepWatch.
2. Sleep sound and relaxation apps: BetterSleep, Headspace, Sleep Sounds.
3. Snore recording apps: SnoreLab, Sleep Tracker & Sleep Recorder, AutoSnore, Snore Recorder.
4. Alarm and wake-up apps: Wayk, SuperAlarm.

Adjacent gamified wellness apps such as BitePal and Focus Town are not direct sleep competitors, but they are useful references for retention mechanics, visual language, and short-form creative.

## Top Competitors

| Competitor | Segment | US rank | Rank change | Downloads est. | Revenue est. | Rating | Reviews | Read |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Wayk: Alarm Clock to Wake Up | Mission alarm | 16 | -3 | 100,000 | $200,000 | 4.77 | 15,802 | Strongest current rank in Koala's wake-up flank. |
| BetterSleep: Relax and Sleep | Sleep sounds | 27 | +19 | 90,000 | $500,000 | 4.74 | 390,482 | Strong sound-library incumbent with rising rank. |
| SnoreLab: Record Your Snoring | Snore recording | 60 | +22 | 80,000 | $400,000 | 4.71 | 56,788 | Direct competitor for snore/audio discovery. |
| RISE: Sleep Tracker | Sleep debt coaching | 81 | +5 | 100,000 | $400,000 | 4.71 | 60,451 | Strong coaching/behavior-change positioning. |
| ShutEye: Sleep Tracker, Sound | Sleep tracking | 97 | +1 | 100,000 | $500,000 | 4.77 | 348,173 | Large installed social proof base. |
| Sleep Cycle - Tracker & Sounds | Sleep tracking | 98 | -2 | 200,000 | $700,000 | 4.68 | 25,934 | Legacy tracker with broad recognition. |
| Headspace: Sleep & Meditation | Meditation/sleep | 100 | 0 | 100,000 | $2,000,000 | 4.84 | 974,000 | Premium brand trust competitor, less feature-direct. |
| Pillow: Sleep Tracker | Sleep tracking | n/a | n/a | 50,000 | $200,000 | 4.37 | 95,536 | Legacy tracker, likely wearable/Apple ecosystem angle. |
| SleepWatch - Top Sleep Tracker | Sleep tracking | n/a | n/a | 30,000 | $200,000 | 4.65 | 328,494 | Large review moat despite lower current estimate. |
| SuperAlarm - Loud Alarm Clock | Alarm | n/a | n/a | 40,000 | $40,000 | 4.61 | 3,508 | Wake-up problem competitor with lower monetization. |

## Competitive Reads

### Wayk

Wayk is the most urgent wake-up competitor because it holds the highest current US rank among refreshed competitors. Its likely wedge is compliance: making wake-up harder to ignore. Koala should not copy harsh mission-alarm positioning; the gap is gentler wake reliability plus bedtime consistency.

Koala response:

- Bid and test Apple Ads keywords around `alarm clock`, `wake up alarm`, `smart alarm`, and `sleep tracker alarm`.
- Position against alarm stress: "wake in a window", "gentle morning", and "no punishment mechanic."
- Use product captures of wake-window setup and morning review.

### BetterSleep

BetterSleep is the strongest sleep-sounds incumbent in this set and has meaningful rank momentum. It likely wins on content depth, polished sound-library breadth, and a large review base.

Koala response:

- Avoid competing on library size at launch.
- Make Koala's sound feature instrumental: sleep aid plus tracking plus morning feedback.
- Create custom product page variants for `sleep sounds`, `rain sounds`, `white noise`, and `sleep tracker with sounds`.

### SnoreLab

SnoreLab is a direct feature competitor for audio recording and snore discovery. It has high rank movement and enough estimated revenue to indicate willingness to pay for snore insight.

Koala response:

- Make "what happened last night" the first Meta/TikTok creative family.
- Pair snore/audio discovery with calm interpretation rather than medicalized fear.
- Build an Apple Ads ad group around `snore recorder`, `sleep talk recorder`, `snoring app`, and `record sleep sounds`.

### Sleep Cycle

Sleep Cycle remains a direct legacy reference for sleep-stage tracking, smart alarm, and night audio curiosity. The existing Koala creative brief already identified found-audio/found-footage as a repeatable competitor ad pattern.

Koala response:

- Use Koala's own snoring/talking playback as the scroll-stopper.
- Show local phone-based tracking and morning context, not just an abstract score.
- Avoid trying to out-authority a legacy brand; win with emotional clarity and a friendlier product feel.

### RISE

RISE is the coaching competitor. Its likely value prop is understanding sleep debt and building a behavior loop rather than simply recording a night.

Koala response:

- Keep "tiny bedtime wins" and streaks visible in acquisition creative.
- Use onboarding goal/blocker language in ads and custom product pages.
- Make Koala feel actionable without making users feel graded.

### ShutEye, Pillow, SleepWatch

These are entrenched tracking apps with large review counts. They are proof that the market already buys sleep tracking, but they also create a gap for a simpler, kinder, less clinical product.

Koala response:

- Use "no wearable" and "no shame score" as strong differentiators.
- Emphasize everyday phone setup and morning calm.
- Treat their high review counts as a trust hurdle: Koala needs strong first screenshots, trial proof, and founder/product authenticity.

## Ad Copy And Creative Analysis

Live competitor ad-copy extraction did not run because Meta/TikTok/Google transparency data is not connected. The strongest available creative evidence is the saved Koala brief from 2026-06-24, which analyzed 18 competitor assets and identified repeatable patterns:

| Pattern | Competitor reference | Koala adaptation |
| --- | --- | --- |
| Found-audio curiosity | Sleep Cycle-style night recording ads | Product capture of Koala's snoring/talking playback. |
| Mascot-led self-care | Finch/BitePal-style retention creative | Kappy as a bedtime accountability and comfort device. |
| Confession hook | BitePal-style relatable hook to app reveal | "My sleep app made me feel worse. Koala does not." |
| Fake-interactive demo | App-like tap/gesture ads | Show Start Sleep, wake window, streak, and morning score. |
| Nostalgia/product-object static | Adjacent wellness statics | Turn the Koala habit loop into a simple visual object or carousel. |

Recommended first creative tests:

1. "What Koala heard last night" using real product screen recordings and anonymized/non-sensitive sample audio only.
2. "A sleep score that does not shame you" using UGC-style confession and Koala's gentler result language.
3. "No $300 wearable required" using phone-only setup and morning insight.
4. "Gentle smart alarm" against Wayk/SuperAlarm's harsher wake-up territory.
5. "Keep your Koala streak" using real streak/challenge screens.

## Keyword And Apple Ads Implications

Apple Ads is the highest-intent channel for this product because the category searcher is already in the App Store. Benchmarks show Health category CPT around $1.50 to $3.00, with overall Apple Ads CPA around $3.76. Koala's saved acquisition rows show sample Apple Search Ads CPI of $4.89, but those rows are not measured and should not be used for scaling decisions.

Suggested Apple Ads structure:

| Campaign | Keywords | Landing/App Store angle |
| --- | --- | --- |
| Sleep tracker core | `sleep tracker`, `sleep cycle tracker`, `sleep score`, `sleep monitor` | Gentle score, phone-based tracking, morning context. |
| Snore/audio | `snore recorder`, `sleep talk recorder`, `record snoring`, `sleep sounds recorder` | Audio cards, privacy-safe messaging, no judgment. |
| Sleep sounds | `sleep sounds`, `rain sounds`, `white noise`, `sleep aid` | Sleep aid plus tracking in one flow. |
| Smart alarm | `smart alarm`, `wake up alarm`, `alarm clock`, `sleep cycle alarm` | Wake window, gentle alarm, morning review. |
| Competitor conquest | `sleep cycle`, `pillow sleep`, `snorelab`, `better sleep`, `shuteye` | Only if bids are efficient; avoid misleading ad text. |

Custom product pages should map to these intent clusters instead of sending all traffic to one generic listing.

## Spend And Benchmarks

The current acquisition dashboard contains only sample spend:

- Meta Ads: 130 sample installs, $765 sample spend, $5.88 sample CPI.
- Apple Search Ads: 93 sample installs, $455 sample spend, $4.89 sample CPI.
- Organic/social rows: sample only.
- Attribution confidence: 15/100.
- App Store Connect truth installs: 0.

Do not scale budgets from these rows. The first scale gate is importing measured App Store Connect, Apple Search Ads, Meta, and attribution data.

Benchmark context:

- Apple Ads overall average CPA benchmark: $3.76.
- Apple Ads Health CPT benchmark: $1.50 to $3.00.
- Meta benchmark CPC range is low, but app CPI depends heavily on creative hold rate, store page conversion, and attribution setup.
- TikTok CPMs are cheaper than Meta in benchmarks, but creative lifespan is short, so Koala needs high-volume native creative before making TikTok a core paid channel.

## Strategic Recommendations

1. Treat Wayk, BetterSleep, SnoreLab, Sleep Cycle, RISE, ShutEye, Pillow, and SleepWatch as the core competitor set for the next run.
2. Connect Meta Ad Library credentials and fetch snapshots for the core set before calling ad-copy conclusions complete.
3. Launch Apple Ads around four clean intents: sleep tracking, snore/audio, sleep sounds, and smart alarm.
4. Use the "kind sleep score" as the main positioning gap. It is clearer than competing on raw tracking accuracy or sound-library size.
5. Build first creative from product-native proof: audio cards, wake window, morning score, streak/challenge screens.
6. Avoid hard health claims and avoid implying medical diagnosis. Keep snore/audio messaging observational and calm.
7. Add product-page/source attribution before paid scale. Current dashboard confidence is too low for reliable channel allocation.

## Blockers Before A Complete Paid-Ad Intelligence Run

- Set `META_ADS_ACCESS_TOKEN` or `META_AD_LIBRARY_ACCESS_TOKEN`.
- Set `APIFY_TOKEN` or `APIFY_API_TOKEN` for Instagram/TikTok samples.
- Import App Store Connect installs and product-page/source reports.
- Import Apple Search Ads campaign, ad group, keyword, and search-term reports.
- Import Meta delivery data if campaigns are live.
- Re-run `/ads competitor` after ad snapshots exist.
