# Koala Content Studio

Next.js internal tool for saving short-form content references, tracking competitor App Store momentum, and turning external references into Koala-ready growth briefs.

## Run

```sh
cd internal/content-studio
npm install
npm run dev
```

Open `http://localhost:3000` — the studio home links every active tool, including the App Flow Library at `/flows`.

## App Flow Library

Complete boards found under the repository's `design/` directory are stored in
the existing Cloudflare R2 media bucket and streamed through authenticated
Koala Studio routes. This keeps large, self-contained HTML boards out of the
Worker bundle while preserving their zoom, scrolling, navigation arrows, and
Copy-to-Figma controls.

Refresh the production library after adding or rebuilding flows:

```sh
npm run flows:sync
```

To inspect the generated catalog without uploading:

```sh
npm run flows:catalog
```

## Ad Studio

Open `http://localhost:3000/ads`.

End-to-end AI UGC ad generation on fal.ai (research + architecture:
`internal/growth-wiki/ai-ugc-ad-pipeline.md`). The flow:

1. **Personas** — create 2–5 recurring Koala creators. A canonical portrait is
   generated once (Seedream v4, ~$0.03) and anchors identity across every ad;
   the reference pack re-styles that portrait into new scenes/outfits for
   variety without losing the face.
2. **Briefs** — paste/upload a competitor ad video. Gemini analyzes the video
   directly and produces the hook, transcript, timed structure, and a
   first-draft Koala adaptation as an editable brief.
3. **Generate** — one job = TTS (MiniMax/ElevenLabs) → optional scene frame
   (Seedream edit) → talking-head video (Kling AI Avatar v2 `$0.056/s`, or
   OmniHuman `$0.14/s` for winners). The avatar provider's video is saved
   directly in the Renders panel with per-stage cost tracking. A typical 30s
   ad lands around `$1.50–2.50`. B-roll compositing is intentionally disabled.

Environment:

```sh
FAL_KEY=...            # fal.ai API key (required for any generation)
OPENAI_API_KEY=...     # OpenAI key (required for the Studio Agent)
GEMINI_API_KEY=...     # Gemini key (required for direct competitor-video analysis)
GEMINI_MODEL=gemini-2.5-flash # optional analysis model override
AD_STUDIO_MEDIA_ROOT=  # optional; defaults to data/ad-studio/
```

Every fal endpoint can be swapped via env (`AD_STUDIO_PORTRAIT_MODEL`,
`AD_STUDIO_EDIT_MODEL`, `AD_STUDIO_TTS_MINIMAX_MODEL`,
`AD_STUDIO_TTS_ELEVENLABS_MODEL`, `AD_STUDIO_AVATAR_MODEL`,
`AD_STUDIO_AVATAR_QUALITY_MODEL`, `AD_STUDIO_BROLL_MODEL`) — see
`lib/ad-models.js` for defaults and pricing. Generated media is stored under
`data/ad-studio/` (gitignored) and served through `/api/media/...`.

## Competitor Tracker

The Competitors workspace starts with the sleep and alarm apps in Koala's niche. Paste an App Store Tracker app URL or numeric App Store ID, then refresh stats from App Store Tracker's app-detail endpoints.

Competitors are persisted to SQLite through `/api/competitors`. The default database is:

```sh
internal/content-studio/data/koala-growth.sqlite
```

Set `KOALA_SQLITE_PATH=/absolute/path/to/koala-growth.sqlite` to store it somewhere else. The app still mirrors competitor data into browser localStorage as a backup and will merge older browser-saved records into SQLite on load.

Tracked data:

- Current market rank, rank change, revenue estimate, download estimate, rating, reviews, top country rankings, screenshots, and App Store metadata.
- Manual campaign-read fields for paid ads, organic social, UGC/creators, evidence URLs, positioning notes, and Koala opportunities.
- Meta Ad Library snapshots for active ads, page names, platforms, hooks, and snapshot URLs.
- Apify-powered Instagram and TikTok profile samples for post counts, format mix, top hashtags, hooks, and source URLs.
- Source discovery through `/api/source-discovery`, which searches for likely Instagram, TikTok, and Facebook sources by app/developer name before fetching social samples.
- JSON, CSV, and Markdown brief export.

Optional campaign intelligence environment:

```sh
META_ADS_ACCESS_TOKEN=your_meta_access_token
META_AD_LIBRARY_ACCESS_TOKEN=your_meta_access_token
META_GRAPH_VERSION=v25.0

APIFY_TOKEN=apify_api_...
APIFY_API_TOKEN=apify_api_...
APIFY_INSTAGRAM_ACTOR_ID=apify/instagram-scraper
APIFY_TIKTOK_ACTOR_ID=clockworks/tiktok-scraper
```

Only one Meta token variable and one Apify token variable are needed. The per-app editor can override the default Apify actor IDs and actor input JSON because Instagram and TikTok actors use different schemas.

## Metadata Extraction

The app posts pasted links to `/api/video-metadata`.

- TikTok uses the public TikTok oEmbed endpoint.
- Instagram can use Meta oEmbed when `INSTAGRAM_OEMBED_TOKEN` is set.
- All URLs fall back to server-side Open Graph and Twitter card metadata parsing.

Optional environment:

```sh
INSTAGRAM_OEMBED_TOKEN=your_meta_access_token
META_GRAPH_VERSION=v23.0
```

Without Instagram credentials, public Instagram pages may still return limited Open Graph metadata, but some links will require manual fields because Instagram often restricts unauthenticated access.
