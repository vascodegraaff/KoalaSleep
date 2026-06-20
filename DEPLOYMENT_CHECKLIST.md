# Koala Deployment Checklist

Koala's direction: a friendly sleep companion that helps people shape tonight before it starts, then reflect in the morning without anxiety. Supersleep's habit-first, low-pressure positioning is a useful reference point, but Koala should own a warmer character-led direction with light social accountability and optional deeper tracking.

## 1. Product Direction

- [ ] Define the one-sentence promise: "Koala helps you build calmer nights with tiny routines, friendly nudges, and sleep insights that do not shame you."
- [ ] Decide whether Koala uses a visible sleep score. Recommendation: avoid a primary score; use "sleep confidence", "routine consistency", or "recovery notes" instead.
- [ ] Choose the core user: stressed normal sleepers, wearable users who want a softer layer, or social habit builders.
- [ ] Decide the MVP positioning: "sleep routine companion" before "advanced sleep tracker."
- [ ] Write a product principles page:
  - [ ] Gentle, not judgmental.
  - [ ] Habit-first before metrics.
  - [ ] Useful with or without a wearable.
  - [ ] Privacy-forward by default.
  - [ ] Wellness app, not medical diagnosis.
- [ ] Define the first 7-day onboarding experience and expected daily behavior.

## 2. Simplify Core App Loop

- [ ] Reduce the first version to one repeated daily loop:
  - [ ] Evening: choose today's wind-down action.
  - [ ] Bedtime: start sleep or confirm bedtime.
  - [ ] Morning: quick check-in.
  - [ ] Daytime: see one useful insight and one suggested next action.
- [ ] Make the Today tab the actual command center, not a dashboard of everything.
- [ ] Replace dense stats with one primary card:
  - [ ] "Tonight's tiny goal."
  - [ ] "Wake plan."
  - [ ] "Morning check-in due."
- [ ] Keep Trends secondary until enough data exists.
- [ ] Add empty states for new users with no sleep data.
- [ ] Add progressive disclosure: hide advanced tracking until the user has several local sleep sessions or manual logs.
- [ ] Define the minimum daily check-in fields:
  - [ ] Bedtime.
  - [ ] Wake time.
  - [ ] How rested do you feel?
  - [ ] One factor that helped or hurt.
- [ ] Remove any launch-blocking feature that does not improve the daily loop.

## 3. Koala Character System

- [ ] Create an original mascot, not a Duolingo clone:
  - [ ] Koala should be calmer, softer, sleep-focused, and less aggressively gamified.
  - [ ] Avoid copying Duolingo's shape language, posture, eyes, colors, streak pressure, or notification tone.
- [ ] Define character role:
  - [ ] Sleep coach.
  - [ ] Bedtime companion.
  - [ ] Progress mirror.
  - [ ] Gentle accountability friend.
- [ ] Design mascot states:
  - [ ] Awake and encouraging.
  - [ ] Wind-down mode.
  - [ ] Sleepy.
  - [ ] Celebrating consistency.
  - [ ] Compassionate after a bad night.
  - [ ] Waiting for check-in.
- [ ] Build a mascot expression library:
  - [ ] 8 static poses for MVP.
  - [ ] 3 simple animations after MVP.
  - [ ] Dark mode and light mode variants.
- [ ] Define mascot copy rules:
  - [ ] No guilt.
  - [ ] No panic language.
  - [ ] No "you failed."
  - [ ] Short, practical, warm.
- [ ] Add mascot moments:
  - [ ] Onboarding.
  - [ ] Evening routine selection.
  - [ ] Bedtime reminder.
  - [ ] Morning check-in.
  - [ ] Weekly recap.
- [ ] Test whether the mascot improves retention or feels childish.

## 4. Paywall And Monetization

- [ ] Decide free vs premium split.
- [ ] Recommended free tier:
  - [ ] Manual sleep logging.
  - [ ] Basic routine habits.
  - [ ] Basic reminders.
  - [ ] 7-day trend summary.
  - [ ] Koala mascot basics.
