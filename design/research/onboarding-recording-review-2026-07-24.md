# KoalaSleep Onboarding Recording Review

Date: 2026-07-24  
Source: `/Users/vascodegraaff/Downloads/RPReplay_Final1784886480.MP4`  
Duration: 10:26.9  
Scope: transcription, screen mapping, and implementation planning only

## Method

- Split the narration into 11 timestamped audio chunks.
- Transcribed the chunks locally with Whisper Large V3 Turbo.
- Split the recording into 125 timestamped UI frames at five-second intervals.
- Pulled exact frames for comments that landed close to screen transitions.
- Matched each spoken comment to the live `OnboardingStep` route and visible screen title.

The alarm-and-quest rehearsal from approximately `04:00` to `05:00` contains loud app audio and no reliable spoken design instruction. The speech model hallucinated repeated words in that interval, so those results are intentionally excluded.

## High-level read

The recording points to four systemic problems:

1. **The opening moves into explanation before the problem is established.**
2. **The shared onboarding shell makes nearly every screen vertically scrollable, even when it should be a fixed composition.**
3. **The progression, commitment, premium, account, and community chapters contain too many overlapping explanations.**
4. **The paywall is previewed, apparently bypassed, and then shown much later after account and league setup, so the purchase sequence is hard to understand.**

The current code contains 53 `OnboardingStep` cases. The feedback is not simply “make it shorter”: the beginning needs more deliberate storytelling, while the second half needs consolidation.

## Screen-linked transcript

### Entry and opening story

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `00:02–00:04` | “Transform into a morning person in 21 days” / `.promise` | “Okay, I like the screen, it’s good.” | Keep the landing screen direction. |
| `00:04–00:37` | Landing account sheet / `OnboardingEntrySheet.signIn` | “Let’s check if sign-in and create account works… Okay, that does not work… again doesn’t work.” | Both Google and Apple entry sign-in paths failed and need end-to-end repair. |
| `00:44–00:50` | “Mornings shouldn’t feel this hard” / `.painHook` | “This needs to look different. Should be an animation or something.” | Redesign the first pain screen around purposeful motion. |
| `00:52–01:06` | “Mornings shouldn’t feel this hard” → “The same loop keeps repeating” / `.painHook`, `.morningLoop` | “There’s no introduction to the problem at all… we go too quickly into this.” | Add a clearer problem introduction and slow the opening narrative before mechanism education. |
| `01:10–01:16` | “It’s biology, not laziness” → “Change the loop, not your personality” / `.reframe`, `.loopTransformation` | “This needs a nicer graphic. Maybe a little bit of text.” | Replace generic cards with a stronger mechanism graphic and concise supporting copy. |
| `01:22–01:24` | “Look for patterns, not perfect scores” / `.sleepPattern` | “I’m not a fan of this graph.” | Replace the seven-bar example graph. |
| `01:30–01:39` | `.sleepPattern` → “Three weeks to a sleep rhythm that sticks” / `.roadmap` | “I don’t like that you can scroll up and down on these screens… let’s fix this so we can’t scroll up and down.” | Fixed-composition onboarding screens must not bounce or scroll vertically. |
| `01:46–01:48` | “Meet your sleep partner” / `.meet` | “This should be centered.” | Center the mascot composition vertically and optically. |
| `01:52–01:56` | “Name your sleep partner” / `.nameKoala` | “I also feel like it’s not fully HD, but I’m not 100% sure.” | Audit the Koala asset/rendering scale. This was explicitly uncertain. |

### Questionnaire and setup

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `02:09–02:11` | “What happens when your alarm rings?” / `.morningReality` | “There should also be haptics.” | Add consistent selection haptics to questionnaire answers. |
| `02:44–02:49` | “What should your 21-day reset fix first?” / `.goal` | “I don’t know why this is pre-selected.” | Start with no selected goal and keep the CTA disabled until the user chooses. |
| `03:14–03:23` | “Build your perfect routine” / `.schedule` | “I’m not sure if I even need the screen. This is a bit buggy and you shouldn’t be able to scroll.” | Treat screen removal as a product decision; regardless, fix its interaction bugs and accidental scrolling. |
| `03:41–03:44` | “Choose your wake-up sound” / `.alarmSound` | “The alarm should be louder.” | Increase preview volume while retaining a safe cap. |

### Quest rehearsal

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `04:00–05:00` | `.questIntro`, `.questChoice`, `.questPreview`, alarm rehearsal, Make the Bed camera | No reliable spoken instruction over the alarm and quest audio. | The test flow itself completed successfully. Do not turn transcription artifacts from this interval into tickets. |
| `05:09–05:17` | Return from rehearsal → `.firstAchievement` | “Nice. So the alarm works good. There was some small UI thing that I feel like we needed to fix.” | Alarm/quest function passed. The “small UI thing” was not specified and needs reproduction before becoming a ticket. |

