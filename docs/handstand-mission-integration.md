# Handstand mission integration

The handstand feature is intentionally isolated from `AlarmDomain.swift`, alarm
persistence, the editor, and the wake router so those shared surfaces can be wired in
one coordinated change.

## Domain wiring

- Add `WakeMissionSelection.handstand(HandstandMissionConfiguration)`.
- Add `WakeMissionOccurrence.handstand(HandstandMissionConfiguration)`.
- Handstand has no randomized occurrence payload; snapshot its configuration.
- Map the AlarmKit mission identifier to `handstand`.
- Decode missing handstand configuration fields using
  `HandstandMissionConfiguration.provisionalDefault`.

The 5-second preparation duration, 10-second hold duration, and wall-supported policy
are provisional pending product/safety confirmation.

## Wake-run outputs

`HandstandMissionView` exposes three mutually exclusive outputs:

- `onCompleted(HandstandMissionCompletion)`: successful **manual attestation** after
  the timer. Do not persist or present this as camera, pose, or motion verification.
- `onSaferMissionRequested`: handstand remains incomplete; route to a safer mission
  while the alarm remains active.
- `onEmergencyExit`: end the wake run through the existing emergency path, without
  quest XP.

Do not map manual attestation to `WakeQuestVerificationOutcome.verifiedOnline`. Add an
honest domain outcome or an explicit integration policy before awarding quest XP.

## Graphics and motion still needed

Do not replace the static SF Symbol fallbacks until exact, reviewed deliverables exist:

1. Setup sequence: clear space → normal wall/support setup → controlled exit.
2. Preparation/hold countdown animation with timing, easing, and loop behavior.
3. Success animation that does not imply camera verification.
4. Safety warning illustration/icon.

Request vector PDF or Rive/Lottie source, canvas/aspect ratio, light/dark variants,
safe-area layout, animation timing/easing, loop rules, and static Reduce Motion
fallbacks.

## Focused user verification checklist

Do not complete the Todoist task until the user has verified these items:

- **Physical iPhone:** Trigger a real handstand alarm and confirm the alarm keeps
  sounding through safety briefing, preparation, hold, and manual confirmation.
- **Physical iPhone:** Confirm `Stop — I feel unsafe` immediately cancels the timer
  without completing the mission or awarding XP.
- **Physical iPhone:** From the briefing, active timer, confirmation, and fallback
  handoff, hold Emergency Exit for three seconds and verify the alarm run follows the
  existing emergency path without mission XP.
- **Physical iPhone/manual safety review:** Read every instruction at arm's length,
  attempt only within an already-safe personal practice, and confirm the phone
  placement, wall/support wording, touch targets, and countdown are usable without
  reaching or moving unsafely. This is not medical clearance.
- **Manual:** Let the timer finish without doing a handstand and verify the app does
  not claim visual, pose, motion, or form verification; it must require the explicit
  `I safely completed the hold` attestation.
- **Manual:** Choose `Choose a safer mission` and verify handstand stays incomplete,
  the alarm remains active, and the configured safer mission opens.
- **Manual/accessibility:** Verify VoiceOver can reach safety copy, timer status,
  safer mission, and Emergency Exit; verify Reduce Motion uses the static visual
  fallback.
- **Manual/design:** Review approved setup, countdown, safety, and success assets in
  light/dark appearance before replacing the current SF Symbol placeholders.
