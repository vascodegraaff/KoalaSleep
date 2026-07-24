# KoalaSleep Premium Onboarding Implementation Plan

Date: 2026-07-23  
Source specification: [Onboarding flow map and premium experience specification](onboarding-flow-map-and-premium-spec-2026-07-23.md)  
Full inventory: **55 custom surfaces**  
Default Apple or Google path: **54 surfaces** when the optional invite is skipped  
Purchase funnel: **39 onboarding screens + 3 paywall screens**

## Outcome

Build the new flow in an order that keeps engineering moving while bespoke graphics and animations are produced separately.

The first implementation wave uses:

- existing Kobi raster assets;
- existing achievement artwork;
- SF Symbols;
- SwiftUI shapes, charts, gradients, matched geometry, particles, haptics, and transitions;
- the existing safe Object Hunt preview;
- the existing paywall and StoreKit infrastructure;
- the onboarding explainer components already present in `Koala/Views/Onboarding/`.

Custom art should upgrade the high-emotion moments after the screen architecture, state handling, analytics, accessibility, and data flow work.

---

# 1. Current implementation truth

## Live onboarding

`OnboardingView.swift` currently routes **22 onboarding steps**:

1. Promise
2. Pain hook
3. Morning reality
4. Emotional cost
5. Reframe
6. Roadmap
7. Meet
8. Goal
9. Blockers
10. Attribution
11. Schedule
12. Sleep tracking
13. Object Hunt introduction
14. Object Hunt preview
15. Sleep aid
16. Commitment style
17. Hold-to-commit
18. Commitment confirmation
19. Permissions
20. Build plan
21. Plan reveal
22. Ready

The new flow should not be implemented by adding another 35 cases to the existing monolithic switch. Introduce chapter-aware routing and individual screen modules first.

## Already-built but disconnected components

These views exist but are not currently referenced outside their own source files:

| Existing component | Proposed use |
|---|---|
| `OnboardingSleepPatternExplainer` | Screen 7 — Sleep-pattern explainer |
| `PersonalizedTransformationView` | Screen 8 — Transformation direction |
| `OnboardingTwentyOneDayJourney` | Screens 9 and 30 — roadmap and 21-day milestones |
| `OnboardingProgressLoopExplainer` | Screen 25 — Progress loop |
| `OnboardingXPLevelsExplainer` | Screen 26 — XP and levels |
| `OnboardingRecoveryHeartsExplainer` | Screens 27 or 31 — supportive Koala/recovery behavior |
| `OnboardingSleepStreakExplainer` | Screen 28 — Streaks and recovery |
| `OnboardingBadgesChallengesExplainer` | Screen 29 — Badges and first challenge |
| `VerifiedSocialProofView` | Screen 32 — Verified social proof |
| `PersonalizedPlanStoryView` | Screen 33 — Personalized summary |
| `OnboardingGoalPlanView` | Screen 38 — Three-phase plan reveal |

These are the fastest premium screens to connect because the compositions and code motion already exist.

## Account gap

`AccountView` is currently a local Profile/settings surface. It does not create or authenticate a user account.

A production account chapter requires:

- Sign in with Apple;
- Continue with Google;
- stable server user IDs;
- token/session lifecycle;
- account deletion;
- entitlement restore/linking;
- profile identity storage;
- sync conflict rules;
- privacy controls;
- migration of the anonymous onboarding plan into the account.

## Leaderboard gap

`LeagueView` currently creates standings from a hard-coded local competitor array. It is a polished prototype, not a cross-user leaderboard.

A production league requires:

- server-computed weekly Rest XP;
- idempotent XP events;
- a weekly reset boundary;
- promotion and demotion rules;
- eligible-user matchmaking;
- display-name moderation;
- avatar allowlisting;
- opt-in and opt-out;
- privacy enforcement;
- anti-cheat and rate limits;
- account deletion propagation;
- reporting/blocking rules if user-generated identity or friend invites are supported.

---

# 2. Flow inventory

## Purchase journey: Screens 1–42

- Screens 1–39: onboarding
- Screens 40–42: Koala Plus value bridge, trial timeline, and checkout

## Account and community: Screens 43–55

