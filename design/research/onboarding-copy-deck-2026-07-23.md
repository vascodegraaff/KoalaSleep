# KoalaSleep onboarding copy deck

Date: 2026-07-23  
Scope: Todoist subtask 10, “Review and rewrite the complete onboarding copy”  
Source audited: the 22-step `OnboardingView` plus planned Todoist subtasks 01 and 07–18 and the standalone onboarding components currently in `Koala/Views/Onboarding/`.

## Copy principles

1. Give each screen one job.
2. Use the narrative once: pain → hope → personalization → mechanism → commitment → plan → transparent purchase choice.
3. Describe a 21-day **practice or plan**, never a guaranteed 21-day outcome.
4. Do not say Koala will “fix sleep forever,” make a person “actually up,” or create a biological effect.
5. Name example/demo data as example data.
6. Put privacy detail beside the feature that uses the data.
7. Make the CTA describe the next screen. A CTA that opens a paywall must say so.
8. Prefer “can help you notice” and “designed to” over clinical, causal, or guaranteed language.

## Recommended narrative and cut line

The current flow is already long at 22 screens. Adding every planned idea as a new page would push it past 30 screens before the paywall and account step. The recommended production sequence is:

1. Welcome/promise
2. Morning reality
3. Desired morning
4. Reframe
5. Pattern explainer
6. Three-phase roadmap
7. Meet and name the koala
8. Goal
9. Evening blockers
10. Schedule
11. Sleep tracking + on-device audio trust
12. Object Hunt explanation
13. Object Hunt selection + safe test
14. Wind-down sound
15. Progress loop
16. First challenge preview
17. Verified social proof, only when evidence exists
18. Support/commitment choice
19. Hold-to-commit
20. Brief confirmation
21. Point-of-use permissions still needed
22. Plan build
23. Personalized summary
24. Three-phase plan reveal
25. Tonight-ready summary
26. Transparent paywall
27. Account creation, only after the backend and skip policy are defined

Move attribution after the plan reveal or collect it later in Account. Use the native App Store rating prompt after a genuinely positive test or product moment; do not create another explanatory screen for it.

## Current 22 screens: replacement deck

