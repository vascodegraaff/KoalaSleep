# KoalaSleep onboarding copy audit

Date: 2026-07-23  
Framework: `app-onboarding-questionnaire`  
Audited source: current 59-screen onboarding route, current app-flow captures, and shipping SwiftUI copy  
Decision: Todoist task 10, “Review and rewrite the complete onboarding copy,” remains open.

## Saved-state recap

- App profile: SwiftUI sleep-tracking and wake-up app with a virtual koala, sleep sounds, wake-up quests, XP, challenges, leagues, Koala Plus, and optional account sync.
- User transformation: difficult, automatic mornings → a calmer and more repeatable sleep-to-wake rhythm.
- Current blueprint: 59 onboarding screens across story, questions, product education, progress, plan, premium, account, and community chapters.
- Existing copy work: the older copy deck audited a 22-screen version; the implementation has since expanded substantially.
- Implementation: every current onboarding state has a verified app-flow capture.

## Executive verdict

The onboarding contains all of the questionnaire skill’s essential conversion jobs. The issue is not simply that it is long. The larger issues are:

1. The user sees ten screens before answering the first question.
2. The primary goal is not selected until screen 18.
3. Several story screens repeat the same pain → hope message.
4. Some shipped copy makes guaranteed or unverifiable claims.
5. Placeholder proof and placeholder reward language are visible in the product.
6. The flow becomes long again after purchase, delaying the first Home experience.
7. The strongest moment—trying the wake-up quest—does not yet produce a production-quality, keepable reward.

The longer BitePal-style format can work if every screen earns its place through a new choice, a new proof point, or a satisfying interaction. Length should come from progression, not repeated persuasion.

## Framework coverage

| Skill archetype | Current KoalaSleep coverage | Verdict |
|---|---|---|
| Welcome hook | 1. Outcome promise | Present, but the headline guarantees an identity change within 21 days. |
| Goal question | 18. Goal | Strong question, positioned too late. |
| Pain points | 2–5 and 13–17 | Over-covered; several screens repeat recognition without adding a choice. |
| Social proof | 36. Evidence placeholder | Do not ship until real evidence exists. |
| Interactive self-identification | 11–20 conversational questions | Covered through tap choices instead of swipe cards; this is appropriate. |
| Personalized solution | 37. Personalized summary and 43. Plan reveal | Summary is strong; plan reveal still uses unsafe and overly broad claims. |
| Comparison | 6. Loop transformation | The current visual is explicitly a placeholder. |
| Preferences | 19–21, 27, and 29 | Strong; choices visibly affect the plan and demo. |
| Permission priming | 24, 26, 41, and 58 | Present, but camera disclosure is incomplete and permissions are partly duplicated. |
| Processing moment | 42. Building plan | Present; copy overstates how much is being calculated. |
| Functional app demo | 27. Safe alarm and Object Hunt preview | One of the flow’s strongest sections. |
| Value delivery | 28. First achievement and 37. Summary | Structurally present; first achievement still identifies itself as placeholder art/wiring. |
| Account gate | 49–52 | Correctly optional and after purchase, but production backend/provider setup remains. |
| Paywall | 45–48 plus the live Koala Plus paywall | Good transparency structure; verified proof and live StoreKit eligibility QA remain. |

## Highest-priority copy changes

### P0 — change before release

#### 1. Outcome promise

Current:

> Transform into a morning person in 21 days

Problem: promises a fixed identity transformation within a fixed period.

Recommended:

> Build a sleep rhythm for easier mornings

Support:

> A 21-day practice for calmer nights, clearer wake-ups, and one repeatable step at a time.

CTA:

> Build my 21-day plan

#### 2. Plan reveal

Current:

> The goal stays the same—fix your sleep forever.

Problem: absolute, permanent, medical-adjacent outcome claim.

Recommended headline:

> Your starting plan is ready

Support:

> Three phases, one next step at a time. Start with tonight, then adjust as you learn.

CTA:

> Review tonight’s plan

#### 3. Wake-up quest promise

Current:

> The alarm stops when you’re actually up.

Problem: completing a photo quest cannot prove that a person is awake or will remain awake.

Recommended:

> When your alarm rings, complete one short real-world quest before the wake-up flow ends.

Trust line:

> An emergency exit is always available.

#### 4. Camera disclosure

Current:

> Photos are checked, not saved.

Problem: incomplete. The deliberate shutter photo is sent to Koala’s Cloudflare endpoint and then to an online object-matching provider. It is not written to the local photo library, but the copy must disclose online processing.