| # | Screen | Condition |
|---:|---|---|
| 43 | Purchase success | After StoreKit confirms entitlement |
| 44 | Account value and sync | Always after purchase |
| 45 | Sign in with Apple or Google | Always |
| 46 | Create profile identity | New accounts |
| 47 | Privacy and leaderboard identity | Before any league data is published |
| 48 | Meet weekly leagues | Always, but user may decline |
| 49 | Rest XP and ranking | Before opt-in |
| 50 | First league preview | Only with server-backed eligible data |
| 51 | Join or stay private | Explicit consent |
| 52 | League joined | Join path only |
| 53 | Invite friends | Optional and skippable |
| 54 | Notifications | Only if permission is still undetermined |
| 55 | First Home | Always |

Apple and Google use the same custom-screen sequence. Declining the optional invite skips Screen 53, creating the expected 54-surface path.

---

# 3. First build wave: no new graphics required

These screens can be implemented with existing assets and code-generated motion. “No new graphics” means no bespoke user-supplied illustration is needed to build and validate the production layout.

## Wave 1A — Wire existing premium components

Implementation status: **Screen 7 is now wired into the live onboarding route and snapshot flow.** The remaining rows are queued in the order below.

Build these first:

| Order | Screen | Existing starting point | Work |
|---:|---:|---|---|
| 1 | 7 | `OnboardingSleepPatternExplainer` | Connect screen routing, replay, reduced-motion state, and analytics. |
| 2 | 8 | `PersonalizedTransformationView` | Feed the selected pain point and desired outcome into the composition. |
| 3 | 9 | `OnboardingTwentyOneDayJourney` | Configure Reset, Stabilize, and Keep It Going as the roadmap variant. |
| 4 | 25 | `OnboardingProgressLoopExplainer` | Connect the real action/feedback/progress examples. |
| 5 | 26 | `OnboardingXPLevelsExplainer` | Start from the real 10 XP earned on Screen 23. |
| 6 | 27 | `OnboardingRecoveryHeartsExplainer` | Remove any unimplemented pet-health claims; retain supportive reactions only. |
| 7 | 28 | `OnboardingSleepStreakExplainer` | Explain returning after a miss without promising a freeze mechanic. |
| 8 | 29 | `OnboardingBadgesChallengesExplainer` | Show the earned Object Hunt badge plus one real next challenge. |
| 9 | 30 | `OnboardingTwentyOneDayJourney` | Configure the milestone-map variant. |
| 10 | 31 | `OnboardingRecoveryHeartsExplainer` | Configure the difficult-night return variant. |
| 11 | 32 | `VerifiedSocialProofView` | Wire an approved evidence provider; keep hidden when evidence is absent. |
| 12 | 33 | `PersonalizedPlanStoryView` | Feed exact onboarding selections into the summary. |
| 13 | 38 | `OnboardingGoalPlanView` | Feed the real schedule, habit, sound, and quest. |

## Wave 1B — Split and improve existing input screens

These use controls, SF Symbols, current Kobi art, and code-generated diagrams:

| Screens | Work |
|---|---|
| 3–4 | Refactor the current pain and morning questions into separate, single-job screens. |
| 12–15 | Goal, blockers, routine style, and sleep-window input. |
| 16–17 | Split tracking value from microphone trust/permission. |
| 18 | Move attribution later and make it optional. |
| 19 | Build the before/after Object Hunt timeline with SwiftUI. |
| 20 | Reuse current object targets for the object picker. |
| 21 | Add the camera data-flow disclosure and point-of-use permission request. |
| 22 | Reuse and harden the safe Object Hunt preview. |
| 35 | Reuse the existing hold interaction with an accessible tap-and-confirm alternative. |
| 39 | Build the tonight-ready vertical timeline from real choices. |
| 41 | Build the trial timeline from StoreKit dates and price. |

## Wave 1C — Account and league UI that needs no bespoke art

The layouts can start immediately, but they cannot ship until the account/league APIs exist:

| Screens | Work |
|---|---|
| 44 | Code-generated phone/account/sync explanation. |
| 45 | Native Sign in with Apple plus branded Continue with Google. |
| 46 | Display-name and avatar UI using the existing Kobi image as a development placeholder. |
| 47 | Public-versus-private data disclosure and controls. |
| 49 | Rest XP sources, weekly reset, rank, and promotion rules. |
| 50 | Adapt the existing league view to a server response model. |
| 51 | Explicit league opt-in or stay-private choice. |
| 53 | Native share-sheet invite. |
| 54 | Notification pre-permission education and system request. |
| 55 | Reuse the live Home components and populate the first-night state. |

## Wave 1D — Navigation and state foundation

Complete before merging new screens into one path:

