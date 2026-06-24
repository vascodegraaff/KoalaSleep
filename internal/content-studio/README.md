# Koala Content Studio

Next.js internal tool for saving short-form content references, tracking competitor App Store momentum, and turning external references into Koala-ready growth briefs.

## Run

```sh
cd internal/content-studio
npm install
npm run dev
```

Open `http://127.0.0.1:3000`.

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
