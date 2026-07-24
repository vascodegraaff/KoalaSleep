# Metrics And Scaling

The goal is not to create viral content. The goal is to create a repeatable distribution system that drives downloads, activation, retention, and eventually revenue.

## Funnel

Track the full path:

```text
Video view -> profile visit -> link click/App Store search -> product page view -> download -> onboarding complete -> first sleep session -> morning review -> day 2 return
```

Until attribution exists, use directional measurement:

- Daily downloads.
- App Store product page views.
- App Store search terms.
- Link clicks from bio.
- TestFlight joins.
- Comment intent.
- Manual "where did you hear about us?" survey if possible.

Keep source-of-truth exports in App Store Connect, Apple Search Ads, Meta Ads,
and any attribution tool until a measured internal acquisition workflow exists.
Label any manual working rows as measured, blended, inferred, manual, or sample
so paid/organic reads stay honest.

## Activation Definition

A download is not enough.

Koala activation should be:

```text
User completes onboarding, sets a sleep plan, and starts first sleep session.
```

Secondary activation:

```text
User completes first morning review.
```

Retention to watch:

- Day 1 return.
- Day 2 return.
- Day 7 retention.
- First-week sleep sessions started.
- First-week habit completions.

## Content Tracking Sheet

Create one row per post.

Columns:

- Date.
- Platform.
- Account.
- Post URL.
- Format.
- Pillar.
- ICP.
- Hook.
- Length.
- CTA type.
- Caption.
- Pinned comment.
- Audio/trend.
- Posted manually? yes/no.
- Views at 2h.
- Views at 24h.
- Views at 72h.
- Likes at 24h.
- Comments at 24h.
- Shares at 24h.
- Saves at 24h.
- Profile visits.
- Link clicks.
- Downloads that day.
- App intent comments.
- Notes.
- Repeat? yes/no.

## Post Score

Score posts from 0-10 after 72 hours.

Views:

- 0 points: under 500.
- 1 point: 500-999.
- 2 points: 1k-9.9k.
- 3 points: 10k-99k.
- 4 points: 100k+.

Intent:

- 0 points: no relevant comments.
- 1 point: comments are relevant but low intent.
- 2 points: people ask about the app or problem.
- 3 points: people ask for link, app name, beta, or say they need it.

Conversion:

- 0 points: no visible traffic/download lift.
- 1 point: profile visits or link clicks.
- 2 points: directional download/TestFlight lift.
- 3 points: clear download/TestFlight lift.

Decision:

- 0-3: discard or heavily rework.
- 4-6: iterate once.
- 7-8: repeat the format.
- 9-10: make 5-10 variants.

## Winning Format Definition

A winning format is repeatable, not just viral once.

Minimum threshold:

- At least 3 posts in the same format.
- Each reaches 1k+ views or outperforms account baseline.
- Comments come from likely Koala users.
- At least one conversion signal appears.
- The format can produce 10 variants without becoming spammy.

Strong winner:

- One 100k+ video or multiple 10k+ videos.
- Viewers ask what app it is.
- The format creates profile visits and link clicks.
- Downloads rise on post days.

## Weekly Review

Every Monday:

1. Rank posts by post score.
2. Identify top 3 hooks.
3. Identify top 3 formats.
4. Identify top 3 conversion comments.
5. Pick 5 formats to repeat or vary.
6. Kill formats that produced views without relevant intent.
7. Pick 1-2 trend adaptations for the week.

## Scaling Gates

Do not scale before these are true:

- 30 days of consistent posting.
- One 100k+ video or several 10k+ videos.
- 2-3 formats with repeatable performance.
- Real download or beta-signup lift from content.
- First 10 posts per account were posted manually.
- Account baseline is reliably above low-view jail.

If these are not true, stay in content testing.

## Scaling Phases

### Phase 0: Manual Proof

Timing: days 1-30.

- 2 accounts.
- 1 post per day per account after warmup.
- Manual posting.
- No scheduling tool yet.

Goal:

- Find repeatable formats.

### Phase 1: Increase Main Account Volume

Timing: after one account has traction.

- Move from 1 post/day to 2-3 posts/day.
- Space posts by 3-4 hours.
- Keep 70-80% proven formats.
- Add 1-2 trend posts per week.

Goal:

- Test whether volume scales without harming quality.

### Phase 2: Add Second Account On Winning Platform

Timing: after 30-45 days and proven formats.

- Create a second account on the strongest platform.
- Full 7-day warmup.
- First 10 posts manually from mobile app.
- Recreate winning formats with altered metadata, visuals, captions, or angles.

Goal:

- Multiply reach without duplicating the exact same post.

### Phase 3: Cross-Platform Expansion

Timing: after 60+ days or earlier only if platform fit is obvious.

- Repost winners to YouTube Shorts, Instagram, TikTok, X, Pinterest, Facebook, or LinkedIn where relevant.
- Adjust captions and metadata per platform.
- Track each platform separately.

Goal:

- Find the best platform for Koala, not just the platform the team prefers.

### Phase 4: Tool-Assisted Scaling

Use Post Bridge or any scheduler only after there is something worth scaling.

Rules:

- Do not use automation on cold accounts.
- Do not use automation for the first 10 posts on a new account.
- Do not use automation on accounts stuck under 500 views per video.
- Do not post the exact same video repeatedly on the same platform.
- Use scheduling to save upload time, not to lower creative quality.

## ASO And Conversion

Organic content leaks value if the app page is unclear.

App Store page should reinforce the same message as the videos:

- A kinder way to track sleep.
- Gentle sleep score.
- Tiny wind-down habits.
- Phone-only, no wearable needed.
- Raw audio is never saved.

Test screenshot headline variants:

- "Your sleep score should feel kinder."
- "One tiny bedtime goal tonight."
- "Track sleep without the shame."
- "Private sleep tracking, no raw audio saved."
- "A koala coach for messy bedtimes."

## Analytics Backlog

Before paid ads or serious influencer spend, instrument:

- `onboarding_started`
- `onboarding_completed`
- `sleep_goal_selected`
- `blocker_selected`
- `notification_permission_result`
- `microphone_permission_result`
- `first_sleep_started`
- `first_sleep_completed`
- `morning_review_completed`
- `habit_completed`
- `stats_viewed`
- `app_store_source` or attribution equivalent
- `paywall_viewed` later
- `trial_started` later
- `subscription_started` later

Keep analytics privacy-safe. Do not upload raw audio or sensitive sleep notes.