- Replace the single `OnboardingStep` switch with stable screen IDs and chapter metadata.
- Support conditional branches without changing analytics IDs.
- Persist non-sensitive answers locally after every screen.
- Restore the exact screen after interruption.
- Prevent forward navigation during side effects.
- Allow safe back navigation without repeating rewards or permission prompts.
- Use one central onboarding context rather than 20 independent `@State` values.
- Add `Reduce Motion`, Dynamic Type, VoiceOver, and keyboard-safe layouts from the start.
- Track viewed, completed, skipped, denied, failed, purchased, authenticated, and league-opt-in events.

---

# 4. First Object Hunt reward: Screen 23

## Product behavior

Trigger only after the first safe-preview photo is successfully matched.

1. The Object Hunt matcher returns success.
2. Persist the successful preview result.
3. Attempt to grant achievement ID `first_object_found`.
4. If the achievement was newly granted, append one XP ledger event for **10 Rest XP**.
5. Present Screen 23 using the persisted reward result.
6. Animate the photographed object into the achievement badge.
7. Animate `+10 Rest XP` into the real XP meter.
8. Continue to Screen 24.

## Idempotency

The achievement and XP event must be exactly-once:

- Back navigation must not award it again.
- Relaunching onboarding must not award it again.
- Retrying a failed upload must not award it twice.
- Account migration must preserve the anonymous grant ID.
- Server reconciliation must deduplicate by a stable event key such as `onboarding:first_object_found:v1`.

## Screen content

- Eyebrow: `FIRST ACHIEVEMENT`
- Headline: `You found your first object`
- Achievement: `First Object Found`
- Reward: `+10 Rest XP`
- Support: `That same real-world action will help you finish tomorrow’s wake quest.`
- CTA: `See what XP unlocks`

## Current graphic dependency

Engineering can build Screen 23 using an existing achievement badge as a temporary development asset.

Final polish requires one new badge:

- Asset name: `Achievement-first-object-found`
- Motif: the user-selected object framed by a camera-focus corner and a small dawn sparkle
- Deliverables: vector source plus transparent 1×/2×/3× raster fallback
- States: locked, reveal, earned

---

# 5. Screens that require graphics or animations from the user

The goal is not to request a unique video for every page. One reusable Kobi state machine plus a small number of scene and badge assets can cover the high-value surfaces.

## A. Master Kobi motion asset

Create one transparent Rive artboard with these named states:

- `idle_breathe`
- `listen`
- `empathize`
- `point_path`
- `approve`
- `name_react`
- `sleep`
- `wake`
- `celebrate_small`
- `celebrate_big`
- `soften`
- `assemble_plan`
- `purchase_unlock`
- `league_join`

Inputs:

- `mood`: calm, tired, hopeful, proud, supportive
- `direction`: left, center, right
- `celebrate`: trigger
- `reduce_motion`: boolean

Every state needs a still fallback at its most readable frame.

## B. Screen-specific animation and graphic list

The competitor image is a hierarchy and pacing reference, not artwork to copy.

