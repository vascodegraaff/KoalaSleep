# Koala - Sleep Tracker

Koala is a native SwiftUI iOS app scaffold for sleep tracking. It combines a koala-led daily sleep coach with a lightweight tracker, smart wake settings, sleep sounds, trend charts, and microphone-informed sleep phase estimates.

## App structure

Koala uses a simplified 3-tab structure:

- Today: koala sleep quality and coach home, the primary start/open Sleep Mode action, tonight's plan, premium nudge, and Account access in the toolbar.
- Sleep: sleep tracking, morning notes, manual logs, smart alarm controls, wind-down habits, guided plans, and sleep sound controls.
- Insights: sleep analysis, duration trends, microphone/manual phase estimates, recent history, notes, quality charts, wake-up trends, and signal summaries.

## Included

- Today dashboard with the dynamic koala quality card, average sleep, consistency, routine completion, tonight plan, and last-night summary.
- Start a local sleep session from Today or Sleep, then continue in the full-screen Sleep Mode experience with elapsed time, microphone feature sampling state, selected sound, smart alarm details, and a deliberate end-and-save flow.
- Manual night logging.
- Privacy-preserving microphone feature samples for local sessions: timestamp, average power, peak power, rolling noise floor, signal-to-noise ratio, loudness variation, transient score, sample quality, restlessness score, and a coarse event label. Koala does not save raw audio.
- Audio-informed sleep phase estimates for local sessions, including awake, REM, light/core, and deep segments with source and conservative confidence metadata.
- Manual sleep phase estimates for manual nights when microphone samples are not available.
- Routine habits with streaks and check-ins.
- Smart wake time, wake-window slider, and wind-down notification scheduling.
- Sleep sound library and timer UI.
- Weekly duration, quality, and signal trend charts.
- RevenueCat-backed premium entitlement, paywall, restore purchases, and premium gates.

## Sleep phase analysis

Koala stores estimated phase segments on each `SleepNight`. Local phone sessions use `SleepAudioRecorder` to request microphone permission and process input locally during the session. The recorder aggregates roughly 30-second windows into privacy-preserving feature samples:

- `timestamp`
- `averagePower` and `peakPower`, stored as decibel-style input levels
- `noiseFloorPower`, an adaptive rolling baseline for the room
- `signalToNoiseRatio`
- `loudnessVariation`
- `transientScore`, used to separate isolated sound spikes from sustained activity
- `sampleQuality`, reduced by clipping, unusually loud constant room noise, or likely dead input
- `restlessnessScore`
- `eventKind`, one of quiet, steady noise, sound spike, restless movement, likely awake, or poor signal

Koala does not save raw audio files, clips, transcripts, or speech content. The stored samples are derived feature metrics only.

`SleepPhaseAnalyzer` combines the sleep window, rest quality, wake-up count, and microphone feature samples:

- Awake estimates come from the session boundaries, user-reported wake-ups, and sustained audio clusters that look like likely-awake or restless activity.
- Isolated loud spikes are treated as sound events and do not automatically become awake time.
- Restless clusters that are not strong enough to count as awake can turn nearby REM/deep template time into light/core.
- Likely deep/restful periods are favored when the room stays quiet relative to its rolling baseline with low variation and good signal quality, especially earlier in the night.
- Light/core is the default transitional phase when there is not enough evidence for awake, deep/restful, or REM timing.
- REM remains mostly a sleep-cycle timing estimate. Microphone data can lower confidence around restless periods, but Koala does not claim to detect REM directly from sound.

If microphone permission is denied or unavailable, local sessions fall back to a sleep-window estimate. Manual logs use non-audio estimates from bedtime, wake time, quality, and wake-ups. Koala's current sleep-stage estimates are microphone-first and do not depend on platform health-data imports.

All phase labels are consumer wellness estimates and are not clinical sleep-stage measurements. True sleep-stage scoring usually depends on polysomnography signals such as EEG, EOG, EMG, respiration, oximetry, movement, and trained review; wearables can add physiological signals such as heart rate and movement. A phone microphone can reasonably estimate restlessness, sound events, environmental noise, and likely quiet/restful periods, but it cannot clinically determine REM or deep sleep with high confidence. The simulator build degrades cleanly by disabling microphone analysis and using sleep-window estimates.

## Sleep Mode UX

Sleep Mode is a full-screen, low-distraction night view that opens after Start sleep from Today or Sleep. It keeps the koala tucked-in visual prominent, shows the live elapsed session timer, surfaces whether microphone features are being sampled, and repeats that phase estimates use derived restlessness metrics without saving raw audio. Users can minimize Sleep Mode while tracking continues; ending sleep requires a hold action followed by confirmation so the existing save path can store the session and collected samples.

## RevenueCat setup

1. Create the Koala app in RevenueCat and copy the iOS public SDK key.
2. Replace `REVENUECAT_API_KEY` in `Koala/Info.plist`.
3. Create a RevenueCat entitlement named `premium`.
4. Create monthly and annual subscription products in App Store Connect.
5. Attach those products to the current RevenueCat offering as monthly/annual packages.
6. Enable the In-App Purchase capability for the Xcode target before submitting to the App Store.

Debug builds include an Account "Enable Debug Premium" button, reachable from the Today toolbar, so premium UI can be tested before live RevenueCat products are configured.

## Build

```sh
xcodegen generate
xcodebuild -resolvePackageDependencies -project KoalaSleepTracker.xcodeproj -scheme Koala
xcodebuild -project KoalaSleepTracker.xcodeproj -scheme Koala -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```