| Current screen | Psychological job | Approved replacement headline | Approved support line | CTA | Trust/privacy note and claim status |
|---|---|---|---|---|---|
| 1. `promise` | Set a motivating, bounded direction | **Build a sleep rhythm that lasts** | A 21-day plan for calmer nights and easier mornings—one repeatable step at a time. | **Start my 21-day plan** | Replace every “fix your sleep forever” occurrence. A program can last 21 days; a lasting outcome cannot be promised. |
| 2. `painHook` | Make the struggle feel seen | **Mornings shouldn’t feel this hard** | Snoozing, oversleeping, or waking drained can turn the first hour into a scramble. | **Let’s change the pattern** | Prefer cutting this standalone page and letting screen 3 do the recognition work. If retained, remove the guilt-heavy quote card detail. |
| 3. `morningReality` | Identify the user’s current wake-up pattern | **What usually happens when your alarm rings?** | Choose the answer that feels most like you. | **Continue** | No claim note. Keep answers behavioral, not diagnostic. |
| 4. `emotionalCost` | Define the desired emotional payoff | **What would you like back in your mornings?** | Choose everything that matters to you. | **This matters to me** | Reframe from loss amplification to user-owned motivation. |
| 5. `reframe` | Replace shame with a solvable mechanism | **This isn’t a willpower problem** | Half-asleep habits run on autopilot. Koala helps you change the steps around bedtime and wake-up. | **Show me how** | Remove “willpower is weakest,” an unsupported scientific assertion. Loop-card labels: **Wind-down cue → Tracked night → One wake-up action**. Closing line: “After each night, start with one clear next step.” |
| 6. `roadmap` | Make the plan finite and understandable | **One rhythm, built in three phases** | Reset the loop, stabilize your timing, then practice what works. | **See my starting point** | Phase labels should be **Reset / Stabilize / Keep it going**. “Lock it in” overstates permanence. |
| 7. `meet` | Bond with a non-judgmental guide before naming it | **Meet your sleep partner** | Your koala notices small wins, keeps the next step clear, and never shames a rough night. | **Name my koala** | Card: “Good night or messy night, you’ll always get a kind next step.” Field prompt: **What should we call your koala?** Helper: “You can change this later.” |
| 8. `goal` | Choose the plan’s first emphasis | **What’s the first change you want to feel?** | \(displayName) will use this to shape your starting plan. | **Use this goal** | Replace “What should your reset fix first?” Do not promise the selected outcome. |
| 9. `blockers` | Choose a realistic first habit | **What gets in the way at night?** | Choose all that sound familiar. Your answers shape the first habit in your plan. | **Personalize my plan** | “Shape” is accurate; do not imply a clinical assessment. |
| 10. `attribution` | Collect optional channel attribution | **How did you find Koala?** | Optional. Your answer helps us understand what brought you here. | **Continue** when selected; **Skip for now** when empty | Keep: “Only the selected source category is sent to analytics. Anything you type stays on this device.” Move this page out of the emotional arc, ideally after plan reveal or into Account. |
| 11. `schedule` | Turn intent into tonight’s concrete window | **Choose a realistic sleep window** | Set tonight’s bedtime and tomorrow’s wake time. You can change both later. | **Use these times** | The displayed duration is a user-selected window, not a sleep recommendation or promised time asleep. Label it **Sleep window**, not “goal,” unless clinical/age logic is added. |
| 12. `sleepTracking` | Explain why tracking is useful | **Turn nights into useful patterns** | After a few tracked nights, Koala can help you notice timing and sound patterns—without grading you. | **See what Koala tracks** | Trust line: **Sleep audio is saved and analyzed on this device. You can delete it from Koala.** Preserve “estimate” language for stages, snoring, talking, or restlessness. |
| 13. `questIntro` | Explain the distinctive wake-up mechanism | **Give sleepy-you one clear task** | When the alarm rings, Object Hunt asks you to find a familiar item before finishing the wake-up flow. | **Choose my object** | Add: “An emergency stop is always available.” Remove “an alarm you can’t dismiss” and “actually up”; both overstate behavior. |
| 14. `questPreview` | Let the user choose and safely experience the quest | **Choose your wake-up object** | Pick something away from bed, then try a safe preview. | First: **Allow camera and try the book quest**. After preview: **Keep this object**. Denied: **Open Camera Settings**. | Required disclosure: **Object Hunt sends the photo you take to Koala’s online object-matching service. It is not added to your photo library.** Retention/subprocessor wording needs privacy review before release. |
| 15. `sleepAid` | Choose tonight’s wind-down cue | **What helps you shift into wind-down?** | Choose a sound for tonight—or choose no sound. | **Use this sound** | Replace “cue your brain that the day is done,” which makes an unnecessary causal claim. |
| 16. `commitment` | Choose the desired accountability tone | **How should \(displayName) support you?** | Choose the tone that will help you return after a rough night. | **Choose this support** | This screen chooses support style; it should not also ask for the 21-day promise. |
| 17. `commitmentLock` | Make one achievable commitment | **Make a promise you can keep** | Hold to commit to returning—not to sleeping perfectly. | Hold control: **Hold to commit**. After completion: **Keep my promise**. | Promise card: “For 21 days, I’ll follow the next small step and begin again after rough nights.” |
| 18. `commitmentConfirmed` | Reward the action without repeating the whole pitch | **You chose to keep returning** | That is the whole promise: notice, adjust, and try again tomorrow. | **Put my plan together** | Keep the selected support-style message. This can be a two-second transition into plan building instead of a full dwell screen. |
| 19. `permissions` | Explain remaining access in plain language | **Choose what Koala can use** | Each permission powers a feature you selected, and you can change access in Settings. | **Review permissions** | Microphone: “Records sleep audio on this device.” Notifications: “Sends bedtime and wake reminders.” Camera: “Captures one Object Hunt photo for online matching.” Camera should not be requested twice; prefer point-of-use requests. Do not imply all permissions are granted when the app advances after denial. |
| 20. `buildingPlan` | Turn supplied choices into anticipation | **Putting your plan together** | \(displayName) is combining your goal, schedule, wind-down choice, and wake-up quest. | None; automatic transition | Rows: **Setting your sleep window / Choosing your first habit / Preparing on-device sleep tracking / Adding your wake-up quest / Laying out your three phases**. Replace “calculating” and “every answer” if much of the plan is static. |
| 21. `planReveal` | Show a credible starting structure | **Your starting plan is ready** | Three phases, one next step at a time. Start with tonight; adjust as you learn. | **Review tonight’s plan** | Remove the repeated “fix your sleep forever.” Clearly label anything illustrative, such as future milestones, as a plan rather than a predicted result. |
| 22. `ready` | Reduce the plan to tonight’s first action | **Tonight starts with one small step** | At \(bedtime), start \(firstHabitOrSound). Tomorrow, \(displayName) will guide your wake-up quest. | **See Koala Plus options** if a hard paywall opens; otherwise **Start tonight’s plan** | Current **Start day one** is misleading because it opens the required paywall. Replace “Track sleep: On” with actual permission/feature state. Trust footer: “Your setup choices are saved on this device.” |