- [ ] Post-v1 monetization backlog:
  - [ ] Full habit library.
  - [ ] Progressive habit plans.
  - [ ] Advanced microphone-informed sleep trend analysis.
  - [ ] Advanced weekly insights.
  - [ ] Friend circles.
  - [ ] Custom mascot themes.
  - [ ] Soundscape library.
  - [ ] Data export.
- [ ] Keep v1 free/local:
  - [ ] Do not include a subscription SDK in the app target.
  - [ ] Do not include paywalls, restore purchase UI, or premium gates.
  - [ ] Do not configure App Store Connect in-app purchases for the first release.
- [ ] Configure RevenueCat later if subscriptions return:
  - [ ] Create the Koala iOS app in RevenueCat.
  - [ ] Add the iOS public SDK key to `REVENUECAT_API_KEY`.
  - [ ] Create the `premium` entitlement.
  - [ ] Create monthly and annual packages in the current offering.
  - [ ] Link App Store Connect products to RevenueCat.
- [ ] Add App Store Connect subscription products:
  - [ ] Monthly subscription.
  - [ ] Annual subscription.
  - [ ] Lifetime optional only if strategy supports it.
- [ ] Build paywall screens:
  - [ ] Trial/start screen.
  - [ ] Feature comparison.
  - [ ] Restore purchases.
  - [ ] Terms and privacy links.
  - [ ] Subscription management language.
- [ ] If subscriptions return, use RevenueCat entitlement status as the source of truth for premium access.
- [ ] If subscriptions return, add server-side RevenueCat webhooks before social/premium backend features need backend entitlement sync.
- [ ] If subscriptions return, add graceful premium gates throughout the app.
- [ ] If subscriptions return, create App Store subscription metadata.
- [ ] If subscriptions return, test RevenueCat offerings locally.
- [ ] If subscriptions return, test sandbox purchase, restore, cancellation, billing retry, and expired subscription states through RevenueCat.

## 5. REM And Sleep Tracking

- [ ] Decide what Koala can honestly track.
- [ ] Use Koala's phone-session features and manual logs as the source for wellness estimates.
- [ ] Do not claim phone-only REM detection unless validated with a real sleep-stage model and clear limitations.
- [ ] Improve microphone feature support for:
  - [ ] Restlessness clusters.
  - [ ] Sound spikes.
  - [ ] Room noise baseline.
  - [ ] Poor-signal windows.
  - [ ] Likely awake periods.
  - [ ] Quiet/restful periods.
- [ ] Keep manual sleep windows local unless explicit export is added.
- [ ] Add source management:
  - [ ] Phone session.
  - [ ] Manual.
  - [ ] Optional external import in a future version, clearly labeled by source.
- [ ] Handle overlapping sleep samples from multiple sources.
- [ ] Build a sleep-stage timeline UI.
- [ ] Add clear labels:
  - [ ] "From Koala audio estimate."
  - [ ] "From manual log."
  - [ ] "Not a clinical sleep-stage measurement."
- [ ] Add fallback experience when microphone samples are unavailable.
- [ ] Avoid medical interpretation of REM abnormalities.

## 6. Friend Features

- [ ] Define the social promise: gentle accountability, not leaderboard pressure.
- [ ] Choose MVP friend loop:
  - [ ] Add close friends.
  - [ ] Share routine completion.
  - [ ] Send a quiet encouragement.
  - [ ] Weekly shared streak or group goal.
- [ ] Avoid sharing exact sleep times by default.
- [ ] Build privacy controls:
  - [ ] Share nothing by default.
  - [ ] Share habit completion only.
  - [ ] Share sleep duration range.
  - [ ] Share bedtime consistency.
  - [ ] Block/report users.
- [ ] Decide backend:
  - [ ] CloudKit for Apple-only MVP.
  - [ ] Supabase/Firebase/custom backend for cross-platform or richer social graph.
- [ ] Add account model:
  - [ ] Sign in with Apple.
  - [ ] User profile.
  - [ ] Friend code or invite link.
  - [ ] Push notification permissions.
- [ ] Add social safety:
  - [ ] Rate limits.
  - [ ] Abuse reporting.
  - [ ] User blocking.
  - [ ] Delete account.
  - [ ] Data export/delete flow.
- [ ] Add friend screens:
  - [ ] Friends list.
  - [ ] Invite flow.
  - [ ] Shared routine circle.
  - [ ] Encouragement composer.
  - [ ] Privacy settings.

