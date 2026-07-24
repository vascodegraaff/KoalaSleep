# Koala Animation State Flow

This maps the koala from a repeated static asset into a product state machine. The current app mostly renders `KoalaCharacter.png` with different scale, bob, glow, or surrounding UI. The recommended UX improvement is to derive one `MascotState` from session, alarm, routine, and latest-night data, then let each surface choose the right animation and message.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Splash: app opens
    state "Splash arrival" as Splash
    state "Meet and name" as MeetName
    state "First-night ready" as FirstNightReady
    state "Daytime idle" as DaytimeIdle
    state "Ready for bedtime" as ReadyBedtime
    state "Wind-down support" as WindDownSupport
    state "Missed routine nudge" as MissedRoutine
    state "Sleep setup" as SleepSetup
    state "Sleeping in progress" as SleepingInProgress
    state "Alarm ringing" as AlarmRinging
    state "Snoozing" as Snoozing
    state "Morning review" as MorningReview
    state "Good night reaction" as GoodNightReaction
    state "Rough night support" as RoughNightSupport
    state "Streak celebration" as StreakCelebration
    state "Auto-saved recovery" as AutoSavedRecovery
    state "Passive avatar" as PassiveAvatar

    Splash --> MeetName: first launch
    Splash --> DaytimeIdle: returning user
    MeetName --> FirstNightReady: onboarding done
    FirstNightReady --> DaytimeIdle: enter Home
    DaytimeIdle --> ReadyBedtime: bedtime window
    DaytimeIdle --> WindDownSupport: habit done
    WindDownSupport --> ReadyBedtime: plan ready
    DaytimeIdle --> SleepSetup: manual start
    ReadyBedtime --> SleepSetup: Start sleep
    SleepSetup --> SleepingInProgress: confirm reminder
    SleepingInProgress --> AlarmRinging: wake time
    AlarmRinging --> Snoozing: Snooze
    Snoozing --> AlarmRinging: timer done
    AlarmRinging --> MorningReview: Stop
    SleepingInProgress --> MorningReview: slide to stop
    SleepingInProgress --> AutoSavedRecovery: late reopen
    AutoSavedRecovery --> DaytimeIdle: saved night shown
    MorningReview --> GoodNightReaction: score high
    MorningReview --> RoughNightSupport: score low
    GoodNightReaction --> StreakCelebration: streak hit
    GoodNightReaction --> DaytimeIdle: see stats
    RoughNightSupport --> DaytimeIdle: see stats
    StreakCelebration --> DaytimeIdle: dismiss
    DaytimeIdle --> MissedRoutine: bedtime skipped
    MissedRoutine --> ReadyBedtime: next evening
    DaytimeIdle --> PassiveAvatar: Stats or Profile
    PassiveAvatar --> DaytimeIdle: Home tab
```

## States And Visibility

| State | When the user sees it | Current source | Recommended animation | UX purpose |
|---|---|---|---|---|
| Splash arrival | App opens before onboarding or tabs. | `SplashView` in `Koala/Views/ContentView.swift` | One soft scale-in, then fade. | Brand warmth without delaying entry. |
| Meet and name | First onboarding step, before the koala has a user name. | `OnboardingView.meetStep` | Curious blink or small wave. | Build attachment before setup asks. |
| First-night ready | Final onboarding step after schedule, permissions, and sound. | `OnboardingView.readyStep` | Calm nod, tucked-in pose preview. | Confirm the user has a plan for tonight. |
| Daytime idle | Home tab outside an active session. | `DashboardView.nightHero` | Slow breathing or bob, low attention. | Keep Koala present without nagging. |
| Ready for bedtime | Near the planned bedtime while no session is active. | Home bedtime banner and Start sleep CTA. | Slightly sleepier idle, eyes heavy. | Make the next action obvious and timely. |
| Wind-down support | User completes a routine habit or starts a sleep sound before bed. | `RoutineHabit` exists, but no mascot reaction yet. | Proud/supportive micro-reaction. | Reward preparation, not only sleep duration. |
| Missed routine nudge | Bedtime passed and no sleep session or wind-down habit happened. | Not implemented as a distinct mascot state yet. | Sleepy, gentle, no alarmed motion. | Nudge without shame. |
| Sleep setup | User taps Start sleep and confirms the placement reminder. | `DashboardView` placement alert into `SleepModeView`. | Transition from awake to tucked-in. | Make the mode switch feel deliberate. |
| Sleeping in progress | `activeSession != nil` and Sleep Mode is open. | `SleepModeView.activeSheet` and `koalaMoonScene`. | Sleeping loop with very slow breathing. | Reduce stimulation during the night. |
| Alarm ringing | Wake time fires while the session is active. | `SleepModeView.alarmScreen` when `alarmPhase == .ringing`. | Awake but gentle, sunrise glow. | Wake clearly without panic. |
| Snoozing | User taps Snooze or ignores alarm long enough to auto-snooze. | `alarmPhase == .snoozing` countdown. | Dozing loop, minimal movement. | Show the alarm is paused and will return. |
| Morning review | User stops alarm or slides to stop manually. | `SleepModeView.morningLayer`. | Warm awake pose. | Turn the night into a short review, not a grade. |
| Good night reaction | Morning score is strong, suggested threshold: 75 or higher. | Current summary uses the same image and text. | Energized but restrained celebration. | Reinforce useful behavior. |
| Rough night support | Morning score is lower, suggested threshold: below 75. | Current summary uses the same image and text. | Soft supportive pose. | Keep users from feeling punished. |
| Streak celebration | Night streak, recovery hearts, or challenge milestone increases. | `DashboardView.mascotRow`, Profile challenges. | Short celebration, one-time per milestone. | Reward consistency without turning sleep into pressure. |
| Auto-saved recovery | App is reopened after wake grace or an overlong session; Koala saves the night. | `KoalaStore.finalizeAbandonedSessionIfNeeded`. | Small "saved for you" reassurance on Home. | Prevent confusion when Sleep Mode was not ended manually. |
| Passive avatar | Stats or Profile tab, settings, rename sheet, small identity surfaces. | `StatisticsView`, `AccountView`. | Static or near-static pose. | Maintain identity without stealing focus. |

## Implementation Shape

Add a lightweight `MascotState` in one place instead of scattering copy and animation rules across views:

```swift
enum MascotState: Equatable {
    case splash
    case meetAndName
    case firstNightReady
    case daytimeIdle
    case readyForBedtime
    case windDownSupport
    case missedRoutineNudge
    case sleepSetup
    case sleepingInProgress
    case alarmRinging
    case snoozing
    case morningReview(score: Int)
    case goodNightReaction(score: Int)
    case roughNightSupport(score: Int)
    case streakCelebration(streak: Int)
    case autoSavedRecovery
    case passiveAvatar
}
```

Derive it from:

- `store.onboardingComplete` and onboarding step.
- `store.activeSession`, `showMorning`, and `alarmPhase`.
- Current time relative to `store.alarmSettings.formattedNextBedtime` or raw alarm settings.
- Today's routine habit completion.
- Latest saved `SleepNight.quality`, `store.nightStreak`, and `store.recoveryHearts`.
- Whether `finalizeAbandonedSessionIfNeeded` just saved a session.

Recommended first build:

1. Add `MascotState` and `MascotMessage` copy rules without new art.
2. Map the existing image to different motion wrappers: idle bob, sleep breathing, sunrise wake, celebration pulse, and static avatar.
3. Add only 4 real art/animation variants after the logic proves useful: ready, sleeping, supportive, celebratory.
4. Keep morning copy conditional: strong nights get reinforcement, rough nights get one concrete next-step suggestion.