### Progression and retention education

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `05:18–05:25` | “Achievement earned” / `.firstAchievement` | “This is a nice screen. I really like this, but there should be some animation and let’s use a graphic on this.” | Keep the screen; add a real reward graphic and earned-state animation. |
| `05:27–05:34` | “Your first XP moves you up” / `.xpLevels` | “Nice, this looks good, but we need to add an animation.” | Animate XP entering the meter and the league unlock. |
| `05:34–05:39` | `.xpLevels` | “Let’s make sure the league names are consistent.” | Use one league name source across onboarding, Home, and League. |
| `05:41–05:44` | “Wake up knowing what happened” / `.sleepTracking` | “I don’t like this here, it doesn’t look so nice.” | Redesign the sleep-tracking value screen. |
| `05:54–05:56` | “Your room stays private” / `.trackingTrust` | “I’m not sure if we need this screen.” | Candidate for removal or consolidation into in-context permission priming. |
| `06:00–06:12` | “Hearts show recent recovery” / `.recoveryHearts` | “It’s weird that we introduce hearts now when we introduced the koala earlier. And this is way too long.” | Introduce the heart mechanic with the mascot or remove it; shorten this chapter. |
| `06:16–06:20` | “A missed night isn’t the end” / `.sleepStreak` | “Let’s remove the thing about streaks. I think users understand it enough.” | Remove the dedicated streak explainer. |
| `06:21–06:33` | `.sleepStreak` transitioning to `.badges` | “We do need a screen about why habit tracking and gamification helps users stick to the app.” | Replace the streak explainer with one concise habit/gamification rationale screen. |
| `06:38–06:48` | “Your first badge” / `.badges` | “This is not that good… no context and nothing related to the achievements.” | Rebuild the badge screen around the achievement the user actually earned. |
| `06:51–07:00` | `.badges` | “We should make the badge the first object scan after they do the morning quest—quest, sorry.” | First badge should be tied to the first successful object scan after the morning quest. |
| `07:05–07:17` | “Your 21-day practice” / `.milestones` | “This animation is nice, but it should be able to move left and right, and the text again takes up too much of the screen. This is like a text wall. This is bad.” | Keep the checkpoint animation, make the timeline motion horizontal, and cut the copy significantly. |
| `07:24–07:40` | “Built around returns, not perfect streaks” / `.socialProof` | “Let’s update the copy here… It should just be some testimonials.” | Convert this screen to concise, verified testimonial cards. |
| `07:49–07:53` | “Here’s what Kappy heard” / `.personalizedSummary` | “We can remove the screen. It doesn’t add any value.” | Remove the personalized summary screen from the route. |

### Commitment, plan, and rating

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `07:56–07:58` | “Will you give yourself 21 days?” / `.commitment` | “I’m not sure if I like the screen.” | Product/design review required; no definite remove decision was given. |
| `08:07–08:09` | “Sign your 21-day promise” / `.commitmentLock` | “We shouldn’t be able to scroll here.” | Make the signature screen fixed-height and non-scrollable. |
| `08:28–08:35` | “Your 21-day sleep reset is ready” / `.planReveal`, App Store review prompt | “The rating popped up here. Maybe let’s have some testimonial and then ask for the rating right after.” | Put a real testimonial immediately before the system review request; do not interrupt the plan reveal unexpectedly. |
| `08:45–08:48` | “Tonight is day one” / `.ready` | “I don’t like the screen here. Again, too much text.” | Reduce the final-plan copy and make the personalized plan the visual focus. |

### Premium, account, community, and final paywall

| Time | Screen / live route | Clean transcript | Backlog interpretation |
|---|---|---|---|
| `08:50–09:09` | “Keep your whole plan working together” / `.premiumBridge` | “The scroller at the top… we should split this up into sections before the paywall. It should fill up like two or three different times and not have one long one. And again, text going way over the scroll view.” | Replace the one long premium bridge with 2–3 focused value screens and remove footer/content overlap. |
| `09:14–09:18` | “Your complete reset is unlocked” / `.purchaseSuccess` | “And I don’t know where…” | Incomplete sentence, but it coincides with the flow continuing as though purchase succeeded; investigate routing. |
| `09:28–09:31` | “Create an account” / `.accountProvider` | “Okay, this is also broken.” | Post-purchase Apple/Google authentication is broken too. |
| `09:40–09:42` | “What’s your first name?” / `.profileIdentity` | “Okay, weird, but all right.” | Soft usability note only; no concrete change requested. |
| `09:47–09:50` | “Your sleep stays yours” / `.privacy` | “Let’s remove this. We don’t need it.” | Remove the dedicated post-account league privacy screen; retain essential disclosure in the league opt-in UI. |
| `10:00–10:08` | “You’re on the leaderboard” / `.leaguePreview` | “I’m not sure if this makes sense since we introduced the leaderboard earlier already, and I don’t know where the paywall is.” | Remove duplicate league education and repair the purchase/account/community ordering. |
| `10:10–10:15` | StoreKit paywall | “This is super strange. The paywall pops up here. Makes no sense.” | Show the real paywall directly after its premium value build-up, before post-purchase account/community setup. |
| `10:19–10:25` | Paywall → Home | “Quite a bit of work we have to do. But all right.” | Closing summary, no additional ticket. |

## Confirmed backlog

### Functional blockers