| Screen | Required user deliverable | Competitor example | Motion specification |
|---:|---|---|---|
| 1 | Night-to-dawn Kobi hero scene | <img src="../bitepal-flow/screens/bitepal_000.jpg" width="130" alt="BitePal splash animation reference"><br>**BitePal — Splash** | 1.2–1.8 s one-shot. Moonlight warms, Kobi wakes, final frame holds. |
| 2 | Outcome-promise hero composition | <img src="../bitepal-flow/screens/bitepal_001.jpg" width="130" alt="BitePal outcome promise reference"><br>**BitePal — Outcome landing** | Kobi turns toward the 21-day path; two or three background elements drift once, then settle. |
| 5 | Layered desired-morning scene | <img src="../app-flow/wayk-2026-07-18/screens/morning-person.png" width="130" alt="Wayk desired morning reference"><br>**Wayk — Morning identity** | Separate energy, calm, time, and focus layers so code can brighten the chosen outcomes. |
| 6 | Old-loop-to-new-loop illustration | <img src="../app-flow/wayk-2026-07-18/screens/biology-not-laziness.png" width="130" alt="Wayk reframe reference"><br>**Wayk — Reframe** | Kobi interrupts a circular snooze loop and reorganizes it into three forward steps. |
| 10 | Kobi partner-role sequence | <img src="../bitepal-flow/screens/bitepal_010.jpg" width="130" alt="BitePal meet pet reference"><br>**BitePal — Meet pet** | Listen → guide → celebrate → soften. Four named states in the master Rive file. |
| 11 | Naming reaction | <img src="../bitepal-flow/screens/bitepal_012.jpg" width="130" alt="BitePal name pet reference"><br>**BitePal — Name pet** | One short `name_react` trigger with blink, look-up, and small happy response. |
| 23 | `First Object Found` badge | <img src="../app-flow/wayk-2026-07-18/screens/wake-speed-score.png" width="130" alt="Wayk wake result reward reference"><br>**Wayk — Wake result** | Locked, reveal, and earned states. Badge reveal lasts 700–1,000 ms; code handles XP flight. |
| 24 | Five wind-down environments | <img src="../app-flow/wayk-2026-07-18/screens/alarm-sound-picker.png" width="130" alt="Wayk sound picker reference"><br>**Wayk — Sound picker** | Rain, brown noise, forest, ocean, and quiet. Layered stills or subtle seamless loops. |
| 34 | Three accountability poses | <img src="../bitepal-flow/screens/bitepal_083.jpg" width="130" alt="BitePal mascot reaction reference"><br>**BitePal — Pet reaction** | Gentle, steady, celebratory. Use master Kobi states if they read distinctly. |
| 36 | Commitment celebration | <img src="../app-flow/wayk-2026-07-18/screens/commitment-confirmed.png" width="130" alt="Wayk commitment confirmation reference"><br>**Wayk — Commitment confirmed** | Short `celebrate_small` state; 1.2–1.8 s; avoid full-screen confetti. |
| 37 | Kobi plan-assembly scene | <img src="../bitepal-flow/screens/bitepal_041.jpg" width="130" alt="BitePal plan generation reference"><br>**BitePal — Plan generation** | Kobi at a small table/constellation desk. Code moves data chips; Rive supplies the character loop. |
| 40 | Premium night value-bridge scene | <img src="../app-flow/wayk-2026-07-18/screens/trial-intro.png" width="130" alt="Wayk trial introduction reference"><br>**Wayk — Trial introduction** | The Screen 39 plan card visually docks into a richer night environment. |
| 42 | Checkout hero state | <img src="../app-flow/wayk-2026-07-18/screens/annual-trial-paywall.png" width="130" alt="Wayk annual trial paywall reference"><br>**Wayk — Paywall** | Premium Kobi/plan composition that supports price hierarchy rather than competing with it. |
| 43 | Purchase-success unlock | <img src="../app-flow/wayk-2026-07-18/screens/purchase-success.png" width="130" alt="Wayk purchase success reference"><br>**Wayk — Purchase success** | `purchase_unlock` one-shot. Locked plan opens, Kobi celebrates, final state is calm. |
| 46 | Public profile avatar set | <img src="../app-flow/wayk-2026-07-18/screens/group-avatar-picker.png" width="130" alt="Wayk avatar picker reference"><br>**Wayk — Avatar picker** | At least six approved non-user-upload avatars or Kobi variants, each readable at 40–64 pt. |
| 48 | League identity kit | <img src="../app-flow/wayk-2026-07-18/screens/groups.png" width="130" alt="Wayk groups identity reference"><br>**Wayk — Groups introduction** | Four tier badges: Seedling, Sprout, Canopy, Moonlight, plus one grove background. |
| 52 | League-joined reward | <img src="../app-flow/wayk-2026-07-18/screens/group-detail.png" width="130" alt="Wayk group detail reference"><br>**Wayk — Joined group** | `league_join` state plus tier-badge landing. Code handles restrained particles. |

## C. Assets engineering can animate without additional motion files

The user only needs to provide layered static source art for:

- Screen 5 desired-morning scene;
- Screen 6 loop transformation;
- Screen 24 sound environments;
- Screen 40 premium night scene;
- Screen 46 avatar set;
- Screen 48 league tier kit.

SwiftUI can handle opacity, position, path drawing, parallax, particles, matched geometry, blur, and reduced-motion fallbacks.

## D. Delivery contract

For every Rive artboard:

- predictable named inputs and states;
- no auto-playing infinite celebration;
- transparent background unless the scene requires a full bleed;
- first meaningful frame within 100 ms;
- one-shot animations end in a stable hold frame;
- loops have no visible seam;
- safe-area-independent composition;
- no text baked into animation files;
- reduced-motion still or state;
- source file and exported runtime file checked into the project.

For every static illustration:

- vector source preferred;
- transparent PNG fallback where needed;
- separate foreground, character, effect, and background layers;
- no baked-in copy;
- wide enough for current large iPhones and crop-safe for smaller screens.

