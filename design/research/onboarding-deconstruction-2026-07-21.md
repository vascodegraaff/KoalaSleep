# KoalaSleep Onboarding Deconstruction

Date: 2026-07-21

References reviewed:

- Wayk: 38 onboarding-to-plan screens from `design/app-flow/wayk-2026-07-18`.
- KoalaSleep Figma file `fZtHtyy2ivrIs79yoYxtdt`, page `App Flow - KoalaSleep`.
- BitePal onboarding and plan-generation flow in `design/bitepal-flow`.
- AbsMaxx onboarding and plan reveal in `design/app-flow/absmaxx-flow-manifest.json`.

## What Wayk is doing, step by step

| # | Screen | Why it exists |
|---:|---|---|
| 1 | Become a morning person | Opens with an identity transformation, not a feature. |
| 2 | Stop hitting snooze | Names the pain and promises a simple mechanism: one alarm, one mission. |
| 3 | Morning person? | Lets the user self-identify with the gap between who they are and who they want to be. |
| 4 | Age range | Adds personalization and increases sunk-cost investment with an easy question. |
| 5 | Gender | Continues easy profile completion and reinforces that the plan is being tailored. |
| 6 | What keeps you in bed? | Diagnoses the user's concrete behavior instead of assuming one universal problem. |
| 7 | First thought after the alarm | Makes the user recall the exact emotional moment where the habit breaks. |
| 8 | Morning energy graph | Gives a visual explanation and introduces Wayk as the bridge out of the “groggy zone.” |
| 9 | Number of alarms | Quantifies severity and gets the user to admit the current system is failing. |
| 10 | Would one alarm work? | Creates contrast between the current behavior and Wayk’s core promise. |
| 11 | Return to sleep | Surfaces the most painful failure mode and makes the problem feel understood. |
| 12 | One alarm, one mission | Shows a before/after timeline and turns the product mechanism into saved time. |
| 13 | Feeling while setting alarm | Connects the problem to anticipatory anxiety at night. |
| 14 | Feeling after waking | Connects the same loop to the morning emotional cost. |
| 15 | Time to feel awake | Captures a measurable baseline that makes later improvement feel trackable. |
| 16 | Biology, not laziness | Removes shame, gives a credible explanation, and makes external support feel necessary. |
| 17 | Desired wake time | Converts abstract motivation into a concrete target. |
| 18 | Wake target payoff | Translates the target into daily and monthly time gained. |
| 19 | Morning quote | Provides a short emotional reset before product configuration begins. |
| 20 | Choose mission | Gives agency over the mechanism, reducing reactance. |
| 21 | Object Hunt selection | Personalizes the mission to the user’s real environment. |
| 22 | More objects | Demonstrates variety and prevents the mechanism from feeling repetitive. |
| 23 | Fun objects | Adds novelty and playfulness after a long diagnostic sequence. |
| 24 | Why Object Hunt works | Explains the behavioral mechanism so the unusual task feels intentional. |
| 25 | First alarm time | Turns the promised future into an actual scheduled event. |
| 26 | Ring days | Creates recurring implementation intentions. |
| 27 | Alarm sound | Adds personal preference and ownership. |
| 28 | Alarm during mission | Lets the user choose enforcement intensity while keeping the core commitment. |
| 29 | Discovery source | Captures attribution after the user has invested enough to answer. |
| 30 | Referral | Monetizes social acquisition without interrupting the early emotional arc. |
| 31 | Wake-speed score | Quantifies the promised improvement immediately before commitment. |
| 32 | Alarm enforcement permission | Frames permission as plan protection, not system access. |
| 33 | Empty commitment signature | Uses the consistency principle: a self-authored promise is harder to abandon. |
| 34 | Signed commitment | Gives the user a tactile ownership moment. |
| 35 | Commitment confirmed | Rewards the commitment before asking for anything else. |
| 36 | Setup progress | Makes waiting feel like valuable personalization and recaps what the user configured. |
| 37 | Setup complete | Delivers completion reward and reduces uncertainty. |
| 38 | Morning plan | Reveals a concrete timeline so the user can picture the first successful morning. |

## Shared conversion pattern across Wayk, BitePal, and AbsMaxx

1. **Transformation first.** Each opens with a desired identity or outcome, not settings.
2. **Self-diagnosis.** Many single-purpose questions make the user articulate why the status quo hurts.
3. **Shame removal.** Education reframes the problem as a solvable system or biological pattern.
4. **Mechanism preview.** The app shows how its distinctive behavior changes the outcome.
5. **Personal configuration.** Inputs make the eventual plan feel earned rather than generic.
6. **Commitment.** The user performs an explicit action that says, “I will follow this.”
7. **Calculation theater.** A visible loader lists meaningful plan-building tasks; it creates anticipation and perceived personalization.
8. **Specific reveal.** The final screen reflects the user’s answers, times, chosen tool, and first action.

## Gap in Koala’s current 15-step flow

Koala already does pain recognition, emotional cost, shame removal, goal selection, blockers, schedule, sleep tracking, quest preview, sound, permissions, calculation, and reveal. The missing pieces are:

- A singular transformation promise that organizes the entire flow.
- A time-bound program users can picture completing.
- A visible three-phase journey before setup begins.
- More than one commitment beat.
- A calculation state that explicitly builds the 21-day program.
- A plan reveal organized by phases and milestones, not only settings.

## Recommended Koala 21-step sequence

The product promise is: **Fix your sleep forever in 21 days.** Supporting copy frames “forever” as building a repeatable rhythm designed to last, rather than a medical guarantee.

| # | Koala step | Psychological job |
|---:|---|---|
| 1 | 21-day promise | Establish the transformation and time horizon. |
| 2 | Pain hook | Make the current loop feel seen. |
| 3 | Morning reality | Diagnose the visible behavior. |
| 4 | Emotional cost | Let the user name what the problem takes from them. |
| 5 | Biology reframe | Remove shame and create hope. |
| 6 | 21-day roadmap | Make change feel finite: Reset, Stabilize, Lock it in. |
| 7 | Meet and name the koala | Turn the mascot into an accountability partner. |
| 8 | Biggest win | Personalize the emphasis inside the shared 21-day goal. |
| 9 | Blockers | Choose the first realistic behavior change. |
| 10 | Schedule | Convert intent into a nightly implementation plan. |
| 11 | Sleep tracking | Explain feedback and private measurement. |
| 12 | Quest mechanism | Show how the morning loop is interrupted. |
| 13 | Quest preview | Let the user experience the distinctive mechanism. |
| 14 | Sleep aid | Personalize the wind-down cue. |
| 15 | Commitment choice | Ask whether the user will show up for all 21 days. |
| 16 | Commitment lock-in | Perform a deliberate hold-to-commit action. |
| 17 | Commitment confirmed | Reward and restate the promise. |
| 18 | Permissions | Frame access as tools that protect the chosen plan. |
| 19 | Calculate plan | Animate meaningful plan-building tasks to 100%. |
| 20 | 21-day plan reveal | Show the three phases and personalized first actions. |
| 21 | Ready | Summarize tonight, tomorrow, and the 21-day destination. |

## Copy guardrail

Use “fix your sleep forever in 21 days” as the motivating promise, but avoid diagnostic or guaranteed-outcome language in supporting copy. Say Koala builds repeatable sleep and wake habits over 21 days; do not imply treatment or cure of a sleep disorder.
