# Koala master state machine

Current runtime asset: `project_koala.riv`

- Artboard: `Koala_Master`
- State machine: `State Machine 1`
- Initial state: `Timeline 2` (Idle)

| Input | Action | State | Nested animation |
| --- | --- | --- | --- |
| `Trigger 1` | Talking | `Timeline 1` | `Talking State` |
| `Trigger 2` | Idle | `Timeline 2` | `Idle State` |
| `Trigger 3` | Sleepy | `Timeline 3` | `Sleeping State` |
| `Trigger 4` | Tired | `Timeline 4` | `Tired/Exgaysted State` |
| `Trigger 5` | Victory | `Timeline 5` | `Celebration/Victory` |
| `Trigger 6` | Crying | `Timeline 6` | `Koala_crying` |
| `Trigger 7` | Wake up | `Timeline 7` | `Wake_up_morning Scene` |
| `Trigger 8` | Proud | `Timeline 8` | `Proude_scene` |
| `Trigger 9` | Sleeping | `Timeline 9` | `Sleeping` |
| `Trigger 10` | Master reference | `Timeline 10` | `Proud` |

The gallery also exposes `Trigger 11` as **Talking head**. This is a gallery
presentation state: it reuses `Koala_Talking` / `Talking State` and applies a
head-only viewport. It is intentionally not written into the `.riv` binary, so
the original animation and the ten native master triggers remain unchanged.

Every trigger can transition from any current state. Each master timeline keys all
ten nested Koala instances to zero blend first, then enables only its target, so
actions with different starting poses do not stack on top of one another. Each
nested instance runs its direct action animation rather than its source
artboard's default state machine.

## Gallery playback

The web gallery keeps the `Koala_Master` action panel, but resolves each button
to the matching source artboard and direct animation at playback time. This
preserves each animation's original coordinate system—especially Wake up and
Sleeping, whose motion leaves the smaller master artboard when rendered as a
nested instance.