---

# 6. Backend implementation plan

## Account foundation

Define before connecting Screens 43–47:

1. Authentication provider and environments.
2. Anonymous onboarding user/session identifier.
3. Apple subject-to-user mapping.
4. Google subject-to-user mapping and iOS OAuth client configuration.
5. Provider-account linking rules when Apple and Google resolve to the same verified person.
6. Account and profile schema.
7. Anonymous-to-account migration transaction.
8. Subscription entitlement linking and restoration.
9. Account deletion and local-data handling.
10. Sync conflict policy.
11. Privacy-policy and consent copy.

## XP ledger

Use append-only XP events rather than mutating a total directly:

```text
event_id
user_id or anonymous_install_id
event_type
source_object_id
xp_amount
created_at
idempotency_key
server_status
```

Required onboarding event:

```text
event_type: onboarding_first_object_found
xp_amount: 10
idempotency_key: onboarding:first_object_found:v1
```

## League service

The server—not the client—should:

- validate eligible XP events;
- calculate weekly totals;
- assign league cohorts;
- rank deterministic ties;
- apply weekly promotions/demotions;
- exclude opted-out or deleted accounts;
- expose only public profile fields;
- rate-limit identity changes and invite creation.

The client should render a `LeagueSnapshot` response rather than generating fictional peers.

---

# 7. Recommended implementation sequence

## Phase 0 — Architecture and contracts

- Introduce the onboarding context, stable route IDs, and conditional router.
- Define achievement and XP ledger contracts.
- Define account/auth and league API contracts.
- Add analytics and resume behavior.

## Phase 1 — No-art purchase-funnel screens

- Wire Screens 7–9, 25–33, and 38 from existing components.
- Refactor Screens 3–4, 12–22, 35, 39, and 41.
- Add placeholder Screen 23 and verify exactly-once reward logic.

## Phase 2 — Complete the interaction path

- Build Screen 24 sound selection.
- Finish commitment, plan-building, and transition behavior.
- Build paywall Screens 40–42 using current assets.
- Run the entire purchase path with development art.

## Phase 3 — Account UI and service

- Build Screens 43–47.
- Connect authentication, migration, restore, deletion, and sync.
- Test Apple, Google, cancellation, failure, provider linking, and returning-account paths.

## Phase 4 — Real leagues

- Replace the hard-coded competitor array with a server response model.
- Build Screens 48–52.
- Add privacy controls, opt-out, weekly rollover, promotion, and error states.
- Add optional invite and notification Screens 53–54.

## Phase 5 — Bespoke graphics and motion

- Integrate the master Kobi Rive state machine.
- Replace placeholder badge, sound environments, premium scene, avatars, and league kit.
- Tune animation pacing, haptics, and shared-element transitions.

## Phase 6 — First Home and end-to-end hardening

- Connect Screen 55 to the real configured Home state.
- Test interruption at every permission, purchase, authentication, and league branch.
- Validate Dynamic Type, VoiceOver, Reduce Motion, contrast, and one-handed reach.
- Run screenshot and flow tests on the smallest and largest supported phones.

---

# 8. Acceptance criteria

## Flow

- Every screen has one dominant job.
- Stable analytics IDs survive conditional branches and future reordering.
- Resume returns to the correct screen without losing answers.
- Back navigation cannot repeat grants, purchases, authentication, or system prompts.

## First reward

- A successful first photo produces one achievement and exactly 10 XP.
- A failed or cancelled photo produces no reward.
- The XP total on Screens 23, 26, 29, 49, 52, and 55 is consistent.
- The achievement appears later in Profile/Challenges.

## Account

- The anonymous plan survives successful sign-in.
- Cancelling Apple sign-in leaves the flow recoverable.
- Cancelling Google sign-in leaves the flow recoverable.
- Signing in through either provider resolves to one stable KoalaSleep user ID.
- Provider linking cannot duplicate the anonymous plan, XP grant, subscription entitlement, or league membership.
- Account deletion is available after creation.

## League

- Joining is explicit and optional.
- Public fields are limited to approved display name, avatar, Rest XP, tier, and rank.
- Sleep hours, scores, audio, schedule, health data, and mission photos never enter leaderboard responses.
- Declining leagues still completes onboarding normally.
- No fabricated competitors are shown in production.

## Motion

- Motion explains cause and effect.
- Celebrations do not block the CTA for more than two seconds.
- Reduce Motion provides an equally understandable experience.
- No screen depends on animation alone to communicate state.
