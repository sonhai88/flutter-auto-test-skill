#!/bin/bash
# Tap on element by text, % of screen, or coordinates (via Maestro)
# Usage:
#   ./tap.sh "Đăng nhập"            # tap by text (OFTEN FAILS on Flutter — see note)
#   ./tap.sh --pct 50 30            # tap at 50% width, 30% height  ← PREFER on Flutter
#   ./tap.sh --xy 196 168           # tap by LOGICAL POINTS (393x852 on iPhone 15 Pro)
#   ./tap.sh --id "loginButton"     # tap by accessibility id
#   add  --shot  as the LAST arg    # after tapping, capture a downscaled screenshot
#                                     and print its path (saves a round-trip)
#
# ⚠️ FLUTTER NOTE: Flutter apps usually do NOT expose widget text to the iOS
# a11y tree, so `tapOn text` / tap-element.sh frequently miss. The reliable
# path is to READ a screenshot, estimate the target as "X% width, Y% height",
# then `--pct X Y`. Percentages are scale-independent — no px/3 math, no drift.
# (`--xy` uses logical points: screenshot_px / deviceScale, e.g. /3 at @3x.)

source "$(dirname "$0")/_common.sh"

# Detect + strip a trailing --shot flag (post-tap screenshot)
SHOT=0
ARGS=()
for a in "$@"; do
  if [ "$a" = "--shot" ]; then SHOT=1; else ARGS+=("$a"); fi
done
set -- "${ARGS[@]}"

MODE=""
TARGET=""

case "$1" in
  --xy)
    MODE=xy
    X="$2"; Y="$3"
    ;;
  --pct)
    MODE=pct
    X="$2"; Y="$3"
    ;;
  --id)
    MODE=id
    TARGET="$2"
    ;;
  *)
    MODE=text
    TARGET="$1"
    ;;
esac

# Generate inline maestro flow
TMP_FLOW=$(timestamp_file "tap-flow" "yaml")

cat > "$TMP_FLOW" <<EOF
appId: "*"
---
EOF

case "$MODE" in
  text)
    cat >> "$TMP_FLOW" <<EOF
- tapOn: "$TARGET"
EOF
    ;;
  id)
    cat >> "$TMP_FLOW" <<EOF
- tapOn:
    id: "$TARGET"
EOF
    ;;
  xy)
    cat >> "$TMP_FLOW" <<EOF
- tapOn:
    point: "${X},${Y}"
EOF
    ;;
  pct)
    cat >> "$TMP_FLOW" <<EOF
- tapOn:
    point: "${X}%,${Y}%"
EOF
    ;;
esac

log "👆 Tap mode=$MODE target=${TARGET:-${X},${Y}}"
maestro test "$TMP_FLOW" 2>&1 | tail -5

# Optional: capture a downscaled screenshot right after the tap.
if [ "$SHOT" -eq 1 ]; then
  sleep 1
  "$(dirname "$0")/screenshot.sh" --label tap
fi