### Current option-copy cleanups

- Goal **Fall asleep faster** → **Settle into sleep more easily**; support: “Build a calmer, more consistent wind-down.” This avoids promising latency improvement.
- Goal **Wake up easier** → **Make wake-up feel less automatic**; support: “Use one wake time and a clear first action.”
- Goal **Fix my schedule** → **Make my timing more consistent**; support: “Practice a steadier bedtime and wake time.”
- Goal **Understand sleep quality** → **Understand my nights**; support: “Notice timing and sound patterns over time.”
- Morning option **Even loud alarms stop registering** → **I often don’t notice the first alarm.**
- Avoid the value judgment in **No stack of backup alarms**; use **One planned wake-up flow**.
- Use **Experience points (XP)** on first mention; use **XP** afterward.

## Planned screens and features

| Planned item | Psychological job | Implementation-ready headline | Support line | CTA | Trust, evidence, or product dependency |
|---|---|---|---|---|---|
| 01. Welcome/splash | Create a calm first impression | **Sleep a little kinder** | Build a rhythm for calmer nights and easier mornings. | **Get started** | If this screen ships, merge it with current `promise`; two opening promises are redundant. Keep the 21-day framing on the next roadmap, not both screens. |
| 07. Sleep-pattern explainer | Establish credible, non-clinical value | **Look for patterns, not perfect scores** | After a few tracked nights, similar bedtimes can reveal a rhythm worth repeating. | **Use patterns, not pressure** | Persistent note: **Example week—not your data or a medical measurement.** The existing `OnboardingSleepPatternExplainer` is safe if this note remains visible. Place after `reframe`, before `roadmap`. |
| 08. Verified social proof | Add external reassurance | Evidence-specific. Suggested frame only: **Real routines, shared honestly** | Show exactly one approved testimonial, rating snapshot, or measured outcome. | **Build my plan** | **Blocked until a dated, approved Koala evidence package exists.** Always display storefront/cohort/source disclosure. Omit the page entirely instead of using placeholder proof. |
| 09A. Progress loop | Explain why small actions are rewarded | **Tiny wins make progress visible** | Complete a useful action, earn experience points, and see what opens next. | **Show me my first win** | Existing `OnboardingProgressLoopExplainer` should say “Example progress loop” visibly, not only to VoiceOver. Keep displayed XP synchronized with production rules. |
| 09B. XP and levels | Make progression legible | **Every useful action counts** | Tracking, check-ins, and completed wake-up missions can earn XP toward your next level. | **See what levels unlock** | Do not promise an unlock until level rewards are defined. Current code defines XP and levels, but not meaningful level unlocks. Merge with 09A unless concrete unlocks ship. |
| 09C. Hearts / koala wellbeing | Explain the mascot reaction without punishment | **\(displayName) reacts—never judges** | Your koala can celebrate progress and offer a gentler next step after a rough night. | **Keep it kind** | No hearts/wellbeing mechanic was found in the audited progression code. Do not claim hearts, health loss, access loss, or recovery behavior until implemented. Prefer merging this principle into `meet`. |
| 09D. Streaks / freezes | Reduce fear of breaking a streak | **A missed night isn’t the end** | Your next useful action starts momentum again. | **Keep going** | No streak-freeze mechanic was verified in the audited progression code. Cut this screen until behavior, freeze earning, expiry, and accessibility are specified. Never sell a freeze as protection from shame. |
| 09E / 09.5. Badges and challenges | Make the first optional goal concrete | **Know what you’re working toward** | Each challenge shows the action, progress, and unlock condition before you begin. | **Choose my first challenge** | Only show challenges with real, deterministic unlock rules. Existing badge art/descriptions are not proof that achievement unlocks are wired. |
| 09F. 21-day journey | Reinforce phase progression | **Your plan changes as your rhythm grows** | Reset the loop, stabilize your timing, then keep practicing what works. | **See my phases** | Merge into `roadmap` or expanded `planReveal`; do not add a second journey page. |
| 09G. Return after a difficult night | Protect motivation | **Rough nights still count** | Notice what happened, take the next small step, and begin again tonight. | **I can return tomorrow** | Merge into `commitment` and `commitmentConfirmed`; it is the same psychological job. |
| 11. Personalized summary / koala story | Prove the setup listened | **Here’s what \(displayName) heard** | You want \(goal), and \(firstBlocker) is the first pattern your plan will work around. | **Turn this into my plan** | Card rows: **Sleep window / First habit / Wind-down sound / Wake-up quest**. Footer: “Based only on the choices you made in this setup.” Place before plan build or use as the first reveal state. |
| 12. Transformation graphic | Help the user picture direction without predicting success | **From rough mornings to a repeatable rhythm** | Your plan moves from one small reset to a routine you can keep practicing. | **See the path** | Label the destination **What you’re working toward**, not **Your result**. Personalize from chosen pain and desired morning; never show fabricated before/after metrics. |
| 13. Expanded goal-plan/data graphic | Make the plan actionable | **Your starting plan, phase by phase** | Tonight sets the baseline. Each phase keeps what works and adjusts what doesn’t. | **Review tonight** | This replaces, rather than follows, current `planReveal`. Phase cards: **Reset—start one wind-down cue; Stabilize—practice the chosen window and wake action; Keep it going—repeat what feels workable.** “What Koala notices” must use estimate/pattern language. |
| 14. Stronger 21-day challenge | Make commitment achievable | Use current revised roadmap + commitment copy | Use current revised support lines | Use current revised CTAs | Do not add another screen. This task should update the existing roadmap, commitment choice, hold, and confirmation. |
| 15. Safe test alarm | Deliver a positive, reversible proof moment | **Try your wake-up plan safely** | Hear your selected alarm and practice Object Hunt. This preview will not schedule an alarm. | **Start safe preview** | Persistent controls: **Stop preview** and **Lower volume first**. Success: **Preview complete** / “You heard the alarm and tried the quest. No alarm was scheduled.” / **Use this setup**. Disclose online photo matching before the camera opens. |
| 16. App Store rating request | Ask only after earned value | No custom onboarding headline | Let Apple’s native prompt supply the wording. | System-managed | Do not add a pre-prompt or required page. Trigger once after safe-test success or a later real positive outcome, respect Apple frequency limits, and never gate progress. |
| 17. Paywall | Make the purchase decision transparent | **Choose your Koala Plus access** | Unlock the full plan, sleep tracking tools, Smart Wake, and guided challenges. | Eligible free trial: **Start \(duration) free trial**. Otherwise: **Subscribe for \(localizedPrice)**. | Immediately below CTA: **Free for \(duration), then \(price)/\(period). Auto-renews unless canceled in App Store settings.** Show **No payment today** only when StoreKit confirms an eligible zero-price trial. Verified stories remain blocked on approved evidence. Keep Restore, Terms, Privacy, loading, unavailable, and error states. |
| 18. Account creation | Explain the value of identity after purchase | **Keep your plan with you** | Sign in to recover your subscription and setup on another device. | **Continue with Apple** / **Continue with Google** / **Not now** if allowed | **Blocked on backend and skip policy.** State exactly what syncs, where data is stored, deletion controls, and whether sleep audio ever syncs. Do not promise cross-device plan recovery until implemented. |
| 19. First Home empty state | Carry the promise into action | **Tonight’s plan is ready** | Start \(firstHabit) at \(bedtime), then begin tracking when you get into bed. | **Open tonight’s plan** | Skeleton state accessibility label: “Loading tonight’s plan.” Do not display fake sleep data. |