Recommended, pending final privacy review:

> The photo you take is sent to Koala’s online object-matching service. It is not added to your photo library.

Add a direct Privacy link beside this statement. Confirm provider retention and App Privacy disclosures before finalizing stronger deletion language.

#### 5. Social proof

Current:

> CONTENT PLACEHOLDER · NOT A CUSTOMER TESTIMONIAL

Problem: a placeholder proof screen reduces trust instead of increasing it.

Recommendation: omit screen 36 until one of these exists:

- a dated and approved App Store rating snapshot;
- a permissioned customer testimonial;
- a measured, documented outcome report.

Never convert the current sample quotation into an unattributed testimonial.

### P1 — conversion and clarity

#### Move the goal earlier

The first meaningful investment question should occur immediately after the brief opening story and Koala introduction. Move the goal before the longer diagnostic sequence.

Recommended early question:

> What would make the biggest difference to your mornings?

Support:

> Choose the change you want your starting plan to focus on.

CTA:

> Use this goal

#### Reframe emotional-cost copy

Current:

> What do tired mornings take from you?

Recommended:

> What would you like back in your mornings?

Support:

> Choose everything that matters to you.

This preserves motivation without escalating guilt.

#### Reframe the biology claim

Current:

> It’s biology, not laziness

Recommended:

> This isn’t a willpower problem

Support:

> Half-asleep habits run on autopilot. Koala helps you change the steps around bedtime and wake-up.

#### Sleep-aid copy

Current:

> Choose the sound Kobi will use to cue your brain that the day is done.

Recommended:

> Choose a sound for tonight—or choose no sound.

Avoid implying a guaranteed neurological effect.

#### Building-plan copy

Current:

> Calculating your 21-day sleep reset

Recommended:

> Putting your starting plan together

Support:

> Kobi is combining your goal, schedule, wind-down choice, and wake-up quest.

Use “combining” rather than “calculating every answer” because much of the plan is rule-based and presentation-only.

#### Ready-screen CTA

If the next action opens a required paywall:

> See Koala Plus options

Do not use “Start day one” for an action that does not start the plan.

### P2 — polish and compression

- Merge or shorten screens 2 and 3 if they continue to make the same recognition point.
- Keep the desired-morning screen, but replace its visible “placeholder” artwork label.
- Replace the loop-transformation placeholder with the already-built personalized transformation view.
- Label all progression numbers as “Example” unless they come from production rules.
- Introduce “experience points (XP)” once; use “XP” afterward.
- Turn commitment confirmation into a short transition if the flow feels slow.
- Compress the five-screen league introduction after purchase into an optional preview and a visibility choice, or defer the full league tour until the user opens Leaderboard.

## Chapter-by-chapter audit

### Screens 1–10: story and mascot

Strengths:

- Clear emotional direction.
- Koala is introduced before personal questions.
- The story moves from pain toward a system rather than blame.

Issues:

- Ten passive screens before the first answer is too long for the questionnaire framework.
- Promise, pain hook, morning loop, desired morning, reframe, loop transformation, sleep pattern, and roadmap each restate some version of “mornings are hard, but a system can help.”
- Screens 4 and 6 still expose placeholder visual language.

Recommendation:

- Keep a premium opening chapter, but reach the first answer within four to six taps.
- Preserve the richer story screens as optional pacing only if their visuals and motion are materially different.

### Screens 11–22: questions

Strengths:

- Conversational Koala prompt treatment is distinctive.
- Options use recognizable user language.
- Goal, blockers, schedule, and attribution persist into app state.
- Blockers select a real recommended first habit.

Issues:

- Goal comes after seven diagnostic questions.
- Age range has no obvious visible payoff in the generated plan.
- Morning reality, first alarm thought, wake feeling, and wake latency partially overlap.
- Attribution interrupts the emotional and personalization arc.

Recommendation:

- Move goal near the start of the question chapter.
- Keep only questions with a visible downstream use.
- Move optional attribution after plan delivery or into Account.

### Screens 23–29: product and demo

Strengths:

- Strong explanation of tracking, privacy, Object Hunt, and safe preview.
- The user performs a real interaction instead of watching a tour.
- Test audio has stop/exit controls, limited volume, automatic timeout, haptics, and simulator-safe behavior.

Issues:

- Camera disclosure omits online processing.
- “Actually up” overpromises the quest’s effect.
- First achievement still calls itself a code-generated placeholder.

Recommendation:

- Treat the completed preview as the first tangible value moment.
- Replace placeholder reward copy/art before calling the reward complete.
- A share action is optional here; if added, share only a generic achievement card and never sleep or camera data by default.

### Screens 30–36: progression and proof

Strengths:

- Each mechanic gets its own visual explanation and Reduce Motion behavior.
- Current streak copy honestly says freezes are unavailable.
- Challenges use real achievement rules from the store.

Issues:

- Six consecutive educational screens can feel like a feature lecture.
- Some example XP/level values can look like the user’s live state.
- Social proof is not publishable.

Recommendation:

- Keep the longer sequence if motion makes each screen feel earned.
- Add a persistent “Example” label to demonstration values.
- Remove social proof until evidence is approved.

### Screens 37–44: personalized plan

Strengths:

- Personalized summary mirrors actual answers.
- Commitment focuses on returning rather than perfect sleep.
- Hold-to-commit is a meaningful interaction.
- Processing moment creates anticipation.

Issues:

- The shipping plan reveal does not use the richer phase-by-phase `OnboardingGoalPlanView` already present in the codebase.
- “Fix your sleep forever” invalidates the otherwise careful trust language.
- The ready-screen CTA can disguise a paywall transition.

Recommendation:

- Wire the existing phase-by-phase goal-plan view into the route.
- Use bounded “starting plan” language throughout.
- Make the premium transition explicit.

### Screens 45–48: premium

Strengths:

- The user sees value framing before pricing.
- Trial timeline explains renewal and cancellation.
- The live paywall supports localized packages, restore purchases, legal links, loading, purchase, and error states.

Issues:

- No verified proof at the purchase decision.
- The captured checkout is a bridge rather than the live StoreKit/RevenueCat paywall.
- “Free trial” must only appear when StoreKit confirms eligibility.

Recommendation:

- Capture and QA the real paywall state.
- Keep exact localized price, duration, renewal, and eligibility adjacent to the CTA.

### Screens 49–59: account, league, notification, and handoff

Strengths:

- Apple and Google are correctly offered after the paywall.
- Account is optional.
- Privacy choices are explicit before league participation.
- Notification permission is requested after value has been demonstrated.
- Home handoff gives a concrete first action.

Issues:

- Eleven post-purchase screens delay product entry.
- Account recovery/sync copy must remain limited until backend deployment and provider configuration are verified.
- Five league screens are a second onboarding inside onboarding.

Recommendation:

- Keep account protection immediately after purchase.
- Compress or defer the full league education.
- Preserve notification education and the personalized Home handoff.

## Recommended long-form order

This preserves a premium, deliberately longer onboarding without forcing it into the skill’s default 14 screens:

1. Outcome promise
2. Pain hook
3. Desired morning
4. Reframe
5. Meet Koala
6. Name Koala
7. Goal
8. Morning reality
9. Evening blockers
10. Routine style
11. Sleep window
12. Sleep-pattern explainer
13. Sleep tracking
14. Tracking trust
15. Quest promise
16. Camera/online verification trust
17. Choose quest target
18. Safe alarm and quest demo
19. First achievement
20. Choose sleep aid
21. Progress loop
22. XP and levels
23. Supportive recovery/hearts
24. Streak behavior
25. Badges and challenges
26. 21-day milestones
27. Personalized summary
28. Commitment choice
29. Hold to commit
30. Brief confirmation
31. Permissions still needed
32. Build plan
33. Phase-by-phase plan reveal
34. Tonight-ready summary
35. Optional attribution
36. Koala Plus bridge
37. Trial timeline
38. Live paywall
39. Purchase success
40. Optional account protection
41. Profile/privacy choice
42. Optional league preview
43. Notification education
44. Home handoff

Add verified social proof before the personalized summary or on the live paywall only after evidence exists.

## Copy approval checklist

Before Todoist task 10 can be completed:

- [ ] Remove the 21-day identity guarantee from the opening.
- [ ] Remove “fix your sleep forever.”
- [ ] Replace “actually up.”
- [ ] Add online camera-processing disclosure.
- [ ] Remove the social-proof placeholder from the production route.
- [ ] Remove visible placeholder reward and visual copy.
- [ ] Make the ready-to-paywall CTA explicit.
- [ ] Confirm every example XP/progress value is labeled.
- [ ] Verify localized trial and renewal copy on the live paywall.
- [ ] Verify account-sync claims against the deployed backend.
- [ ] Perform one final small-device and Dynamic Type copy review.