1. Repair Apple and Google authentication from both the landing sheet and post-purchase account screen.
2. Repair paywall routing so purchase success cannot appear before StoreKit confirms entitlement.
3. Move the real paywall directly after the premium value sequence.
4. Add questionnaire haptics.
5. Remove default goal selection.
6. Increase alarm preview volume within the safe preview limit.
7. Make league naming consistent everywhere.

### Shared layout defects

1. Stop making every normal onboarding screen vertically scrollable.
2. Define scrolling per route: fixed composition by default, explicit scrolling only for genuinely long content.
3. Prevent sticky CTAs from covering or clipping screen content.
4. Audit Dynamic Type and smaller-device fit after the fixed layouts are introduced.

### Definite screen changes

1. Strengthen the problem introduction before the mechanism story.
2. Add purposeful motion to the first pain screen.
3. Replace generic mechanism graphics and the sleep-pattern graph.
4. Center the mascot-introduction screen.
5. Add achievement and XP animations.
6. Redesign the sleep-tracking value screen.
7. Remove the dedicated streak explainer.
8. Add one concise “why habits and gamification work” screen.
9. Rebuild the first badge around the first successful morning-quest object scan.
10. Make the 21-day timeline horizontal and reduce its copy.
11. Replace the social-proof placeholder with verified testimonials.
12. Remove “Here’s what Kappy heard.”
13. Place a testimonial directly before the App Store review request.
14. Reduce copy on “Tonight is day one.”
15. Split the premium value build-up into 2–3 focused screens.
16. Remove the dedicated post-account “Your sleep stays yours” screen.
17. Consolidate duplicate leaderboard education.

### Decisions still needed

1. Remove or redesign “Build your perfect routine.”
2. Remove or consolidate “Your room stays private.”
3. Decide whether hearts remain a real product mechanic and, if so, introduce them earlier.
4. Keep, redesign, or remove “Will you give yourself 21 days?”
5. Decide the final visual treatment for “Name your sleep partner”; the HD concern was tentative.
6. Reproduce the unspecified “small UI thing” seen after the alarm test before creating a ticket.

## Recommended one-by-one execution order

### 1. Stabilize the funnel

1. Fix Apple/Google authentication.
2. Fix entitlement and paywall routing.
3. Add route-level UI tests for landing auth, premium bridge → paywall, purchase success, account, and Home.

### 2. Fix the shared onboarding shell

1. Add a per-step scrolling policy.
2. Make fixed screens use the available height without bounce.
3. Keep CTA content-safe on small iPhones and at larger Dynamic Type sizes.
4. Snapshot every route before touching individual screen art.

### 3. Fix questionnaire interactions

1. Remove goal preselection.
2. Add consistent haptics.
3. Fix or remove the schedule builder.
4. Increase safe alarm preview volume.

### 4. Rebuild the opening story

1. Introduce the morning problem clearly.
2. Add the pain-hook animation.
3. Replace the mechanism graphics and graph.
4. Polish mascot centering and asset fidelity.

### 5. Rebuild the post-quest reward sequence

1. Animate the earned achievement.
2. Animate XP and standardize league naming.
3. Redesign the sleep-tracking value screen.
4. Decide the privacy/heart mechanics.
5. Replace streak education with habit/gamification education.
6. Tie the first badge to the real morning-quest object scan.

### 6. Compress proof and commitment

1. Shorten and animate the 21-day milestone screen.
2. Replace placeholder proof with verified testimonials.
3. Remove the personalized summary.
4. Decide the 21-day commitment screen.
5. Fix the signature screen layout.
6. Move the rating request after proof.

### 7. Rebuild the monetization handoff

1. Simplify “Tonight is day one.”
2. Build 2–3 short premium value screens.
3. Present the paywall immediately.
4. Only after confirmed purchase: account creation, optional league opt-in, notifications, Home.
5. Remove duplicate privacy and leaderboard explanations.

## Recommended first implementation task

Start with **authentication and funnel routing**, not visual polish. The recording shows the same account failure at both ends of onboarding and a paywall sequence that can appear bypassed. Until those are deterministic, visual iteration on later screens will keep exercising an invalid journey.

After that, the highest-leverage UI task is the **per-step scrolling policy** in the shared onboarding shell because it resolves the repeated scrolling and clipping complaints across many screens at once.

## Primary code locations

- `Koala/Views/OnboardingView.swift`
- `Koala/Views/Onboarding/OnboardingRewardPremiumChapterViews.swift`
- `Koala/Views/Onboarding/OnboardingXPLevelsExplainer.swift`
- `Koala/Views/Onboarding/OnboardingRecoveryHeartsExplainer.swift`
- `Koala/Views/Onboarding/OnboardingSleepStreakExplainer.swift`
- `Koala/Views/Onboarding/OnboardingBadgesChallengesExplainer.swift`
- `Koala/Views/Onboarding/OnboardingTwentyOneDayJourney.swift`
- `Koala/Views/Onboarding/PersonalizedPlanStoryView.swift`
- `Koala/Views/Onboarding/OnboardingAccountCommunityChapterViews.swift`