## 7. Design And UX

- [ ] Create a distinct visual direction:
  - [ ] Calm, tactile, warm-night aesthetic.
  - [ ] Character-led, but not cartoon-chaotic.
  - [ ] Sleep UI that feels restful, not clinical.
- [ ] Build a proper design system:
  - [ ] Color tokens.
  - [ ] Typography scale.
  - [ ] Spacing scale.
  - [ ] Card styles.
  - [ ] Button styles.
  - [ ] Icon style.
  - [ ] Character placement rules.
- [ ] Rework navigation around the daily loop:
  - [ ] Today.
  - [ ] Routine.
  - [ ] Sleep Log.
  - [ ] Friends.
  - [ ] Profile.
- [ ] Replace over-dense tabs if needed.
- [ ] Improve first-run onboarding:
  - [ ] Sleep goal.
  - [ ] Wake target.
  - [ ] Reminder permission.
  - [ ] Microphone permission.
  - [ ] First tiny habit.
  - [ ] Optional friend invite.
- [ ] Improve accessibility:
  - [ ] Dynamic Type.
  - [ ] VoiceOver labels.
  - [ ] Reduce Motion.
  - [ ] High contrast.
  - [ ] Hit targets at least 44x44.
- [ ] Add light mode or explicitly commit to dark-only if strategically justified.
- [ ] Test small devices, large devices, and text scaling.

## 8. Habit And Coaching Content

- [ ] Create initial habit library:
  - [ ] Consistent wake time.
  - [ ] Screen-free wind-down.
  - [ ] Morning light.
  - [ ] Caffeine cutoff.
  - [ ] Gentle movement.
  - [ ] Bedroom cool-down.
  - [ ] Worry dump.
  - [ ] Calm breathing.
- [ ] Write progressive habit levels:
  - [ ] Easy.
  - [ ] Standard.
  - [ ] Stretch.
- [ ] Add evidence notes without overclaiming.
- [ ] Add weekly reflection prompts.
- [ ] Add "bad night recovery" guidance.
- [ ] Review content for medical claims.
- [ ] Add source list for sleep hygiene claims.

## 9. Notifications

- [ ] Define notification types:
  - [ ] Wind-down reminder.
  - [ ] Caffeine cutoff.
  - [ ] Morning check-in.
  - [ ] Friend encouragement.
  - [ ] Weekly recap.
- [ ] Keep notification tone gentle.
- [ ] Build notification preference screen.
- [ ] Add quiet hours.
- [ ] Add notification deep links.
- [ ] Test permission denied, provisional, authorized, and disabled states.
- [ ] Ensure friend notifications require explicit opt-in.

## 10. Data, Privacy, And Compliance

- [ ] Write privacy policy.
- [ ] Write terms of use.
- [ ] Add in-app privacy explainer.
- [ ] Add delete account/data flow if accounts exist.
- [ ] Add export data flow if storing meaningful user data.
- [ ] Minimize health data storage.
- [ ] Avoid uploading microphone feature or sleep-log data unless absolutely necessary.
- [ ] Update App Store privacy nutrition labels.
- [ ] Confirm Koala is framed as wellness, not diagnosis or treatment.
- [ ] Add medical disclaimer where appropriate.
- [ ] Review microphone privacy and wellness-claim App Store rules.
- [ ] Review subscription disclosure requirements.

## 11. Backend And Infrastructure

- [ ] Decide if MVP can be local-only.
- [ ] If friends launch in v1, implement backend:
  - [ ] Authentication.
  - [ ] Profiles.
  - [ ] Friend relationships.
  - [ ] Shared routine events.
  - [ ] Push notification tokens.
  - [ ] Entitlement syncing.
- [ ] Add analytics backend.
- [ ] Add crash reporting.
- [ ] Add remote config for paywall and onboarding experiments.
- [ ] Add secure environment management.
- [ ] Add database backup and migration strategy.
- [ ] Add rate limiting for social actions.

## 12. Analytics And Metrics

- [ ] Define activation metric:
  - [ ] Completes onboarding.
  - [ ] Sets first habit.
  - [ ] Schedules first reminder.
  - [ ] Completes first morning check-in.
