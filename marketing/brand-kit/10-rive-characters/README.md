# Current Rive character pack

This folder contains the current animated Kappy sources used by Koala Sleep.

## Files

- `project_koala-master-current.riv` — current master binary; use this as the source of truth
- `project_koala-native-head-current.riv` — native-head variant for closer talking-head compositions
- `rive-gallery-demo.mp4` — 20.5-second H.264 overview for tools that accept video but not Rive
- `rive-manifest.json` — artboard, state machine, triggers, checksums, and recommended marketing use
- `state-machine.md` — implementation notes for the current Rive file
- `state-flow.md` — product-state mapping
- `../../assets/rive-*.jpg` — eight rendered emotional/action references plus a contact sheet
- `previews/` — talking-head viewport references

## Higgsfield use

If the workflow accepts `.riv`, use `project_koala-master-current.riv`. If it does not, use `rive-gallery-demo.mp4` for motion reference and the individual `../../assets/rive-*.jpg` images for identity/expression reference. Keep `../../assets/kappy-master-square.png` attached as the highest-priority face and finish authority.

Use the native Rive motion wherever practical. Generated motion should extend—not redraw—the character. Do not interpolate between incompatible Rive actions in a way that changes Kappy's face, nose, eyes, ears, blush, or head tufts.

For ads, the most useful mappings are:

- Talking: mascot monologue or founder-style explanation
- Sleepy/Sleeping: wind-down, sleep mode, rain sounds
- Tired: pain-point hook without shame
- Victory/Proud: streak, habit, or challenge payoff
- Wake up: smart wake and morning summary
- Idle: quiet logo hold or end-card breathing
