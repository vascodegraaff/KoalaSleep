# KoalaSleep Onboarding Flow Map and Premium Experience Specification

Date: 2026-07-23  
Status: Product and design direction  
Scope: First launch through Koala Plus paywall  
Current baseline: **23 total surfaces — 22 onboarding screens + 1 paywall**  
Recommended purchase funnel: **42 surfaces — 39 onboarding screens + 3 paywall screens**  
Recommended full setup inventory: **55 custom surfaces including account, league, and first Home**  
Typical Apple or Google path: **54 surfaces** when the optional friend invite is skipped

## Executive decision

The live app currently contains 22 onboarding steps followed by one paywall. That is the baseline, not a ceiling. BitePal’s captured onboarding, plan, paywall, and account journey exceeds 50 surfaces; Wayk also uses a long sequence to separate diagnosis, mechanism education, commitment, plan creation, and purchase.

KoalaSleep can support a longer journey when every screen earns its place and the answers visibly change the product. The recommended premium revision contains 39 onboarding screens, a three-screen paywall sequence, and a 13-surface post-purchase account/community chapter. It should make these changes:

- Merge the separate pain hook into the behavioral diagnosis.
- Move attribution later, after meaningful personalization, so it does not interrupt the emotional opening.
- Request permissions at the moment their feature is demonstrated.
- Turn commitment confirmation into an animated transition rather than a full dwell screen.
- Add a sleep-pattern explainer, transformation story, visible progress loop, XP explanation, Koala wellbeing, recovery, a real first challenge, verified proof, and a personalized summary.
- Award the user’s first achievement and real XP immediately after their first successful Object Hunt photo, before explaining the wider progression system.
- Replace generic “calculation theater” with visible assembly of the exact choices the user made.
- Make the final plan and paywall feel like one continuous reveal.
- Split dense interactions such as mascot bonding, Object Hunt setup, and the paywall into multiple focused surfaces.

The product narrative becomes:

> **I feel seen → I understand the pattern → I can picture the solution → I bond with my guide → I shape the plan → I safely experience the mechanism → I understand the reward loop → I make a realistic promise → Koala proves it listened → I understand what I am buying.**

The post-purchase narrative continues:

> **My plan is unlocked → I understand why an account helps → I choose what others can see → I understand fair Rest XP competition → I decide whether to join → I arrive at tonight’s plan.**

## Source material

This specification combines:

