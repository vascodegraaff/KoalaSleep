# KoalaSleep Premium Onboarding Asset Brief

The current implementation deliberately works without new art: it uses the existing Kobi Rive file, native SwiftUI graphics, gradients, symbols, motion, and haptics. These assets would materially improve the next pass rather than merely add decoration.

## Priority 1 — Transparent Kobi Rive artboard

The existing `project_koala.riv` artboard renders a dark circular field around Kobi. On the new pastel onboarding scenes this reads as a deliberate portal, but a transparent artboard would feel more integrated and premium.

- Canvas: square, transparent, Kobi centered with generous safe area
- Keep the current state machine and trigger names if possible (`Trigger 1` through `Trigger 9`)
- No baked-in glow, text, border, or background color
- Keep body scale and center point consistent across every state
- Desired states: talking, idle, sleepy, tired, victory, crying, wake-up, proud, sleeping

## Priority 2 — Four editorial scene illustrations

Export as 1536 × 1536 transparent PNGs, Display P3 if available. No text; the app supplies localized copy. Use rounded, tactile shapes, soft shadows, restrained highlights, and the existing lavender/teal/coral palette.

### 1. The snooze loop

Kobi half-awake beside a softly ringing alarm, with two or three floating snooze cards receding behind it. Emotional tone: recognizable and tender, never shameful.

Suggested filename: `onboarding_snooze_loop.png`

### 2. Change the system

A calm orbital composition connecting moon, phone-down ritual, sleep waveform, alarm quest, and sunrise. It should communicate that Koala changes the environment around the user.

Suggested filename: `onboarding_sleep_system.png`

### 3. Object Hunt morning

Kobi stepping into a beam of sunrise while a camera viewfinder locks onto a familiar book. Show movement out of bed without presenting a literal phone screenshot.

Suggested filename: `onboarding_object_hunt.png`

### 4. The 21-day transformation

A rising three-part path with seven subtle markers per phase: Reset, Stabilize, Lock it in. End with Kobi standing confidently in morning light. Avoid charts, numbers, and labels inside the art.

Suggested filename: `onboarding_21_day_path.png`

## Optional Rive motion upgrade

If the illustrations can be animated, package them as separate transparent Rive artboards with one looping state each:

- `SnoozeLoop`: alarm pulse, cards drift, Kobi breathes
- `SleepSystem`: icons orbit slowly and connect in sequence
- `ObjectHunt`: scan line passes and target confirms
- `TwentyOneDayPath`: path draws, milestones illuminate, Kobi celebrates

Loops should be 2.5–4 seconds, calm rather than constant high-energy motion. Preserve a clean first frame for screenshots and Reduce Motion fallbacks.

## Visual guardrails

- One focal object per scene
- No gradients baked behind the illustration
- No medical imagery or clinical claims
- No tiny decorative details that disappear at phone scale
- Avoid generic AI glow, glossy 3D plastic, or excessive particles
- Kobi remains supportive and emotionally legible, not hyperactive
