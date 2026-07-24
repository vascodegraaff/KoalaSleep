# Wayk screen recording capture

Sources:

- `/Users/vascodegraaff/Downloads/ScreenRecording_07-18-2026 02-56-13_1.MP4`
- `/Users/vascodegraaff/Downloads/ScreenRecording_07-18-2026 16-19-53_1.MP4`

- `screens/` contains 97 full-resolution, semantically named PNG captures.
- `contact_sheet.png` is a numbered overview in manifest order.
- `flow-manifest.json` names and groups the screens and records the inferred navigation.
- `flow.html` is the self-contained app-flow board. Use its **Copy to Figma** button to paste the named captures into Figma.
- `flow_preview.png` is a static preview of the board.
- `selection.tsv` maps the first recording's stable raw frame number to each final filename.
- `selection-161953.tsv` maps the second recording's stable raw frame number to each new filename.

The automated extractor initially merged multiple visually similar onboarding pages. Both recordings were therefore extracted without automatic de-duplication and manually curated. Repeated revisits, transient button states, and iOS Control Center frames were excluded. Scroll positions were retained where they reveal otherwise off-screen content.
