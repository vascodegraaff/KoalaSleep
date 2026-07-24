#!/usr/bin/env bash
#
# capture.sh — build + run the KoalaUITests screenshot harness on a simulator and
# extract one PNG per UI state into design/figma-export/screens/.
#
# Usage:
#   scripts/capture.sh [scenario]
#     scenario = all (default) | main | onboarding | onboarding-flow | paywall |
#                empty | splash | achievements | quests
#
# Env overrides:
#   KOALA_SIM_ID   explicit simulator UDID (otherwise: booted device, else "iPhone 16")
#
# The PNGs are named after each manifest nodeKey with "/" rewritten to "__"
# (e.g. screen__dashboard-populated.png). This script never touches production code
# paths — it only runs the test target.

set -uo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$PROJECT_ROOT"

SCENARIO="${1:-all}"
SCREENS_DIR="$PROJECT_ROOT/design/figma-export/screens"
RESULT_BUNDLE="$PROJECT_ROOT/design/figma-export/.result.xcresult"
SCHEME="Koala"
BUNDLE_ID="com.vascodegraaff.koala.sleeptracker"
SKILL_DIR="$PROJECT_ROOT/.claude/skills/figma-app-flow"

case "$SCENARIO" in
  all)        ONLY="-skip-testing:KoalaUITests/KoalaFlowSnapshotTests/testDumpTrees" ;;
  main)       ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureMainPopulated" ;;
  onboarding) ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureOnboarding -only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureOnboardingPaywall" ;;
  onboarding-flow) ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureOnboarding" ;;
  paywall)    ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureOnboardingPaywall" ;;
  empty)      ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureEmptyStates" ;;
  splash)     ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureSplash" ;;
  achievements) ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureAchievementUnlocks" ;;
  quests)      ONLY="-only-testing:KoalaUITests/KoalaFlowSnapshotTests/testCaptureQuestScreens" ;;
  *) echo "Unknown scenario: $SCENARIO (use all|main|onboarding|onboarding-flow|paywall|empty|splash|achievements|quests)"; exit 2 ;;
esac

echo "==> Project: $PROJECT_ROOT"
echo "==> Scenario: $SCENARIO"

# --- Resolve a simulator UDID ---
SIM_ID="${KOALA_SIM_ID:-}"
if [[ -z "$SIM_ID" ]]; then
  SIM_ID="$(xcrun simctl list devices booted -j | python3 -c 'import sys,json;d=json.load(sys.stdin);ids=[x["udid"] for v in d["devices"].values() for x in v if x.get("state")=="Booted"];print(ids[0] if ids else "")')"
fi
if [[ -z "$SIM_ID" ]]; then
  SIM_ID="$(xcrun simctl list devices available -j | python3 -c 'import sys,json;d=json.load(sys.stdin);ids=[x["udid"] for v in d["devices"].values() for x in v if "iPhone 16"==x.get("name")];print(ids[0] if ids else "")')"
  [[ -n "$SIM_ID" ]] && xcrun simctl boot "$SIM_ID" 2>/dev/null || true
fi
if [[ -z "$SIM_ID" ]]; then echo "No simulator found. Set KOALA_SIM_ID."; exit 1; fi
echo "==> Simulator: $SIM_ID"

# --- Regenerate the Xcode project (keeps the test target in sync with project.yml) ---
if command -v xcodegen >/dev/null 2>&1; then
  echo "==> xcodegen generate"
  xcodegen generate >/dev/null
fi

# --- Pre-grant microphone so onboarding's mic prompt does not block (best effort) ---
xcrun simctl privacy "$SIM_ID" grant microphone "$BUNDLE_ID" 2>/dev/null || true

# --- Run the harness (do not abort on test "failures" — soft steps may XCTFail) ---
rm -rf "$RESULT_BUNDLE"
mkdir -p "$SCREENS_DIR"
echo "==> xcodebuild test"
set -x
xcodebuild test \
  -project KoalaSleep.xcodeproj \
  -scheme "$SCHEME" \
  -destination "platform=iOS Simulator,id=$SIM_ID" \
  -parallel-testing-enabled NO \
  -resultBundlePath "$RESULT_BUNDLE" \
  CODE_SIGNING_ALLOWED=NO \
  $ONLY 2>&1 | grep -E "Test Suite|Test Case .* (passed|failed)|error:|Executed|\*\*" | tail -40
set +x

# --- Extract attachments into screens/ ---
echo "==> Extracting screenshots"
python3 "$SKILL_DIR/scripts/extract_screenshots.py" "$RESULT_BUNDLE" "$SCREENS_DIR"

echo "==> Done. Screens in: $SCREENS_DIR"
ls -1 "$SCREENS_DIR"/*.png 2>/dev/null | sed 's#.*/##' || echo "(no screens captured — check the test log above)"