## Visual-dependent copy briefs

### Opening welcome

- One focal composition: mascot in a quiet transition from moonlit bedside to soft morning light.
- No 21-day numbers baked into art; the roadmap owns the duration.
- Clean first frame must support the two-line hierarchy “Sleep a little kinder” / “Build a rhythm for calmer nights and easier mornings.”

### Sleep-pattern explainer

- Show seven clearly labeled **example** bedtime marks clustered around a time band.
- Chart title in UI: **Example week**.
- Do not show a sleep score, sleep stages, medical ranges, percentage improvement, or user avatar.
- Caption must remain attached to the chart: **Example times—not your data or a medical measurement.**

### Verified social proof

- The evidence type determines the art. Do not generate a reviewer likeness or bake a quote, rating, number, Apple logo, or source badge into the asset.
- Master: 1536 × 1536 transparent; meaningful art inside 1260 × 1260.
- Optional Rive `SocialProof`: 2.8–3.6 seconds; one blink/breath, 8–12 px supporting drift, clean static first frame for Reduce Motion.
- Testimonial: mascot holding one message card. Rating: mascot beneath five abstract star lights. Outcome: mascot moving toward sunrise over three stepping stones.

### Progress loop

- The animation order must match the sentence order: **small action → immediate feedback → XP/level movement → next action**.
- Every numeric value is labeled **Example** unless it is calculated from production rules.
- Reduce Motion shows the final state with the same accessible explanation.