- The current `OnboardingView` implementation and captured KoalaSleep screens.
- [Prior onboarding deconstruction](onboarding-deconstruction-2026-07-21.md).
- [Onboarding copy audit](onboarding-copy-deck-2026-07-23.md).
- [Premium asset brief](premium-onboarding-asset-brief-2026-07-21.md).
- [Implementation plan and animation/graphics request list](onboarding-implementation-plan-2026-07-23.md).
- BitePal’s locally captured 192-screen product flow in `design/bitepal-flow/`.
- Wayk’s locally captured 97-screen product flow in `design/app-flow/wayk-2026-07-18/`.
- Public product positioning checked on 2026-07-23:
  - [BitePal official site](https://bitepal.app/)
  - [BitePal App Store listing](https://apps.apple.com/us/app/bitepal-food-calorie-tracker/id6479529917)
  - [Wayk App Store listing](https://apps.apple.com/us/app/wayk-alarm-clock-to-wake-up/id6758021281)
  - [Wayk feature overview](https://wayk.io/features)

Public ratings, prices, and claims change by date and storefront. They are reference material, not approved KoalaSleep evidence.

---

# 1. Current KoalaSleep flow

## Current live map

```text
PROMISE
  01 Promise
  02 Pain hook

DIAGNOSIS AND HOPE
  03 Morning reality
  04 Emotional cost
  05 Reframe
  06 Three-phase roadmap

PERSONALIZATION
  07 Meet and name Koala
  08 Goal
  09 Evening blockers
  10 Attribution
  11 Schedule
  12 Sleep tracking

MECHANISM
  13 Object Hunt explanation
  14 Object Hunt selection and preview
  15 Sleep aid

COMMITMENT
  16 Support/commitment style
  17 Hold-to-commit
  18 Commitment confirmed
  19 Permissions

PLAN
  20 Build plan
  21 Plan reveal
  22 Tonight-ready summary

MONETIZATION
  23 Koala Plus paywall
```

## What already works

- The sequence moves from pain to hope before requesting setup details.
- The three-phase 21-day model gives the product a finite structure.
- The mascot is introduced as a supportive partner rather than decoration.
- Schedule, blockers, sound, and quest choices create real personalization inputs.
- Object Hunt gives KoalaSleep a distinctive mechanism.
- The hold interaction is more memorable than a normal button.
- The plan loader and reveal create anticipation.
- The paywall appears after the user has seen a configured plan.

## Why it does not yet feel premium

### 1. The visual grammar repeats too often

Most screens use the same hierarchy:

1. Progress bar.
2. Large centered headline.
3. Two-line subtitle.
4. Mascot or white card.
5. Dark bottom CTA.

Consistency is useful, but almost every screen being composed the same way makes the journey feel like a long form rather than a directed story.

### 2. The mascot is present more often than it is expressive

Kobi frequently occupies the visual center but does not visibly respond to the user’s answer. The user chooses an option; the card changes state; Kobi usually remains an idle illustration. BitePal makes the mascot the feedback system. Koala currently uses the mascot mainly as branding.

### 3. Motion is ambient instead of explanatory

Drifting background particles, breathing, and page transitions add polish, but premium motion should explain:

- what the user just chose;
- how that choice changes the plan;
- how an action earns progress;
- how Object Hunt interrupts snoozing;
- how the three phases connect;
- what Koala is assembling during plan creation.

### 4. Important moments are represented by generic UI

The roadmap, sleep pattern, transformation, progress loop, and final plan deserve bespoke visual compositions. Repeated white cards and SF Symbols make them feel like settings screens.

### 5. The strongest moments are diluted by adjacent repetition

- Promise and pain hook repeat the opening argument.
- Roadmap and plan reveal repeat the same three phases.
- Commitment choice, hold, and confirmation use three full screens for one psychological job.
- Plan reveal and ready summary repeat plan facts.
- Attribution interrupts the emotional and personalization arc.

### 6. Some copy overpromises

The current screenshots contain “Fix your sleep forever in 21 days,” “an alarm you can’t dismiss,” “actually up,” and other absolute language. The premium direction should feel confident without implying medical treatment, guaranteed results, or impossible enforcement.

## Current visual baseline

<table>
  <tr>
    <td><img src="../figma-export/screens/screen__onboarding-promise.png" width="220" alt="Current KoalaSleep promise screen"><br><strong>Promise</strong><br>Strong brand character, but claim-heavy and information-dense for the first screen.</td>
    <td><img src="../figma-export/screens/screen__onboarding-roadmap.png" width="220" alt="Current KoalaSleep roadmap screen"><br><strong>Roadmap</strong><br>Clear phase structure; visually reads as a settings card rather than a journey.</td>
    <td><img src="../figma-export/screens/screen__onboarding-meet.png" width="220" alt="Current KoalaSleep meet screen"><br><strong>Meet Koala</strong><br>Good bonding moment, but naming and character introduction compete for attention.</td>
  </tr>
  <tr>
    <td><img src="../figma-export/screens/screen__onboarding-quest-preview.png" width="220" alt="Current KoalaSleep Object Hunt preview"><br><strong>Object Hunt</strong><br>One of the strongest screens because the product mechanism is visible.</td>
    <td><img src="../figma-export/screens/screen__onboarding-building.png" width="220" alt="Current KoalaSleep plan builder"><br><strong>Plan build</strong><br>Useful anticipation, but should show selected values moving into the plan.</td>
    <td><img src="../figma-export/screens/screen__onboarding-plan-reveal.png" width="220" alt="Current KoalaSleep plan reveal"><br><strong>Plan reveal</strong><br>Good information density; lacks a singular premium hero visual or transformation moment.</td>
  </tr>
</table>

---

# 2. Competitor analysis: BitePal

## BitePal’s macro flow

The local capture shows a long onboarding and monetization funnel. Its value is not brevity; its value is how it converts answers into perceived personal investment.

```text
TRANSFORMATION
  Reach your goal
  Attribution
  Claimed proof
  Explanation of BitePal’s approach

MASCOT BOND
  Introduce the raccoon
  Explain the care/accountability relationship
  Name the pet
  Reinforce with rating proof

DIAGNOSIS
  Eating habits
  Meals per day
  Eating window
  Eating location
  Food limitations
  Hydration education
  Safety framing

GOAL CONFIGURATION
  Behavioral goal
  Body/profile inputs
  Personal summary
  Goal pace
  Target/date feasibility

PERSONALIZED PLAN
  Animated plan generation
  Goal projection
  Nutrition targets
  Hydration targets
  Social proof

MONETIZATION AND ACCOUNT
  Trial paywall
  Offer variants
  Exit offer
  Account creation
  Dashboard loading
```

## BitePal’s hierarchy

### Level 1: identity and outcome

BitePal opens with one enormous outcome headline. Decorative objects orbit the statement, and the mascot is visible before its role is explained. The screen is not trying to teach product features; it is selling a future identity.

### Level 2: emotional accountability

The raccoon is introduced as something the user cares for. This creates a loop in which logging is not only a self-improvement task—it produces an emotional response from a character.

### Level 3: personal evidence

The app asks enough questions to create a sense that the plan has been earned. It then repeats those answers in a personal summary and plan.

### Level 4: visible calculation

The plan-generation screen does several things at once:

- animates percentage progress;
- checks off meaningful tasks;
- fills otherwise dead wait time with testimonials;
- makes the next screen feel generated rather than prewritten.

### Level 5: monetization after imagined success

The paywall follows a projected goal, plan, proof, and commitment CTA. The user sees the desired destination immediately before being asked to subscribe.

## BitePal visual references

<table>
  <tr>
    <td><img src="../bitepal-flow/screens/bitepal_001.jpg" width="220" alt="BitePal outcome-led landing screen"><br><strong>Outcome-led opening</strong><br>One dominant promise, playful orbiting objects, oversized editorial type.</td>
    <td><img src="../bitepal-flow/screens/bitepal_010.jpg" width="220" alt="BitePal mascot introduction"><br><strong>Mascot introduction</strong><br>A full-screen visual metaphor appears before the pet itself, creating curiosity.</td>
    <td><img src="../bitepal-flow/screens/bitepal_037.jpg" width="220" alt="BitePal personal summary"><br><strong>Personal summary</strong><br>The mascot peeks through a personalized data card, visually proving that setup answers mattered.</td>
  </tr>
  <tr>
    <td><img src="../bitepal-flow/screens/bitepal_041.jpg" width="220" alt="BitePal plan generation"><br><strong>Plan generation</strong><br>Progress, task completion, and testimonial carousel create perceived work and anticipation.</td>
    <td><img src="../bitepal-flow/screens/bitepal_042.jpg" width="220" alt="BitePal goal plan reveal"><br><strong>Plan reveal</strong><br>Celebration, a specific goal, timeline, and chart make the reveal feel consequential.</td>
    <td><img src="../bitepal-flow/screens/bitepal_046.jpg" width="220" alt="BitePal trial paywall"><br><strong>Paywall</strong><br>Mascot state changes, offer hierarchy, comparison, and trial CTA continue the same visual story.</td>
  </tr>
</table>

## BitePal motion patterns worth borrowing

- The pet changes expression after meaningful actions.
- Progress meters visibly move rather than appearing completed.
- Plan tasks resolve one at a time.
- Decorative elements celebrate the reveal, then settle.
- Cards and sheets use layered depth so the journey does not feel like one repeated template.
- Feedback is immediate: a log action creates a toast, mascot response, score change, or card update.

## What KoalaSleep should borrow

- A mascot that reacts to answers and completed actions.
- A personal summary before the plan reveal.
- Inputs visibly moving into the plan builder.
- A final plan that reflects exact user-controlled values.
- One daily loop: action → feedback → Koala reaction → progress → next action.
- Visually distinct chapters rather than one repeated onboarding template.

## What KoalaSleep should not borrow

- Unsupported outcome charts or transformation claims.
- Fabricated or unverified testimonials.
- Overly long demographic questionnaires.
- Mascot distress that pressures a user to protect a streak.
- A complicated offer stack or exit-offer sequence.
- Nutrition-style “good/bad” scoring applied to vulnerable sleep behavior.

---

# 3. Competitor analysis: Wayk

## Wayk’s macro flow

Wayk is more linear and mechanism-led than BitePal. It gives nearly every screen one psychological job and repeatedly contrasts the user’s current morning with the product’s proposed morning.

```text
IDENTITY
  Become a morning person
  Stop hitting snooze

SELF-DIAGNOSIS
  Morning-person identity
  Age and gender
  Alarm reaction
  First thought
  Energy
  Number/effectiveness of alarms
  Return-to-sleep behavior
  Night and morning emotions
  Time to feel awake

REFRAME
  Biology, not laziness
  Morning energy explanation

MECHANISM
  One alarm, one mission
  Choose mission
  Configure Object Hunt
  Explain why the mission works

IMPLEMENTATION INTENTION
  Wake time
  Ring days
  Alarm sound
  Mission behavior
  Attribution/referral

COMMITMENT
  Wake-speed score
  Enforcement framing
  Draw a signature
  Commitment confirmation

PLAN
  Setup progress
  Setup complete
  Exact morning timeline
  Account

PAYWALL
  Trial introduction
  Trial reminder
  Annual offer
  Purchase states

POINT-OF-USE ACCESS
  Notifications
  Microphone
  Camera
  Home
```

## Wayk’s hierarchy

### Level 1: a singular product identity

“Become a morning person” is visually isolated. There is almost no secondary content, so the identity promise lands before any explanation.

### Level 2: repeated self-recognition

Wayk uses many short questions to make the user admit the severity and emotional cost of the existing behavior. The app rarely asks two things on one screen.

### Level 3: mechanism as a before/after timeline

The strongest educational screen compares a normal snooze morning with a Wayk morning. The mechanism becomes concrete because the user can see the minute-by-minute difference.

### Level 4: tactile commitment

Drawing a signature is a bespoke interaction. It slows the user down at the exact moment Wayk wants deliberate commitment.

### Level 5: specific first morning

The plan reveal is not a vague dashboard. It says when the alarm rings, what mission happens, and what completion means. It lets the user imagine Monday at a specific time.

## Wayk visual references

<table>
  <tr>
    <td><img src="../app-flow/wayk-2026-07-18/screens/onboarding-splash.png" width="220" alt="Wayk identity promise"><br><strong>Identity opening</strong><br>Extreme simplicity gives one sentence the full screen.</td>
    <td><img src="../app-flow/wayk-2026-07-18/screens/energy-levels.png" width="220" alt="Wayk energy explainer"><br><strong>Problem explainer</strong><br>A custom chart turns an abstract promise into a visible pattern.</td>
    <td><img src="../app-flow/wayk-2026-07-18/screens/one-alarm-one-mission.png" width="220" alt="Wayk before and after morning timeline"><br><strong>Mechanism comparison</strong><br>Typical morning and product morning are compared minute by minute.</td>
  </tr>
  <tr>
    <td><img src="../app-flow/wayk-2026-07-18/screens/commitment-empty.png" width="220" alt="Wayk signature commitment"><br><strong>Commitment</strong><br>A unique gesture changes the pace and gives the promise physical weight.</td>
    <td><img src="../app-flow/wayk-2026-07-18/screens/setup-progress.png" width="220" alt="Wayk setup progress"><br><strong>Setup progress</strong><br>Large percentage plus individually resolving tasks makes the plan feel assembled.</td>
    <td><img src="../app-flow/wayk-2026-07-18/screens/morning-plan.png" width="220" alt="Wayk morning plan"><br><strong>Specific plan</strong><br>Exact time, mission, and expected sequence make the first use easy to picture.</td>
  </tr>
</table>

## Wayk motion patterns worth borrowing

- A continuous progress indicator creates forward momentum across the survey.
- Custom charts and timelines can draw in sequence rather than simply fade.
- Commitment uses a gesture with live visual feedback.
- Setup tasks resolve one by one.
- The final plan has a vertical timeline that naturally supports a reveal animation.
- Permissions are requested after their value is understood.

## What KoalaSleep should borrow

- One clear job per screen.
- A custom before/after or pattern visual for the sleep loop.
- Point-of-use permission requests.
- A deliberate commitment gesture.
- A first-night plan with exact times and actions.
- A plan reveal that reads as a timeline, not a list of settings.

## What KoalaSleep should not borrow

- Shame-heavy or aggressive “no excuses” framing.
- Claims that the user is guaranteed to get out of bed.
- Unqualified biological explanations.
- Excessive diagnostic questions that do not change the plan.
- A long sequence between plan reveal and the actual app.
- Testimonials or rating numbers that are not independently approved for KoalaSleep.

---

# 4. Synthesis: what makes onboarding feel premium

## A premium screen has one dominant idea

Each surface should answer one question:

- What do I want?
- What is happening now?
- Why does it happen?
- What will Koala do?
- What do I choose?
- What did Koala learn?
- What happens tonight?
- What am I paying for?

If a screen cannot be summarized in one sentence, it is probably combining too many jobs.

## A premium flow changes visual rhythm by chapter

Use four composition families:

1. **Editorial hero:** oversized type plus one bespoke illustration.
2. **Conversation:** left-aligned Koala speech bubble plus answer cards.
3. **Interactive mechanism:** full-width custom diagram or product simulation.
4. **Reveal:** layered cards, timeline, celebration, and personalized facts.

Do not use the same centered headline and white card for all four.

## Motion must communicate causality

Every important input should visibly affect something:

- Select “phone in bed” → phone icon joins the first-habit card.
- Change bedtime → the sleep-window arc and final plan time update.
- Select Object Hunt → the chosen object enters the safe-preview scene.
- Finish preview → XP moves and Koala celebrates.
- Hold commitment → the 21-day path illuminates from day 1.
- Build plan → selected values travel into their matching plan rows.

## The mascot needs a role in the interface

Kobi should behave as:

- **Witness:** reacts to honest answers without judgment.
- **Guide:** points to the next action.
- **Feedback:** celebrates a completed preview or selection.
- **Narrator:** explains why the plan changed.
- **Companion:** softens rough-night and recovery language.

Kobi should not behave as:

- a pet whose health is damaged by the user;
- a punishment device;
- a decorative sticker repeated in the same pose;
- a source of clinical advice.

## Suggested global motion system

| Motion | Use | Timing | Reduce Motion |
|---|---|---:|---|
| Page replace | Forward/back onboarding navigation | 220–260 ms | Crossfade only |
| Selection response | Answer card press, checkmark, Koala glance | 180–240 ms | Instant selected state |
| Diagram draw | Pattern chart, roadmap, timeline | 500–900 ms | Show final diagram |
| Mascot reaction | Nod, soften, point, celebrate | 700–1400 ms one-shot | Static end pose |
| Ambient loop | Breathing, star drift, quiet orbit | 2.5–4 s | Disabled |
| Plan assembly | Input chips move into plan rows | 1.8–2.8 s total | Sequential fades |
| Celebration | Plan complete, preview complete | 700–1100 ms | Static highlight |
| Hold progress | Commitment interaction | 900–1300 ms continuous | Tap-and-confirm alternative |

No continuous animation should compete with reading. Ambient loops pause while the keyboard, a system permission prompt, or the paywall purchase sheet is active.

## Sound and haptics

- Light selection haptic for answer cards.
- Soft success haptic when a plan input is confirmed.
- One richer success haptic after safe preview and plan completion.
- No repeated haptics during loaders.
- No sound effect on every page transition.
- Preview audio must have a persistent Stop control and clear “no alarm scheduled” status.

---

# 5. Recommended long-form production map

The recommended purchase journey contains **39 onboarding screens plus three paywall screens**. The full custom-surface inventory reaches **55** after account, privacy, league, notification, and first-Home setup. Length is acceptable when the flow keeps changing mode—editorial story, conversation, custom diagram, interaction, demonstration, reward, and reveal—and when each collected answer affects something downstream.

```text
CHAPTER A — DESIRE AND RECOGNITION
  01 Cinematic splash
  02 Outcome promise
  03 Pain hook
  04 Morning reality
  05 Desired morning
  06 Shame-removing reframe
  07 Sleep-pattern explainer

CHAPTER B — THE TRANSFORMATION AND PARTNER
  08 Transformation direction
  09 Three-phase roadmap
  10 Meet your sleep partner
  11 Name your koala

CHAPTER C — PERSONALIZE THE PLAN
  12 Primary goal
  13 Evening blockers
  14 Routine style
  15 Sleep window
  16 Tracking value
  17 Tracking trust + microphone permission
  18 Attribution

CHAPTER D — EXPERIENCE THE WAKE MECHANISM
  19 Object Hunt promise
  20 Choose an object
  21 Camera trust + permission
  22 Safe alarm and quest preview
  23 First Object Hunt achievement + XP
  24 Wind-down sound

CHAPTER E — UNDERSTAND PROGRESS
  25 Progress loop
  26 XP and levels
  27 Koala wellbeing
  28 Streaks and recovery
  29 Badges and first challenge
  30 21-day milestones
  31 Returning after a difficult night

CHAPTER F — PROOF AND COMMITMENT
  32 Verified social proof
  33 Personalized summary
  34 Support style
  35 Hold-to-commit
  36 Commitment confirmed

CHAPTER G — BUILD AND REVEAL
  37 Build the plan
  38 Three-phase plan reveal
  39 Tonight-ready summary

PAYWALL SEQUENCE
  40 Koala Plus value bridge
  41 Trial timeline and reminder
  42 Offer selection and checkout

CHAPTER H — PURCHASE AND ACCOUNT
  43 Purchase success
  44 Account value and sync
  45 Sign in with Apple or Google
  46 Create profile identity
  47 Privacy and leaderboard identity

CHAPTER I — LEAGUES AND ARRIVAL
  48 Meet weekly leagues
  49 How Rest XP and ranking work
  50 Preview your first league
  51 Join or stay private
  52 League joined
  53 Invite friends (optional)
  54 Notification permission at point of value
  55 First Home / tonight plan
```

## Long-form hierarchy map

| # | Surface | Psychological job | Dominant graphic | Premium motion or interaction |
|---:|---|---|---|---|
| 1 | Cinematic splash | Establish calm, character, and production quality before asking anything. | Moonlit Kobi hero with a controlled transition toward dawn. | One 1.2–1.8 s cinematic beat; no CTA until the visual settles. |
| 2 | Outcome promise | State the desired direction and 21-day frame. | Editorial headline plus one uncluttered transformation scene. | Headline reveals in two beats; Kobi turns toward the path. |
| 3 | Pain hook | Make the snooze/drained-morning loop feel recognized. | Bespoke snooze-loop vignette. | Alarm pulse, snooze cards drift, Kobi softens rather than judges. |
| 4 | Morning reality | Diagnose the visible alarm behavior. | Four illustrated behavioral cards. | Selected vignette plays once and changes Kobi’s response. |
| 5 | Desired morning | Let the user choose what they want back. | A morning scene assembled from selected outcomes. | Energy, calm, time, and focus choices brighten different layers. |
| 6 | Reframe | Remove shame and introduce system change. | Old-loop-to-new-loop orbital diagram. | Kobi interrupts the loop and reorganizes it into three steps. |
| 7 | Pattern explainer | Demonstrate credible value without clinical claims. | Seven-night example timing chart. | Nights appear one by one; a consistency band draws behind them. |
| 8 | Transformation direction | Help the user picture movement without promising a result. | Now → first repeatable action → what you are working toward. | User’s selected pain and motivation labels travel across the path. |
| 9 | Three-phase roadmap | Make change feel finite and staged. | Reset → Stabilize → Keep it going path. | Path draws to day 21; Kobi walks only to day 1. |
| 10 | Meet your partner | Explain Kobi’s role before asking for a name. | Full transparent Kobi artboard plus three role moments. | Listen, guide, celebrate, and soften poses appear in sequence. |
| 11 | Name your koala | Create ownership and a personal relationship. | Kobi close-up plus focused naming field. | Kobi reacts once when the name is confirmed. |
| 12 | Primary goal | Choose the plan’s first emphasis. | Four goal mini-scenes. | Selected card expands and previews how the plan will change. |
| 13 | Evening blockers | Determine the first realistic habit. | Six blocker vignettes and a “Tonight” tray. | Selected blocker tokens move into the tray and update the habit. |
| 14 | Routine style | Learn how structured or flexible the user wants evenings to feel. | Three routine timelines: light, guided, structured. | Timeline density changes live with selection. |
| 15 | Sleep window | Turn intent into exact bedtime and wake time. | Night-to-sunrise dial. | Dragged moon/sun update sky, arc, and duration continuously. |
| 16 | Tracking value | Explain what several nights can reveal. | Timing, sound-event, and estimated-stage pattern cards. | A waveform resolves into the three result types. |
| 17 | Tracking trust | Explain local processing and request microphone access. | On-device data pipeline. | Waveform visibly stays inside the illustrated device. |
| 18 | Attribution | Collect optional acquisition source after meaningful investment. | Lightweight source grid, visually quieter than plan screens. | Quick selection only; no mascot celebration or narrative detour. |
| 19 | Object Hunt promise | Explain the problem the wake quest solves. | Typical morning versus Koala morning timeline. | Snooze path loops; Kobi interrupts it; clean quest path draws. |
| 20 | Choose an object | Give agency over the real-world mission. | Mug, book, shoes, plant, and future object cards. | Object moves into a bedside-to-camera scene on selection. |
| 21 | Camera trust | Explain online matching before requesting access. | Photo → secure request → object match → discard/retention state. | Data path animates only after disclosure is readable. |
| 22 | Safe alarm preview | Deliver a reversible proof moment. | Full product simulation with persistent preview chrome. | Alarm preview, scan, object match, Kobi celebration, explicit stop. |
| 23 | First Object Hunt achievement | Convert the first successful photo into immediate, earned value. | Real “First Object Found” badge, exact XP award, and the user’s photographed object thumbnail. | Photo collapses into the badge; `+10 Rest XP` travels into the real progression meter; one success haptic. |
| 24 | Wind-down sound | Choose a low-effort cue for tonight. | Layered rain/noise/forest/ocean/quiet environments. | Environment and Kobi resting pose change with the sound. |
| 25 | Progress loop | Show action → feedback → progress → next action. | One large four-step example loop. | Plays once in sentence order; user can replay. |
| 26 | XP and levels | Explain what awards XP and what levels mean, using the reward just earned. | The user’s existing 10 XP continues into a level ring. | Start from the actual earned balance; level ring fills; undefined unlocks are omitted. |
| 27 | Koala wellbeing | Explain that Kobi reacts without punishment. | Good-night and rough-night paired Kobi states. | Same Kobi remains caring in both outcomes; no health-loss animation. |
| 28 | Streaks and recovery | Show continuity without perfectionism. | Seven-night strip with one missed night and a return. | Strip pauses on the miss, then continues when the next action occurs. |
| 29 | Badges and first challenge | Explain future achievements after the user has already earned one. | Earned first badge beside one next challenge with an exact unlock rule. | Earned badge stays lit; next challenge previews its progress state without granting it. |
| 30 | 21-day milestones | Make days 1, 7, 14, and 21 tangible. | Personalized milestone map tied to the chosen goal. | Milestones illuminate in sequence while future ones remain visually lighter. |
| 31 | Difficult-night recovery | Teach the most important retention behavior. | Rough night → kind feedback → smallest next action. | Kobi softens, offers one action, and restores forward momentum. |
| 32 | Verified social proof | Add external reassurance only when evidence exists. | Evidence-specific testimonial, rating snapshot, or measured-outcome card. | Subtle card reveal; never animate invented numbers or reviewer likenesses. |
| 33 | Personalized summary | Prove the setup listened. | Kobi peeking over a card with exact goal, blocker, window, sound, and quest. | Input chips return from earlier screens and land in matching rows. |
| 34 | Support style | Choose accountability tone. | Gentle, steady, and celebratory Kobi message previews. | Pose and speech bubble change with each selection. |
| 35 | Hold-to-commit | Turn intention into a deliberate, achievable promise. | Dim 21-day path plus large hold control. | Hold lights the path; accessible tap-and-confirm alternative. |
| 36 | Commitment confirmed | Reward the promise and create an emotional breath. | Kobi and day-1 marker, not another settings card. | 1.2–1.8 s celebration followed by a short confirmation message. |
| 37 | Build the plan | Demonstrate real personalization while creating anticipation. | Kobi assembly table with five actual input rows. | Selected values physically move into the plan; rows resolve one by one. |
| 38 | Three-phase plan reveal | Deliver the personalized product the user was promised. | Exact window, first habit, quest, and three-phase path. | Tonight illuminates first, then the future phases draw. |
| 39 | Tonight-ready summary | Reduce the plan to the first night and honestly lead to purchase. | Bedtime-to-morning vertical timeline. | Kobi travels to the first action and pauses there. |
| 40 | Koala Plus value bridge | Connect the personalized plan to paid capabilities. | The Screen 39 plan card continues into a premium night scene. | Shared-element transition; no abrupt template change. |
| 41 | Trial timeline | Explain today, reminder, trial end, and renewal before checkout. | Three- or four-step calendar timeline. | Timeline draws once; dates and price come from StoreKit. |
| 42 | Offer and checkout | Let the user make an informed purchase decision. | Plan selector, feature comparison, verified proof, CTA, legal controls. | Restrained offer selection response and honest purchase-processing state. |
| 43 | Purchase success | Confirm entitlement before asking for account setup. | Unlocked plan card, Koala Plus mark, and Kobi. | Paywall card unlocks into the plan; purchase state comes from StoreKit rather than a timed fake success. |
| 44 | Account value and sync | Explain why an account helps before presenting authentication. | Phone → secure account → restore/sync diagram. | The local plan moves into a protected account container; no data leaves before consent. |
| 45 | Sign in with Apple or Google | Offer two trusted identity providers without introducing passwords or verification codes. | Native Sign in with Apple button, branded Continue with Google button, and a short privacy summary. | Standard button feedback only; preserve the native Apple and Google authentication presentations. |
| 46 | Create profile identity | Choose the display name and avatar used in community surfaces. | Display-name field plus approved avatar set; optionally prefill the provider name while keeping it editable. | Avatar selection responds immediately; availability is server-validated. |
| 47 | Privacy and leaderboard identity | Show exactly what is public and what remains private. | Public card: display name, avatar, Rest XP; private card: sleep hours, score, audio, schedule. | A privacy curtain reveals only the three public fields; explicit opt-out remains visible. |
| 48 | Meet weekly leagues | Introduce friendly competition as optional motivation. | Seedling-to-Moonlight league grove. | Tier path grows upward; no ranking pressure or countdown animation yet. |
| 49 | Rest XP and ranking | Explain scoring, weekly reset, promotion, and anti-cheat rules. | Exact XP sources flowing into a sample five-row leaderboard. | User’s real onboarding XP enters the sample row; promotion line draws after the rules are visible. |
| 50 | First league preview | Make the league concrete before consent. | Server-backed preview with the user’s display name/avatar and anonymized or real eligible peers. | User row enters at its actual starting rank; no fabricated competitors in production. |
| 51 | Join or stay private | Obtain explicit league participation consent. | Two equal choices with a concise public-data summary. | Selection confirms privacy state; declining still proceeds normally. |
| 52 | League joined | Reward opt-in and explain the next controllable action. | Seedling badge, current rank, 10 XP balance, and next XP action. | Badge lands, user row highlights, one restrained confetti/sparkle beat. |
| 53 | Invite friends | Offer a native share action without blocking setup. | Invite card and system share sheet entry point. | Native share transition only; screen is optional and skippable. |
| 54 | Notifications | Request permission only after showing the reminders that support the plan or league. | Tonight reminder and weekly league summary examples. | Pre-permission toggles explain value; system prompt follows the user’s explicit continue action. |
| 55 | First Home | Land on the exact next action from the personalized plan. | Tonight card, first habit, selected sound, wake quest, earned XP, and league state. | Shared elements from the ready summary settle into live Home positions. |

## Per-screen competitor reference board

Each proposed KoalaSleep surface has one primary visual reference below. The reference is not a template to copy literally. It identifies the strongest comparable hierarchy, interaction, pacing, or transition in the captured BitePal and Wayk flows.

| # | KoalaSleep surface | Primary competitor reference | What to study |
|---:|---|---|---|
| 1 | Cinematic splash | <img src="../bitepal-flow/screens/bitepal_000.jpg" width="140" alt="BitePal splash reference"><br>**BitePal 000 — Splash** | Immediate brand recognition, restrained duration, and a clean transition into the first promise. |
| 2 | Outcome promise | <img src="../bitepal-flow/screens/bitepal_001.jpg" width="140" alt="BitePal outcome landing reference"><br>**BitePal 001 — Landing** | Oversized outcome-led typography, mascot presence, and one visually dominant idea. |
| 3 | Pain hook | <img src="../app-flow/wayk-2026-07-18/screens/alarm-effectiveness.png" width="140" alt="Wayk alarm effectiveness question reference"><br>**Wayk — Alarm effectiveness** | A direct diagnostic question, clear answer hierarchy, and no competing education. |
| 4 | Morning reality | <img src="../app-flow/wayk-2026-07-18/screens/alarm-reaction.png" width="140" alt="Wayk alarm reaction question reference"><br>**Wayk — Alarm reaction** | Behavioral answer choices that help the user recognize their current loop. |
| 5 | Desired morning | <img src="../app-flow/wayk-2026-07-18/screens/morning-person.png" width="140" alt="Wayk morning identity question reference"><br>**Wayk — Morning person** | Identity-oriented framing that shifts attention from the problem to the desired self. |
| 6 | Shame-removing reframe | <img src="../app-flow/wayk-2026-07-18/screens/biology-not-laziness.png" width="140" alt="Wayk biology not laziness reframe reference"><br>**Wayk — Biology, not laziness** | One empathetic claim, minimal interface chrome, and a decisive emotional reset. |
| 7 | Sleep-pattern explainer | <img src="../app-flow/wayk-2026-07-18/screens/energy-levels.png" width="140" alt="Wayk energy levels chart reference"><br>**Wayk — Energy levels** | A bespoke chart that makes an invisible daily pattern immediately legible. |
| 8 | Transformation direction | <img src="../bitepal-flow/screens/bitepal_040.jpg" width="140" alt="BitePal realistic target reference"><br>**BitePal 040 — Realistic target** | Turning inputs into a believable direction without presenting an unsupported guarantee. |
| 9 | Three-phase roadmap | <img src="../bitepal-flow/screens/bitepal_042.jpg" width="140" alt="BitePal goal plan reference"><br>**BitePal 042 — Goal plan** | Milestone hierarchy, clear future direction, and a reveal that feels earned. |
| 10 | Meet your sleep partner | <img src="../bitepal-flow/screens/bitepal_010.jpg" width="140" alt="BitePal meet pet reference"><br>**BitePal 010 — Meet pet** | Giving the mascot a functional role before asking the user to bond with it. |
| 11 | Name your koala | <img src="../bitepal-flow/screens/bitepal_012.jpg" width="140" alt="BitePal name pet reference"><br>**BitePal 012 — Name pet** | Focused naming interaction, ownership language, and a character reaction after confirmation. |
| 12 | Primary goal | <img src="../bitepal-flow/screens/bitepal_028.jpg" width="140" alt="BitePal goal selection reference"><br>**BitePal 028 — Goal selection** | Scannable goal choices and a selection that visibly affects the coming plan. |
| 13 | Evening blockers | <img src="../bitepal-flow/screens/bitepal_017.jpg" width="140" alt="BitePal eating habits reference"><br>**BitePal 017 — Habit diagnosis** | Compact multi-choice behavior cards and conversational, nonjudgmental wording. |
| 14 | Routine style | <img src="../bitepal-flow/screens/bitepal_019.jpg" width="140" alt="BitePal eating window reference"><br>**BitePal 019 — Routine window** | Translating an abstract preference into a visible time-based routine. |
| 15 | Sleep window | <img src="../app-flow/wayk-2026-07-18/screens/wake-time-picker.png" width="140" alt="Wayk wake time picker reference"><br>**Wayk — Wake-time picker** | Large time controls, immediate feedback, and confidence around the selected schedule. |
| 16 | Tracking value | <img src="../app-flow/wayk-2026-07-18/screens/sleep-tracking.png" width="140" alt="Wayk sleep tracking value reference"><br>**Wayk — Sleep tracking** | Explaining the user-facing value before presenting a system permission. |
| 17 | Tracking trust | <img src="../app-flow/wayk-2026-07-18/screens/microphone-permission.png" width="140" alt="Wayk microphone permission reference"><br>**Wayk — Microphone permission** | Point-of-use permission timing and a short reason tied to the feature just explained. |
| 18 | Attribution | <img src="../bitepal-flow/screens/bitepal_003.jpg" width="140" alt="BitePal acquisition source reference"><br>**BitePal 003 — Source** | A lightweight acquisition question that is visually quieter than narrative screens. |
| 19 | Object Hunt promise | <img src="../app-flow/wayk-2026-07-18/screens/one-alarm-one-mission.png" width="140" alt="Wayk one alarm one mission comparison reference"><br>**Wayk — One alarm, one mission** | Before-and-after morning timelines that make the wake mechanism concrete. |
| 20 | Choose an object | <img src="../app-flow/wayk-2026-07-18/screens/object-hunt-item-selection.png" width="140" alt="Wayk object hunt item selection reference"><br>**Wayk — Object Hunt selection** | Physical-object choice, mission difficulty, and object imagery that remains recognizable at a glance. |
| 21 | Camera trust | <img src="../app-flow/wayk-2026-07-18/screens/camera-permission.png" width="140" alt="Wayk camera permission reference"><br>**Wayk — Camera permission** | Requesting camera access exactly when the selected mission makes the need obvious. |
| 22 | Safe alarm preview | <img src="../app-flow/wayk-2026-07-18/screens/wake-object-hunt-camera.png" width="140" alt="Wayk live Object Hunt camera reference"><br>**Wayk — Object Hunt camera** | Full-screen task state, camera guidance, recognition feedback, and a clear way to stop a preview. |
| 23 | First Object Hunt achievement | <img src="../app-flow/wayk-2026-07-18/screens/wake-speed-score.png" width="140" alt="Wayk wake result score reference"><br>**Wayk — Wake result score** | Immediate post-action reward hierarchy: dominant result, performance feedback, and a clear earned-value moment. |
| 24 | Wind-down sound | <img src="../app-flow/wayk-2026-07-18/screens/alarm-sound-picker.png" width="140" alt="Wayk sound picker reference"><br>**Wayk — Sound picker** | Sound selection hierarchy, preview controls, and a clear selected state. |
| 25 | Progress loop | <img src="../bitepal-flow/screens/bitepal_059.jpg" width="140" alt="BitePal routine stack reference"><br>**BitePal 059 — Routine stack** | Several small daily actions resolving into one understandable progress system. |
| 26 | XP and levels | <img src="../app-flow/wayk-2026-07-18/screens/milestones-top.png" width="140" alt="Wayk milestone progress reference"><br>**Wayk — Milestone progress** | Connecting an earned result to a larger progression system and future unlocks. |
| 27 | Koala wellbeing | <img src="../bitepal-flow/screens/bitepal_065.jpg" width="140" alt="BitePal pet care reference"><br>**BitePal 065 — Pet care** | How product actions affect the companion visually and create an emotional feedback loop. |
| 28 | Streaks and recovery | <img src="../bitepal-flow/screens/bitepal_066.jpg" width="140" alt="BitePal streak reference"><br>**BitePal 066 — Streak** | Making continuity celebratory while keeping the core streak state immediately readable. |
| 29 | Badges and first challenge | <img src="../app-flow/wayk-2026-07-18/screens/milestones-populated.png" width="140" alt="Wayk populated milestones reference"><br>**Wayk — Milestones** | Named achievements, progress visibility, and a clear distinction between earned and upcoming rewards. |
| 30 | 21-day milestones | <img src="../app-flow/wayk-2026-07-18/screens/milestones-middle.png" width="140" alt="Wayk milestone journey reference"><br>**Wayk — Milestone journey** | A vertically paced achievement path that makes later progress feel tangible. |
| 31 | Difficult-night recovery | <img src="../app-flow/wayk-2026-07-18/screens/return-to-sleep.png" width="140" alt="Wayk return to sleep reference"><br>**Wayk — Return to sleep** | Responding to a difficult outcome with one clear next action instead of punishment. |
| 32 | Verified social proof | <img src="../bitepal-flow/screens/bitepal_045.jpg" width="140" alt="BitePal social proof reference"><br>**BitePal 045 — Social proof** | Placing reassurance after personalization and giving the evidence a focused visual moment. |
| 33 | Personalized summary | <img src="../bitepal-flow/screens/bitepal_037.jpg" width="140" alt="BitePal personalized summary reference"><br>**BitePal 037 — Summary** | Bringing earlier answers back into a coherent card so the user sees that the product listened. |
| 34 | Support style | <img src="../bitepal-flow/screens/bitepal_083.jpg" width="140" alt="BitePal pet reaction reference"><br>**BitePal 083 — Pet reaction** | Mascot expression as interface feedback rather than decorative illustration. |
| 35 | Hold-to-commit | <img src="../app-flow/wayk-2026-07-18/screens/commitment-empty.png" width="140" alt="Wayk empty commitment signature reference"><br>**Wayk — Commitment interaction** | A bespoke, deliberately slower gesture placed at the emotional commitment point. |
| 36 | Commitment confirmed | <img src="../app-flow/wayk-2026-07-18/screens/commitment-confirmed.png" width="140" alt="Wayk commitment confirmation reference"><br>**Wayk — Commitment confirmed** | A brief reward state that confirms the action before plan creation begins. |
| 37 | Build the plan | <img src="../bitepal-flow/screens/bitepal_041.jpg" width="140" alt="BitePal plan generation reference"><br>**BitePal 041 — Plan generation** | Visible work, staged completion, and anticipation without an arbitrary spinner. |
| 38 | Three-phase plan reveal | <img src="../bitepal-flow/screens/bitepal_042.jpg" width="140" alt="BitePal plan reveal reference"><br>**BitePal 042 — Goal plan** | A specific, celebratory plan reveal with a dominant result and supporting milestones. |
| 39 | Tonight-ready summary | <img src="../app-flow/wayk-2026-07-18/screens/morning-plan.png" width="140" alt="Wayk first morning plan reference"><br>**Wayk — Morning plan** | Exact time, mission, and sequence that let the user picture their first real use. |
| 40 | Koala Plus value bridge | <img src="../app-flow/wayk-2026-07-18/screens/trial-intro.png" width="140" alt="Wayk trial introduction reference"><br>**Wayk — Trial introduction** | A dedicated value bridge between completed setup and commercial terms. |
| 41 | Trial timeline | <img src="../app-flow/wayk-2026-07-18/screens/trial-reminder.png" width="140" alt="Wayk trial reminder timeline reference"><br>**Wayk — Trial reminder** | Making the reminder and renewal sequence explicit before checkout. |
| 42 | Offer and checkout | <img src="../app-flow/wayk-2026-07-18/screens/annual-trial-paywall.png" width="140" alt="Wayk annual trial paywall reference"><br>**Wayk — Annual trial paywall** | Offer hierarchy, trial language, price disclosure, CTA, and purchase controls in one informed decision screen. |
| 43 | Purchase success | <img src="../app-flow/wayk-2026-07-18/screens/purchase-success.png" width="140" alt="Wayk purchase success reference"><br>**Wayk — Purchase success** | A dedicated entitlement confirmation that cleanly ends the commercial chapter. |
| 44 | Account value and sync | <img src="../app-flow/wayk-2026-07-18/screens/create-account.png" width="140" alt="Wayk create account reference"><br>**Wayk — Create account** | Explaining continuity and account value directly after purchase. |
| 45 | Sign in with Apple or Google | <img src="../app-flow/wayk-2026-07-18/screens/apple-account-sheet.png" width="140" alt="Wayk Apple account sheet reference"><br>**Wayk — Apple account sheet** | Preserving native provider trust and a short authentication path; add Google as an equally visible provider choice. |
| 46 | Create profile identity | <img src="../app-flow/wayk-2026-07-18/screens/group-name.png" width="140" alt="Wayk group naming reference"><br>**Wayk — Group naming** | A single identity field, focused keyboard state, and a clear completion action. |
| 47 | Privacy and leaderboard identity | <img src="../app-flow/wayk-2026-07-18/screens/group-avatar-picker.png" width="140" alt="Wayk avatar picker reference"><br>**Wayk — Avatar picker** | Separating public identity choices from private behavioral data. |
| 48 | Meet weekly leagues | <img src="../app-flow/wayk-2026-07-18/screens/groups.png" width="140" alt="Wayk groups introduction reference"><br>**Wayk — Groups introduction** | Introducing a social feature as an optional product chapter rather than a mandatory account step. |
| 49 | Rest XP and ranking | <img src="../app-flow/wayk-2026-07-18/screens/milestones-top.png" width="140" alt="Wayk milestone ranking reference"><br>**Wayk — Milestone rules** | Clear progression rules and visible thresholds before the user opts in. |
| 50 | First league preview | <img src="../app-flow/wayk-2026-07-18/screens/groups-populated.png" width="140" alt="Wayk populated groups reference"><br>**Wayk — Populated groups** | Showing what a community surface actually looks like before asking the user to join. |
| 51 | Join or stay private | <img src="../app-flow/wayk-2026-07-18/screens/group-invite.png" width="140" alt="Wayk group invite reference"><br>**Wayk — Group invite** | Explicit participation choice, clear audience, and a non-coercive alternative. |
| 52 | League joined | <img src="../app-flow/wayk-2026-07-18/screens/group-detail.png" width="140" alt="Wayk group detail reference"><br>**Wayk — Group detail** | Transitioning from setup into an active social state with concrete member context. |
| 53 | Invite friends | <img src="../app-flow/wayk-2026-07-18/screens/group-share-compose.png" width="140" alt="Wayk group sharing reference"><br>**Wayk — Share invite** | Native sharing, clear invitation context, and an optional path that does not block completion. |
| 54 | Notifications | <img src="../app-flow/wayk-2026-07-18/screens/notification-permission.png" width="140" alt="Wayk notification permission reference"><br>**Wayk — Notification permission** | Point-of-value permission timing and a concise reason for the system prompt. |
| 55 | First Home | <img src="../app-flow/wayk-2026-07-18/screens/home-planned-wake.png" width="140" alt="Wayk planned wake home reference"><br>**Wayk — Planned wake Home** | Landing on an operational first-use state with the next action already configured. |

## Why the longer sequence works

- It separates emotional recognition, education, configuration, demonstration, gamification, commitment, plan, and purchase into distinct chapters.
- It lets high-value moments breathe instead of stacking a mascot, chart, controls, privacy copy, and CTA on one screen.
- It creates more opportunities for visual variety and bespoke motion.
- It allows Kobi to become a narrator and feedback system rather than a repeated static image.
- It gives the user multiple earned-value moments before monetization: understanding the pattern, a successful Object Hunt photo, a real first achievement and XP award, visible progress, a personalized summary, and the final plan.
- It makes the three paywall surfaces educational and transparent rather than a single hard interruption.
- It explains account value and league privacy after purchase without hiding either inside the paywall.

## Conditional screens and product gates

- Screen 23 must write the achievement and XP exactly once, only after a server- or device-confirmed Object Hunt success. Reopening onboarding must not duplicate either reward.
- Screen 26 must not promise meaningful level unlocks until those unlocks exist.
- Screen 27 can explain supportive Kobi reactions, but must not claim a pet-health economy unless implemented.
- Screen 28 should explain streak return. A “freeze” can appear only after earning, use, expiry, and accessibility rules exist.
- Screen 32 ships only with approved evidence.
- The App Store rating request is system-native after the safe preview or a later real success; it is not counted as a custom screen.
- Screen 45 offers Sign in with Apple and Continue with Google. There is no password, email-entry, or verification-code branch.
- Screen 53 is optional and skippable.
- Screens 43–55 require a real account model. The current local profile and hard-coded league standings are not production account or leaderboard infrastructure.

---

# 6. Core screen implementation specifications

The detailed modules below define the core 23-screen experience at implementation depth. In the recommended long-form storyboard above, several modules are deliberately split into separate surfaces—for example, tracking value/trust, Object Hunt choice/privacy/preview, mascot introduction/naming, and the three-part paywall. The long-form numbering in Section 5 is the production sequence of record.

## Screen 01 — Promise

**Recommended headline:** Build a sleep rhythm that lasts  
**Support:** A 21-day plan for calmer nights and easier mornings—one repeatable step at a time.  
**CTA:** Start my 21-day plan

**Goal**

Establish a motivating but bounded transformation. The user should understand that KoalaSleep is a guided plan, not only a sleep tracker or alarm.

**Hierarchy**

1. Kobi in a moon-to-morning hero scene.
2. Two-line promise.
3. One short support line.
4. CTA.

**Graphic**

A bespoke editorial illustration: Kobi at the center of a quiet transition from moonlit bedside to soft morning light. Avoid putting the roadmap card on this screen; the opening needs breathing room.

**Motion**

- Moonlight shifts subtly toward morning warmth.
- Kobi wakes, blinks, and looks toward the CTA.
- Headline enters in two beats.
- CTA appears only after the hero settles.

**Premium detail**

The first frame should feel like key art, not a form. Remove the numeric `1/22`; use a subtle chapter indicator after this screen.

**Data and dependency**

No user data. No claim stronger than a guided 21-day practice.

---

## Screen 02 — Morning reality

**Recommended headline:** What usually happens when your alarm rings?  
**Support:** Choose the answer that feels most like you.  
**CTA:** Continue

**Goal**

Create recognition through behavior, not guilt. This replaces the separate pain-hook dwell screen.

**Hierarchy**

1. Left-aligned Koala conversation bubble.
2. Four answer cards.
3. Small non-judgment reassurance.

**Graphic**

Each answer gets a small illustrated vignette rather than a generic symbol: snooze cards, missed alarm, getting up drained, or a smooth wake.

**Motion**

- Selected vignette performs a 500–700 ms one-shot.
- Kobi mirrors the emotional tone: understanding nod, never disappointment.
- Checkmark and card tint respond together.

**Plan effect**

The selected answer changes the language on Screens 05, 12, 17, and 22.

---

## Screen 03 — Desired morning

**Recommended headline:** What would you like back in your mornings?  
**Support:** Choose everything that matters to you.  
**CTA:** This matters to me

**Goal**

Turn problem recognition into user-owned motivation. The screen should feel aspirational rather than loss-amplifying.

**Hierarchy**

1. Headline.
2. A sunrise horizon that changes as items are selected.
3. Multi-select chips: energy, calm, time, focus, confidence.

**Graphic**

A modular morning scene. Each selected outcome adds a visual layer: sunlight, prepared desk, breakfast, calm clock, or open space.

**Motion**

Selections brighten the scene one layer at a time. The user is literally building the morning they want.

**Plan effect**

The first selected motivation becomes the transformation label on the final plan.

---

## Screen 04 — Reframe

**Recommended headline:** This isn’t a willpower problem  
**Support:** Half-asleep habits run on autopilot. Koala helps you change the steps around bedtime and wake-up.  
**CTA:** Show me how

**Goal**

Remove shame and make external structure feel reasonable.

**Hierarchy**

1. Kobi gently interrupts a looping path.
2. Headline.
3. Three-step loop: wind-down cue → tracked night → one wake-up action.

**Graphic**

Use the `SleepSystem` orbital composition from the asset brief: moon, phone-down ritual, sleep waveform, alarm quest, sunrise.

**Motion**

The old loop repeats once, Kobi taps it, and the loop reorganizes into three clean steps.

**Trust**

Avoid unsupported biological explanations and medical language.

---

## Screen 05 — Sleep-pattern explainer

**Recommended headline:** Look for patterns, not perfect scores  
**Support:** After a few tracked nights, similar bedtimes can reveal a rhythm worth repeating.  
**CTA:** Use patterns, not pressure

**Goal**

Show credible value before asking for schedule and microphone access.

**Hierarchy**

1. Headline.
2. Custom seven-night example chart.
3. Plain-language interpretation.
4. Persistent example-data disclosure.

**Graphic**

Seven bedtime marks move from scattered to a narrower time band. Label the card **Example week**.

**Motion**

- Dots appear night by night.
- The consistency band draws behind them.
- One simple sentence fades in after the pattern becomes visible.

**Required disclosure**

“Example times—not your data or a medical measurement.”

**Do not show**

Sleep stages, medical ranges, percentage improvement, a fake sleep score, or guaranteed time saved.

---

## Screen 06 — Three-phase roadmap

**Recommended headline:** One rhythm, built in three phases  
**Support:** Reset the loop, stabilize your timing, then keep practicing what works.  
**CTA:** See my starting point

**Goal**

Make the plan finite and understandable.

**Hierarchy**

1. Full-height illustrated path.
2. Three phase labels placed directly on the path.
3. One action example per phase.

**Graphic**

A rising nighttime-to-morning trail:

- Reset: moon and one wind-down cue.
- Stabilize: repeating sleep-window markers.
- Keep it going: sunrise and a repeatable routine.

**Motion**

The path draws from day 1 to day 21. Kobi advances to the first milestone only; future phases remain lighter to avoid implying completion.

**Copy guardrail**

Use “Keep it going,” not “Lock it in,” when referring to a permanent outcome.

---

## Screen 07 — Meet and name Koala

**Recommended headline:** Meet your sleep partner  
**Support:** Your koala notices small wins, keeps the next step clear, and never shames a rough night.  
**CTA:** Name my koala

**Goal**

Create emotional accountability before collecting the name.

**Hierarchy**

1. Large transparent Kobi artboard.
2. Three short role statements.
3. Name field revealed after the introduction.

**Graphic**

Use a transparent Kobi artboard with no dark circular field. Kobi should feel integrated into the scene.

**Motion**

1. Kobi enters and greets.
2. Three role icons orbit briefly: celebrate, guide, recover.
3. The name field rises after the greeting.
4. After typing, Kobi reacts to the confirmed name.

**Accessibility**

The keyboard must not cover the CTA. Reduce Motion presents Kobi’s final greeting pose.

---

## Screen 08 — Primary goal

**Recommended headline:** What’s the first change you want to feel?  
**Support:** Your koala will use this to shape the starting plan.  
**CTA:** Use this goal

**Goal**

Choose the plan’s first emphasis without promising the outcome.

**Hierarchy**

1. Conversation prompt using the chosen Koala name.
2. Four large selection cards.
3. Mini “plan effect” preview below the selected card.

**Options**

- Settle into sleep more easily.
- Make wake-up feel less automatic.
- Make my timing more consistent.
- Understand my nights.

**Graphic**

Each card uses a distinct small scene rather than an icon-only row.

**Motion**

When selected, the card expands by 8–12 pt and reveals “Your plan will start with…” using the real recommendation rule.

---

## Screen 09 — Evening blockers

**Recommended headline:** What gets in the way at night?  
**Support:** Choose all that sound familiar. Your answers shape the first habit in your plan.  
**CTA:** Personalize my plan

**Goal**

Identify a realistic first habit.

**Hierarchy**

1. Six illustrated tiles.
2. Selected blockers collect into a compact “Tonight” tray.
3. One recommended first-habit preview.

**Options**

- Inconsistent bedtime.
- Phone in bed.
- Stress or racing thoughts.
- Late caffeine.
- Noise.
- No wind-down routine.

**Motion**

Selected tiles visually move a small token into the tray. The first-habit preview updates deterministically.

**Plan effect**

The selected blockers persist and drive Screen 17, Screen 20, Screen 21, and the first Home empty state.

---

## Screen 10 — Sleep window

**Recommended headline:** Choose a realistic sleep window  
**Support:** Set tonight’s bedtime and tomorrow’s wake time. You can change both later.  
**CTA:** Use these times

**Goal**

Convert motivation into an implementation intention.

**Hierarchy**

1. Large interactive night dial.
2. Bedtime and wake-time labels.
3. Plain-language window duration.

**Graphic**

Keep the existing dial, but give it a richer night-to-sunrise environment. The moon and sun should be the draggable handles.

**Motion**

- Dragging the moon shifts the star field.
- Dragging sunrise warms the horizon.
- Duration changes continuously.
- On confirmation, the arc compresses into a small chip that will reappear in the plan builder.

**Trust**

Label the result **Sleep window**, not a medically recommended sleep duration.

---

## Screen 11 — Tracking and trust

**Recommended headline:** Turn nights into useful patterns  
**Support:** After a few tracked nights, Koala can help you notice timing and sound patterns—without grading you.  
**CTA:** Try a private sample

**Goal**

Explain what tracking does and earn microphone trust.

**Hierarchy**

1. Example waveform that resolves into simple pattern cards.
2. Three data explanations: timing, sound events, estimated stages.
3. Privacy card.
4. Point-of-use microphone action.

**Graphic**

A custom on-device pipeline: microphone waveform → local device → pattern cards. Avoid cloud imagery if processing is local.

**Motion**

The waveform enters the device and produces three cards. No raw waveform leaves the device illustration.

**Trust copy**

“Sleep audio is saved and analyzed on this device. You can delete it from Koala.”

**Permission behavior**

Request microphone access only after tapping the CTA. If denied, continue with a clear limited-mode state.

---

## Screen 12 — Object Hunt explanation

**Recommended headline:** Give sleepy-you one clear task  
**Support:** When the alarm rings, Object Hunt asks you to find a familiar item before finishing the wake-up flow.  
**CTA:** Choose my object

**Goal**

Explain the distinctive wake-up mechanism before asking for camera access.

**Hierarchy**

1. Before/after morning timeline inspired by Wayk’s clarity.
2. Typical loop on the left.
3. Koala loop on the right.
4. Emergency-stop trust note.

**Graphic**

Use a custom two-column timeline:

- Current: alarm → snooze → snooze → rush.
- Koala: alarm → find object → confirm → morning check-in.

Do not show guaranteed minutes saved.

**Motion**

The current loop draws first and visibly loops. Kobi interrupts it; the Koala timeline then draws in one clean path.

**Trust**

“An emergency stop is always available.”

---

## Screen 13 — Object Hunt selection and safe preview

**Recommended headline:** Choose your wake-up object  
**Support:** Pick something away from bed, then try a safe preview.  
**Primary CTA:** Allow camera and try the book quest  
**After preview CTA:** Keep this object

**Goal**

Let the user experience the mechanism safely before the paywall.

**Hierarchy**

1. Object choices.
2. Large product-simulation viewport.
3. Persistent preview status and stop control.
4. Camera disclosure before permission.

**Graphic**

Use the current strong Object Hunt simulation, but replace emoji with consistent illustrated objects or photographed cutouts.

**Motion**

1. Selected object drops into the viewfinder.
2. Preview audio begins at a reduced demonstration level.
3. Scan line moves once.
4. Confirmation locks.
5. Kobi celebrates beside “Preview complete.”

**Persistent chrome**

- `PREVIEW — NO ALARM SCHEDULED`
- `Stop preview`
- Volume guidance before playback.

**Required disclosure**

“Object Hunt sends the photo you take to Koala’s online object-matching service. It is not added to your photo library.”

Retention and subprocessor wording still requires privacy review.

---

## Screen 14 — Wind-down sound

**Recommended headline:** What helps you shift into wind-down?  
**Support:** Choose a sound for tonight—or choose no sound.  
**CTA:** Use this sound

**Goal**

Choose one low-effort bedtime cue.

**Hierarchy**

1. Kobi settling into a night environment.
2. Horizontal sound cards with preview controls.
3. Selected sound timer and stop control.

**Graphic**

Each sound changes a layered environmental vignette: rain on leaves, brown-noise glow, forest, ocean, or quiet.

**Motion**

- Environment crossfades with the selected sound.
- Sound bars animate only while previewing.
- Kobi settles into a resting pose after selection.

**Audio**

Only one preview can play. Stop audio when leaving the page or when a system sheet appears.

---

## Screen 15 — Progress loop

**Recommended headline:** Tiny wins make progress visible  
**Support:** Complete a useful action, earn experience points, and see what opens next.  
**CTA:** Show me my first win

**Goal**

Explain why actions produce feedback and how the mascot participates.

**Hierarchy**

1. One large animated example.
2. Four-step loop.
3. Clear “Example” label on all numbers.

**Graphic**

```text
Complete wind-down action
        ↓
Immediate check + Kobi reaction
        ↓
Experience points move
        ↓
Next useful action becomes clear
```

**Motion**

Animate exactly in sentence order. Do not run the loop continuously; play once, then allow replay.

**Product accuracy**

XP values must match production rules. Do not show level unlocks until real unlocks exist.

---

## Screen 16 — First challenge

**Recommended headline:** Know what you’re working toward  
**Support:** Your first challenge uses the habit you chose and shows exactly how it unlocks.  
**CTA:** Start with this challenge

**Goal**

Make future progress concrete without introducing seven separate gamification screens.

**Hierarchy**

1. One recommended badge.
2. Exact unlock condition.
3. Three-step progress strip.
4. Optional “See other examples.”

**Graphic**

Use the existing achievement art only for challenges with implemented deterministic rules. The recommended badge can be Routine Pro when the first habit is available; otherwise use First Night.

**Motion**

The badge rotates slightly from unearned to preview state. Progress dots fill as an example and then reset to the actual starting state.

**Guardrail**

No hearts-loss, streak-freeze, or level-unlock promises until those mechanics exist.

---

## Screen 17 — Personalized summary

**Recommended headline:** Here’s what Kobi heard  
**Support:** Your starting plan is based only on the choices you made in this setup.  
**CTA:** Turn this into my plan

**Goal**

Prove that the setup listened before showing a loader.

**Hierarchy**

1. Kobi peeking over the summary card.
2. Goal.
3. Sleep window.
4. First habit.
5. Wind-down sound.
6. Wake-up object.

**Graphic**

Use BitePal’s strong “character plus personal card” pattern, but keep Koala’s calmer visual language.

**Motion**

Each user choice returns as a small chip from its original screen and lands in the summary card. The user can tap any row to go back and edit.

**Trust**

Do not infer sensitive traits. Show only explicit setup choices and deterministic recommendations.

---

## Screen 18 — Support style

**Recommended headline:** How should Kobi support you?  
**Support:** Choose the tone that will help you return after a rough night.  
**CTA:** Choose this support

**Goal**

Personalize accountability without asking for an abstract 21-day promise yet.

**Hierarchy**

1. Three support cards.
2. Live Kobi message preview.
3. One sentence explaining the effect.

**Graphic**

Kobi’s pose and speech bubble change by style:

- Gentle.
- Steady.
- Celebratory.

**Motion**

Selecting a style crossfades the sample message and plays a matching one-shot expression.

**Plan effect**

Support style should affect real messages after rough nights, not only onboarding copy.

---

## Screen 19 — Hold-to-commit

**Recommended headline:** Make a promise you can keep  
**Support:** Hold to commit to returning—not to sleeping perfectly.  
**Hold control:** Hold to commit  
**Completion CTA:** Keep my promise

**Goal**

Create one deliberate, achievable commitment.

**Hierarchy**

1. Promise sentence.
2. 21-day path in a dim state.
3. Large hold control.

**Promise**

“For 21 days, I’ll follow the next small step and begin again after rough nights.”

**Motion**

- Hold fills the path from day 1 toward day 21.
- Kobi walks only to day 1, reinforcing that the first step is tonight.
- On completion, the path glows and the selected support message appears.
- “Promise confirmed” is a 1.2–1.8 second animated state, not another full screen.

**Accessibility**

Provide an equivalent tap-and-confirm flow for users who cannot perform a sustained hold.

---

## Screen 20 — Build plan

**Recommended headline:** Putting your plan together  
**Support:** Kobi is combining your goal, schedule, wind-down choice, and wake-up quest.  
**Transition:** Automatic

**Goal**

Create anticipation while demonstrating real personalization.

**Hierarchy**

1. Large progress state.
2. Kobi actively assembling the plan.
3. Five plan rows.
4. Rotating optional verified proof module only if approved evidence exists.

**Rows**

- Setting your sleep window.
- Choosing your first habit.
- Preparing on-device sleep tracking.
- Adding your wake-up quest.
- Laying out your three phases.

**Graphic**

Use an “assembly table” rather than a generic spinner. The chips from Screen 17 move into an illustrated plan map.

**Motion**

- Each input visibly travels into its row.
- Row resolves with actual value, not only a checkmark.
- Progress is tied to the sequence.
- Kobi moves attention from one row to the next.

**Reduce Motion**

Sequentially reveal the completed rows and wait at least long enough for the content to be understood.

---

## Screen 21 — Three-phase plan reveal

**Recommended headline:** Your starting plan is ready  
**Support:** Three phases, one next step at a time. Start with tonight; adjust as you learn.  
**CTA:** Review tonight’s plan

**Goal**

Deliver a credible, personalized structure.

**Hierarchy**

1. Personalized transformation direction.
2. Exact sleep window.
3. Three-phase path.
4. Tonight’s first habit emphasized.
5. Future milestones visually lighter.
6. Optional verified proof module.

**Graphic**

Use the expanded phase plan:

- **Reset:** start one wind-down cue and the chosen sleep window.
- **Stabilize:** practice the selected timing and wake action.
- **Keep it going:** repeat what feels workable and adjust from patterns.

**Motion**

1. Sleep window locks into place.
2. Tonight’s first habit illuminates.
3. Phase path draws.
4. Kobi arrives at day 1.
5. A restrained celebration settles into the static plan.

**Evidence**

If approved social proof exists, show one evidence-specific card below the plan. Never use placeholder testimonials, invented rating counts, or outcome claims.

---

## Screen 22 — Tonight-ready summary

**Recommended headline:** Tonight starts with one small step  
**Support:** At the selected bedtime, start the chosen habit. Tomorrow, Kobi will guide the selected wake-up quest.  
**CTA:** See Koala Plus options

**Goal**

Reduce the full plan to an immediately understandable first night and honestly lead into the paywall.

**Hierarchy**

1. Night-to-morning vertical timeline.
2. Bedtime.
3. First habit or sound.
4. Tracking state.
5. Wake time and quest.
6. CTA to offer.

**Graphic**

Use a specific first-night timeline inspired by Wayk’s plan clarity:

```text
11:15 PM  Start screen-free wind-down
11:30 PM  Begin Rain on Leaves
11:45 PM  Start sleep tracking
07:15 AM  Alarm + Book Object Hunt
Morning   One kind check-in
```

Values must reflect the actual user choices.

**Motion**

The timeline draws from bedtime to morning. Kobi travels along it and pauses at the first action.

**Trust**

Show actual permission and feature state. “Your setup choices are saved on this device.”

---

## Screen 23 — Koala Plus paywall

**Recommended headline:** Choose your Koala Plus access  
**Support:** Unlock the full plan, sleep tracking tools, Smart Wake, and guided challenges.  
**Eligible CTA:** Start [duration] free trial  
**Ineligible CTA:** Subscribe for [localized price]

**Goal**

Make the purchase decision transparent while continuing the plan story.

**Hierarchy**

1. Kobi with tonight’s plan in a premium night scene.
2. Clear offer headline.
3. Exact trial timeline.
4. Annual/other available plan selector.
5. Four outcome-oriented feature rows.
6. CTA.
7. Renewal disclosure.
8. Restore, Terms, and Privacy.
9. Loading, unavailable, and error states.

**Graphic**

Do not switch to an unrelated generic RevenueCat template. Carry the same night-to-morning art, typography, and personalized first action into the offer.

**Motion**

- Plan card continues from Screen 22 and docks into the paywall.
- Feature rows enter in sequence.
- Selected offer gets a restrained border and depth response.
- Purchase processing uses a calm state; no fake urgency timer.

**Required commercial copy**

“Free for [duration], then [localized price]/[period]. Auto-renews unless canceled in App Store settings.”

Show “No payment today” only when StoreKit confirms an eligible zero-price trial.

**Evidence**

Use social proof only when there is a dated, approved Koala testimonial, rating snapshot/storefront, or outcome report.

**Required controls**

- Restore purchases.
- Terms.
- Privacy.
- Dismiss or policy-compliant close behavior.
- Retry after loading or purchase errors.

---

# 6A. Long-form-only module details

These surfaces are added or separated in the 55-surface production inventory and therefore need their own art and behavior beyond the compact core modules above.

## Cinematic splash

- **Goal:** Establish calm and production quality without making a claim or asking for input.
- **Content:** KoalaSleep mark, sleeping Kobi, short line such as “Sleep better. Wake stronger.”
- **Graphic:** Full-bleed moonlit bedside composition with enough negative space for the mark.
- **Motion:** Kobi breathes, one star passes, the horizon warms slightly, then the mark and opening promise crossfade. Total duration should remain under two seconds and be immediately skippable in UI tests.
- **Difference from the promise:** Splash is brand and tone; the next screen owns the product proposition and CTA.

## Transformation direction

- **Goal:** Let the user picture direction before seeing the formal three-phase roadmap.
- **Content:** “What mornings feel like now” → “Your first repeatable action” → “What you’re working toward.”
- **Graphic:** Three editorial scenes connected by one continuous path. Personalize the first and last labels from Screens 4 and 5.
- **Motion:** The selected current-state label appears first, the chosen desired-morning label appears last, and Kobi places the first-action marker between them.
- **Guardrail:** Never label the final scene “Your result.” It is a direction, not a prediction.

## Routine style

- **Goal:** Decide how much structure the starting plan should contain.
- **Options:** Light touch, guided routine, structured routine.
- **Graphic:** Three mini evening timelines with increasing numbers of steps.
- **Motion:** Selecting a style expands its timeline and collapses the others.
- **Plan effect:** This choice determines whether the first plan shows one, two, or three wind-down actions. It must change downstream content or the question should be removed.

## Tracking trust and microphone permission

- **Goal:** Separate product value from sensitive access so the permission request never feels buried.
- **Content:** What stays on device, what the app estimates, deletion control, limited mode after denial.
- **Graphic:** A phone-shaped local-processing diagram with no cloud route.
- **Motion:** Audio features enter the device and resolve into anonymous pattern marks inside it.
- **Interaction:** The user taps a clear “Allow microphone” action that invokes the system prompt. Denial must show what remains available and allow onboarding to continue.

## Camera trust and permission

- **Goal:** Explain online object matching before the system camera prompt.
- **Content:** What is captured, where it is sent, whether it is stored, emergency stop, and Settings recovery after denial.
- **Graphic:** Four-step data path with plain labels; no generic padlock theater.
- **Motion:** Only animate after the disclosure has been on screen long enough to read. The image should visibly leave the phone only if that matches implementation.
- **Blocker:** Final copy requires confirmed retention, logging, deletion, model-improvement, and subprocessor behavior.

## XP and levels

- **Goal:** Make progression legible after the user has experienced a real preview success.
- **Content:** Real actions that award experience points, the actual amount for the preview, current level rule, and only verified unlocks.
- **Graphic:** One action chip moving into a large level ring with a small ledger underneath.
- **Motion:** The ring fills by the real awarded amount. A number rolls only once and VoiceOver announces the new total.
- **Fallback:** If levels have no product meaning beyond a number, merge this back into the progress-loop screen.

## Koala wellbeing

- **Goal:** Explain emotional feedback without creating fear that the user can hurt Kobi.
- **Content:** “Kobi reacts—never judges.” Show one strong-night response and one rough-night response.
- **Graphic:** Paired scenes with the same safe, cared-for Kobi. The difference is support posture and suggested next action.
- **Motion:** Strong night produces a small proud response; rough night produces a gentle soften-and-guide response.
- **Guardrail:** Do not show health loss, tears caused by the user, locked access, or recovery currency unless a carefully tested product system exists.

## Streaks and recovery

- **Goal:** Teach continuity without perfectionism.
- **Content:** What counts as a tracked-night streak, what happens after a missed night, and how the next useful action restarts momentum.
- **Graphic:** Seven-night strip with a visible gap and a clearly labeled return.
- **Motion:** The strip stops at the gap; Kobi places the next-action marker on the following night; the path continues.
- **Freeze gate:** Only introduce streak freezes when earning, storage, automatic use, manual use, expiry, timezone, and accessibility rules are implemented.

## 21-day milestones

- **Goal:** Make the program feel active after the static roadmap explanation.
- **Content:** Days 1, 7, 14, and 21, with examples tied to the selected goal and habit.
- **Graphic:** A personalized journey map. Day 1 contains the confirmed action; later milestones are lighter and clearly described as planned check-ins.
- **Motion:** Milestones illuminate in sequence, then return attention to day 1.
- **Difference from roadmap:** The roadmap explains the program model. This screen shows the user’s actual check-in points and chosen focus.

## Returning after a difficult night

- **Goal:** Pre-empt the moment most likely to cause churn.
- **Content:** One poor night does not erase prior actions; Kobi responds with one smaller next step.
- **Graphic:** Rough-night card folds down to reveal a kind interpretation and a single recovery action.
- **Motion:** Avoid a red failure state. The scene dims slightly, Kobi softens, then the next-action card becomes the brightest element.
- **Plan effect:** The selected support style should change Kobi’s wording on this screen and in the product.

## Verified social proof

- **Goal:** Add outside reassurance immediately before the user reviews their personal summary and commits.
- **Content:** Exactly one approved evidence type: testimonial, store rating snapshot, or measured outcome.
- **Graphic:** The evidence determines the art. Do not fabricate reviewer portraits, logos, ratings, or charts.
- **Motion:** Subtle entrance only. Evidence should feel credible, not like an ad carousel.
- **Fallback:** If no approved package exists, replace this surface with a short product-principles screen about privacy and non-judgment, or remove it.

## Commitment confirmation

- **Goal:** Reward the deliberate hold and create an emotional pause before plan assembly.
- **Content:** “You chose to keep returning.” One selected support-style message and one CTA.
- **Graphic:** Kobi at the day-1 marker with the lit path behind it.
- **Motion:** A restrained one-shot celebration, then stillness. This is a real screen in the long flow, but it should remain brief.

## Paywall 40 — Koala Plus value bridge

- **Goal:** Explain why the personalized plan needs Plus before showing price.
- **Content:** Tonight’s confirmed plan plus the paid capabilities that continue it: full tracking, Smart Wake, all sounds, and guided challenges.
- **Graphic:** Shared plan card from Screen 39 docking into a premium night environment.
- **Motion:** Use a shared-element transition so the user never feels dropped into a third-party template.
- **CTA:** “See trial details.”

## Paywall 41 — Trial timeline

- **Goal:** Make the free-trial sequence understandable before checkout.
- **Content:** Today, reminder date, trial-end/charge date, localized renewal price, cancellation location.
- **Graphic:** Calendar timeline with three or four dated nodes.
- **Motion:** Timeline draws once from today to renewal. Do not use countdown timers.
- **Data:** All dates, eligibility, periods, and prices come from StoreKit/RevenueCat.
- **CTA:** “Choose my plan.”

## Paywall 42 — Offer selection and checkout

- **Goal:** Let the user make the commercial decision with complete terms.
- **Content:** Available plans, trial eligibility, localized price and period, comparison, Restore, Terms, Privacy, and error states.
- **Graphic:** Plan cards above a concise feature comparison. Approved social proof may appear below, never as a substitute for terms.
- **Motion:** Selection gets a restrained depth/border response. Purchase processing is calm and reversible when StoreKit returns an error.
- **CTA:** Eligibility-aware trial or subscription copy.

---

# 7. Information hierarchy rules

## Screen-level hierarchy

Every onboarding screen should have:

1. One dominant question or statement.
2. One focal visual or interaction.
3. No more than one primary action.
4. Secondary trust copy placed next to the feature it qualifies.
5. A visible effect when the user makes a choice.

## Typography

- Display: 34 pt Avenir Next Heavy, reduced when necessary to avoid four-line headings.
- Question: 18–20 pt Demi Bold.
- Body: 16 pt Medium with comfortable line height.
- Supporting/trust: 13–14 pt Medium.
- CTA: 17 pt Demi Bold.
- Labels: 12 pt Demi Bold, uppercase only for short metadata.

Do not make every headline oversized. Reserve the largest display scale for the outcome promise, roadmap, Object Hunt promise, commitment, plan reveal, and paywall value bridge.

## Layout

- Use a 24 pt horizontal content gutter.
- Keep the bottom CTA stable across question screens.
- Editorial and reveal screens may break the standard card layout.
- Interactive diagrams should receive at least 35–45% of the available vertical space.
- Avoid placing a full card, large mascot, long headline, and long subtitle on the same screen.

## Progress

Replace `1/22` with chapter-based progress:

```text
Recognize → Personalize → Try it → Commit → Your plan
```

Show a thin chapter rail with the active chapter named for VoiceOver. Numeric position can remain available to accessibility without being the dominant visual.

---

# 8. Asset and animation production list

## Priority bespoke assets

| Asset | Used on | Format | Required states |
|---|---|---|---|
| Transparent Kobi master | All mascot screens | Rive | idle, listen, nod, point, soften, sleep, celebrate |
| Moon-to-morning hero | Promise, tonight-ready summary, paywall | Rive or layered PNG | night, transition, morning, static |
| Sleep-system orbit | 04 | Rive | old loop, interruption, new loop |
| Example sleep-pattern chart | 05 | Native SwiftUI | scatter, band draw, final |
| 21-day path | 06, 19, 21 | Rive or SwiftUI path | draw, milestones, day-1 arrival |
| Goal mini-scenes | 08 | Transparent PNG/Rive | four goal states |
| Blocker mini-scenes | 09 | Transparent PNG/Rive | six blocker states |
| Tracking privacy pipeline | 11 | Rive/SwiftUI | waveform, on-device transform, result |
| Morning comparison timeline | 12 | Native SwiftUI | current loop, interruption, Koala path |
| Object Hunt simulation | 13 | Existing native UI + art | selected, scanning, success, stopped |
| Sound environments | 14 | Layered PNG/Rive | rain, noise, forest, ocean, quiet |
| Progress-loop demo | 15 | Native/Rive | action, feedback, XP, next action |
| Challenge badge hero | 16 | Existing approved badge art | locked, preview, earned |
| Plan assembly table | 20 | Native SwiftUI + Kobi | five input placements |
| First-night timeline | 22 | Native SwiftUI | bedtime-to-wake draw |

## Rive artboard contract

- Transparent background.
- Stable Kobi scale and center point across states.
- Clean static frame at time zero.
- Named state machine inputs instead of numbered triggers.
- One-shot reactions return to idle.
- No baked text.
- No baked gradient or screen background.
- Reduce Motion can pause on a meaningful final frame.

Suggested input names:

```text
state_idle
state_listening
state_sleepy
state_resting
state_supportive
state_proud
trigger_nod
trigger_point
trigger_celebrate
trigger_soften
```

---

# 9. Trust, claims, and product gates

## Claims

- A 21-day program is acceptable; a guaranteed 21-day outcome is not.
- Use “designed to,” “can help,” “estimate,” and “pattern.”
- Do not promise to fix sleep forever.
- Do not state that the user will definitely get out of bed.
- Do not present sleep-stage estimates as medical measurements.

## Social proof

Do not ship a standalone social-proof page without one of:

- a dated, permissioned testimonial and release reference;
- a dated App Store rating/count snapshot with storefront;
- an approved measured outcome with cohort, dates, and report.

Until then, omit the module instead of showing placeholder proof.

## Object Hunt privacy

Before release, confirm:

- server and subprocessor retention;
- request logging;
- deletion behavior;
- whether images are used for model improvement;
- App Privacy disclosure;
- the exact emergency-stop behavior.

## Paywall

Price, billing period, introductory eligibility, and trial duration must come from StoreKit/RevenueCat. Do not bake prices into art.

## Account

Account creation should follow purchase or paywall dismissal only after the authentication backend, skip policy, sync fields, deletion behavior, and audio-sync decision are defined.

---

# 10. Build order

## Phase 1 — Structural and copy pass

1. Merge pain hook into morning reality.
2. Move attribution after the plan inputs, late in personalization.
3. Convert permissions to point-of-use requests.
4. Convert commitment confirmation into an animated state.
5. Replace risky claims and misleading CTAs.
6. Implement chapter-based progress.

## Phase 2 — High-value premium visuals

1. Opening hero.
2. Sleep-pattern explainer.
3. Three-phase path.
4. Object Hunt comparison and safe preview.
5. Personalized summary.
6. First-night timeline.

## Phase 3 — Mascot and motion

1. Transparent Kobi artboard.
2. Selection reactions.
3. Progress-loop animation.
4. Plan assembly.
5. Plan reveal celebration.
6. Reduce Motion coverage.

## Phase 4 — Monetization continuity

1. Carry the first-night plan into the paywall.
2. Add localized offer/trial timeline.
3. Add proper loading and error states.
4. Add verified proof only when approved.
5. Validate Restore, Terms, Privacy, and eligibility behavior.

---

# 11. Acceptance checklist

## Narrative

- [ ] Every screen has one documented psychological job.
- [ ] The flow moves recognition → hope → personalization → mechanism → commitment → plan → purchase.
- [ ] No adjacent screens repeat the same argument.
- [ ] Attribution does not interrupt the emotional arc.

## Personalization

- [ ] Goal, blocker, schedule, sound, and quest choices persist.
- [ ] The personalized summary shows those exact choices.
- [ ] The plan builder visibly uses those exact choices.
- [ ] The final plan and first-night timeline use actual values.
- [ ] Editing a summary row updates downstream screens.

## Visuals

- [ ] Each chapter uses a distinct composition family.
- [ ] Bespoke graphics replace emoji and generic symbols at hero moments.
- [ ] Kobi has a role on every screen where the mascot appears.
- [ ] No screen contains more than one competing focal visual.

## Motion

- [ ] Important choices produce visible consequences.
- [ ] One-shot reactions return to idle.
- [ ] Ambient loops do not compete with reading.
- [ ] All continuous motion stops under Reduce Motion.
- [ ] The hold interaction has an accessible alternative.
- [ ] Preview audio always has a persistent Stop control.

## Trust

- [ ] Claims use bounded, non-medical language.
- [ ] Example charts are visibly labeled as examples.
- [ ] Microphone processing copy matches implementation.
- [ ] Object Hunt online matching is disclosed before camera access.
- [ ] Social proof is omitted unless approved.
- [ ] Paywall terms come from live StoreKit/RevenueCat data.

## Accessibility

- [ ] Dynamic Type works without clipped CTA or hidden answer cards.
- [ ] VoiceOver describes visual diagrams in narrative order.
- [ ] Selection is communicated by more than color.
- [ ] Tap targets are at least 44 × 44 pt.
- [ ] Keyboard and system permission prompts do not trap navigation.
- [ ] Reduce Motion preserves comprehension and completion.

---

# Final product principle

KoalaSleep should not feel premium because every screen moves. It should feel premium because every choice is acknowledged, every animation explains something, every graphic makes the mechanism easier to understand, and the final plan could only belong to the person who just completed the setup.

The competitor lesson is:

- BitePal makes personalization emotionally visible.
- Wayk makes the mechanism and first-use plan operationally clear.
- KoalaSleep should combine those strengths with calmer language, stronger privacy, a kinder recovery model, and a mascot that guides rather than pressures.