- [ ] Define retention metrics:
  - [ ] D1, D7, D30 retention.
  - [ ] Check-in streak.
  - [ ] Weekly routine completion.
- [ ] Define monetization metrics:
  - [ ] Trial start.
  - [ ] Trial conversion.
  - [ ] Paywall view-to-purchase.
  - [ ] Restore success.
- [ ] Define social metrics:
  - [ ] Invite sent.
  - [ ] Invite accepted.
  - [ ] Friend encouragement sent.
  - [ ] Group goal completion.
- [ ] Instrument events with privacy constraints.
- [ ] Add analytics opt-out if needed.

## 13. Technical Hardening

- [ ] Replace seed data with first-run state.
- [ ] Add persistent storage layer beyond raw UserDefaults for real user records.
- [ ] Add migration strategy for sleep logs and habits.
- [ ] Add unit tests for sleep duration, midnight handling, and bedtime drift.
- [ ] Add unit tests for microphone feature classification and marker merging.
- [ ] Add UI tests for onboarding, check-in, paywall, and restore purchases.
- [ ] Add snapshot tests or visual regression checks for major screens.
- [ ] Add error states for microphone permission, notifications, future subscriptions, and backend.
- [ ] Add loading states.
- [ ] Add offline behavior.
- [ ] Add logging that does not expose health data.

## 14. App Store Readiness

- [ ] Pick final app name and subtitle.
- [ ] Confirm bundle ID.
- [ ] Configure Apple developer team and signing.
- [ ] Add App Store Connect app record.
- [ ] Add subscription group and products.
- [ ] Add App Privacy details.
- [ ] Add age rating.
- [ ] Add screenshots:
  - [ ] iPhone 6.7-inch.
  - [ ] iPhone 6.1-inch or current required sizes.
  - [ ] Optional iPad only if supported.
- [ ] Write App Store description.
- [ ] Write keywords.
- [ ] Create preview video if useful.
- [ ] Add support URL.
- [ ] Add marketing URL.
- [ ] Add privacy policy URL.
- [ ] Add terms URL.
- [ ] Add review notes explaining microphone privacy and notifications.
- [ ] Test TestFlight build.
- [ ] Run through App Review guideline checklist.

## 15. Launch Website

- [ ] Create Koala landing page.
- [ ] Position around Koala's own direction:
  - [ ] Character-led calm sleep companion.
  - [ ] Tiny evening actions.
  - [ ] Gentle friend accountability.
  - [ ] Optional wearable-backed sleep stages.
- [ ] Add app screenshots.
- [ ] Add privacy-first messaging.
- [ ] Add FAQ:
  - [ ] Does Koala diagnose sleep problems?
  - [ ] Do I need a wearable?
  - [ ] Can Koala track REM?
  - [ ] What do friends see?
  - [ ] What is premium?
- [ ] Add press kit.
- [ ] Add support/contact page.

## 16. Beta Plan

- [ ] Recruit 25-50 beta users.
- [ ] Include both wearable and non-wearable users.
- [ ] Test onboarding comprehension.
- [ ] Test whether the mascot feels supportive or annoying.
- [ ] Test whether friends increase motivation without pressure.
- [ ] Test paywall timing.
- [ ] Test notification fatigue.
- [ ] Collect qualitative feedback after 7 nights.
- [ ] Fix the top 10 beta issues before App Store submission.

## Suggested MVP Cut

- [ ] Today loop: evening habit, sleep start/confirm, morning check-in.
- [ ] Original Koala mascot with 4-6 static states.
- [ ] Microphone-informed sleep sessions with clearly limited phase estimates.
- [ ] Manual sleep logging for users who skip microphone tracking.
- [ ] Basic trends without a pressure-inducing score.
- [ ] No paywall, subscription SDK, account, backend, or friend features in v1.
- [ ] No friend features in v1 unless we commit to backend, privacy controls, and moderation.

## Suggested V1.1/V1.2

- [ ] Friend circles.
- [ ] Encouragements.
- [ ] Shared routine goals.
- [ ] Advanced mascot animations.
- [ ] Deeper sleep-stage insights.
- [ ] More soundscapes.
- [ ] Weekly recap.
