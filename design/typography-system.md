# KoalaSleep unified typography system

Status: **Implemented.** Bricolage Grotesque is the display family and Work Sans
is the UI family.

This document defines where each family is allowed to appear and the production
API that enforces the system.

## Current-state audit

Every explicit SwiftUI font call is now routed through `KoalaTypography`.
The app bundle registers only three static files:

- Bricolage Grotesque ExtraBold at weight 780.
- Work Sans body at weight 500.
- Work Sans emphasis at weight 700.

Native navigation, tab, and segmented-control labels receive the same Work Sans
system through UIKit appearance. Unstyled SwiftUI controls inherit Work Sans
from the app root. SF Symbols remain system-rendered artwork and do not
introduce a third text family.

## The two-family rule

### Family A — Bricolage Grotesque

Use Bricolage only for expressive identity and major hierarchy:

- Brand wordmark and Kobi/Koala identity moments.
- Onboarding chapter promises and transformation statements.
- Top-level screen titles when the title is part of the visual composition.
- Major sheet titles such as “Sleep rhythm”.
- Achievement, streak, and challenge celebration headlines.
- Empty-state or milestone headlines.

Do not use Bricolage for:

- Paragraphs or explanatory copy.
- Buttons, tabs, form fields, option rows, settings, or navigation labels.
- Chart labels, dates, times, XP labels, alarm configuration, or legal copy.
- Text below 28 points.
- More than two lines at once.

### Family B — Work Sans

The selected secondary family owns everything users read, scan, compare, or
operate:

- Questions, answers, form labels, option rows, and buttons.
- Card and section titles below 28 points.
- Body copy, supporting copy, captions, and metadata.
- Navigation, tabs, settings, paywalls, alarms, missions, and safety messaging.
- Statistics, league tables, chart axes, dates, times, XP, scores, and streak
  details.

Numbers stay in the secondary family. Use tabular figures through
`.monospacedDigit()` where values must align; do not introduce a third family.

## Semantic text roles

| Token | Family | Size / weight | Intended use |
| --- | --- | --- | --- |
| `displayHero` | Bricolage | 40–44 ExtraBold | Onboarding promise, major transformation |
| `displayTitle` | Bricolage | 32–36 ExtraBold | Branded screen or achievement title |
| `displaySheet` | Bricolage | 28–32 ExtraBold | Streak/challenge sheet title |
| `sectionTitle` | Work Sans | 20–22 / 700 | Card groups and content sections |
| `cardTitle` | Work Sans | 16–18 / 700 | Home, profile, alarm, stats cards |
| `question` | Work Sans | 20 / 700 | Onboarding conversational questions |
| `body` | Work Sans | 17 / 500 | Primary reading copy |
| `bodyEmphasis` | Work Sans | 17 / 700 | Inline emphasis and important summaries |
| `supporting` | Work Sans | 15 / 500 | Secondary explanations |
| `control` | Work Sans | 16–17 / 700 | Buttons, rows, picker values, tabs |
| `label` | Work Sans | 11–13 / 700 | Eyebrows, badges, categories |
| `caption` | Work Sans | 11–13 / 500 | Timestamps, footnotes, chart labels |
| `metricLarge` | Work Sans | 36–64 / 700 | Sleep time, scores, countdowns |
| `metricCompact` | Work Sans | 20–28 / 700 | XP, streak days, durations |
| `metricLabel` | Work Sans | 11–13 / 500 | Units and metric descriptions |

Weight discipline:

- Regular is the default reading weight.
- Medium is for compact metadata and metric units.
- SemiBold is the highest normal UI weight.
- Bold is reserved for rare urgency or state changes.
- Heavy/Black belongs only to Bricolage display moments.

## Surface mapping

### Onboarding

- Bricolage: chapter promises, pattern explainer headline, plan reveal, success
  and milestone headlines.
- Secondary: Kobi questions, answer choices, progress labels, explanation cards,
  CTA buttons, trust and legal copy.

### Home and sleep tracking

- Bricolage: the Kobi wordmark and rare branded empty/milestone state.
- Secondary: “Tonight”, “Last night”, alarm rows, tracking actions, body copy,
  time and duration metrics.

### Statistics

- Bricolage: screen-level insight headline only.
- Secondary: every chart label, metric, date, tooltip, legend, and insight body.

### Alarms and wake-up missions

- Bricolage: mission result or major state headline.
- Secondary: alarm time, quest instructions, controls, countdowns, validation,
  safety, and recovery text.

### Progression, streaks, leagues, and achievements

- Bricolage: celebration title, streak-sheet title, badge/challenge hero.
- Secondary: XP, ranks, table rows, requirements, dates, progress, and CTAs.

### Profile, account, settings, and paywalls

- Bricolage: Profile or paywall hero title when visually prominent.
- Secondary: identity details, settings rows, pricing, feature lists, restore,
  account, privacy, and legal text.

## SwiftUI implementation shape

The final migration should expose semantic tokens instead of font construction:

```swift
enum KoalaTextStyle {
    case displayHero
    case displayTitle
    case displaySheet
    case sectionTitle
    case cardTitle
    case question
    case body
    case bodyEmphasis
    case supporting
    case control
    case label
    case caption
    case metricLarge
    case metricCompact
    case metricLabel
}

extension View {
    func koalaTextStyle(_ style: KoalaTextStyle) -> some View {
        modifier(KoalaTextStyleModifier(style: style))
    }
}
```

Call sites should ask for a role, not choose a family, point size, design, and
weight independently.

Narrow exceptions remain acceptable for:

- SF Symbols and icon sizing.
- Fully decorative single-character artwork.
- Tabular metrics using the selected secondary family plus
  `.monospacedDigit()`.
- UIKit surfaces that must receive an equivalent `UIFont`.

## Enforcement

`scripts/check_koala_typography.sh` rejects direct system/custom text fonts,
rounded font designs, legacy family names, and any bundled font outside the
three selected static files.