### Transformation

- Three columns or one left-to-right path: **What mornings feel like now → Your first repeatable action → What you’re working toward**.
- Personalize only the text labels from selected answers.
- Do not show a rising medical chart, sleep-score improvement, guaranteed time saved, or “before/after” photo treatment.

### Expanded plan reveal

- Three equal phase cards: **Reset / Stabilize / Keep it going**.
- Always show the user-controlled values: bedtime, wake time, first habit, selected sound, and quest.
- Put “Koala can help you notice” above estimated pattern outputs.
- Keep future milestones visually lighter than tonight’s confirmed action so the UI does not present them as completed results.

### Safe alarm preview

- Preview chrome must visibly say **PREVIEW—NO ALARM SCHEDULED**.
- A high-contrast **Stop preview** control remains on screen throughout audio playback and the quest.
- Before playback: volume guidance. Before camera: online object-matching disclosure.
- Success animation may celebrate completing the preview, not waking success or future adherence.

## Highest-priority surgical replacements

1. Replace **“Fix your sleep forever in 21 days”** and the repeated plan-reveal version. This is the clearest guarantee/medical-adjacent risk.
2. Replace ready CTA **“Start day one”** with **“See Koala Plus options”** while it opens a hard paywall.
3. Rewrite Object Hunt to disclose online photo matching and remove **“can’t dismiss”**, **“actually up”**, and the incomplete **“Photos are checked, not saved.”**
4. Replace **“willpower is weakest”** and **“cue your brain”** with behavioral, non-causal language.
5. Move optional attribution out of the personalization arc.
6. Merge the opening splash and current promise; cut or merge `painHook`.
7. Merge the seven planned gamification pages into progress loop + first challenge; reuse roadmap and commitment for journey/recovery. Do not ship hearts or freezes before mechanics exist.
8. Make plan build and plan reveal describe the actual degree of personalization; avoid “calculating every answer.”
9. Use point-of-use permission requests and copy that remains true if access is denied.
10. Keep social proof absent until evidence exists, and keep App Store rating request system-native and non-blocking.

## Screens to cut or merge

- **Cut/merge `painHook`** into `morningReality`; the two screens currently repeat recognition.
- **Merge welcome splash + `promise`** into one opening promise.
- **Move `attribution`** after plan reveal or to Account.
- **Merge gamification XP/levels** into the existing progress-loop explainer.
- **Merge gamification 21-day journey** into roadmap/plan reveal.
- **Merge difficult-night recovery** into commitment and confirmation.
- **Cut hearts/wellbeing and streak-freeze explainers** until real mechanics exist.
- **Convert `commitmentConfirmed`** into a brief transition if completion time becomes a problem.
- **Replace current `planReveal`** with the expanded three-phase goal-plan graphic; do not stack both.
- **Do not add a custom App Store rating screen.**

## Blocking publication gates

No clarification is needed to apply the safe copy above. These pages remain blocked until their underlying facts are supplied:

1. **Social proof:** one dated, approved Koala testimonial/release, App Store rating snapshot/storefront, or measured outcome report.
2. **Camera trust copy:** confirmed server/subprocessor retention, logging, deletion, and App Privacy disclosure for the Cloudflare/Gemini object-matching path.
3. **Paywall:** live StoreKit/RevenueCat localized price, period, and introductory eligibility; “no payment today” must be conditional.
4. **Account:** chosen authentication/backend, exact synced fields, deletion/recovery behavior, audio-sync decision, and whether skip is permitted.
5. **Gamification:** hearts, streak freezes, challenge unlocks, and level rewards need implemented mechanics before explanatory copy can promise them.

## Audit note unrelated to copy

At the time of the read-only audit, concurrent edits left duplicate `case .commitment:` branches in `advance()` and duplicate `case .steady:` branches in `SleepCommitmentStyle.symbol`. These are compile blockers but were not edited here because `OnboardingView.swift` was explicitly shared/read-only for this subtask.
