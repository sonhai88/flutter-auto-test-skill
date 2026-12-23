#!/bin/bash
# Tap on element by text, % of screen, or coordinates (via Maestro)
# Usage:
#   ./tap.sh "Đăng nhập"            # tap by text (OFTEN FAILS on Flutter — see note)
#   ./tap.sh --pct 50 30            # tap at 50% width, 30% height  ← PREFER on Flutter
#   ./tap.sh --xy 196 168           # tap by LOGICAL POINTS (393x852 on iPhone 15 Pro)
#   ./tap.sh --id "loginButton"     # tap by accessibility id
#   add  --verify                   # exit 4 nếu màn KHÔNG đổi sau tap (trượt / bị nuốt)
#   add  --shot  as the LAST arg    # after tapping, capture a downscaled screenshot
#                                     and print its path (saves a round-trip)
#
# ⚠️ FLUTTER NOTE: Flutter apps usually do NOT expose widget text to the iOS
# a11y tree, so `tapOn text` / tap-element.sh frequently miss. The reliable
# path is to READ a screenshot, estimate the target as "X% width, Y% height",
# then `--pct X Y`. Percentages are scale-independent — no px/3 math, no drift.
# iOS có `idb` thì --pct/--xy đi qua idb: tức thì và nhận % lẻ. Maestro mất 8–9s mỗi
# phát và crash NumberFormatException với % lẻ, nên khi phải dùng nó thì % được làm tròn.
# (`--xy` uses logical points: screenshot_px / deviceScale, e.g. /3 at @3x.)

source "$(dirname "$0")/_common.sh"
# Ghim máy một lần: các script con khỏi dò lại (mỗi lần `simctl list` mất vài trăm ms)
export FAT_DEVICE=$(get_device_id)

# Tách --shot / --verify ở bất kỳ vị trí nào
SHOT=0
VERIFY=0
ARGS=()
for a in "$@"; do
  case "$a" in
    --shot) SHOT=1 ;;
    --verify) VERIFY=1 ;;
    *) ARGS+=("$a") ;;
  esac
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

log "👆 Tap mode=$MODE target=${TARGET:-${X},${Y}} device=$(get_device_id)"
[ "$VERIFY" -eq 1 ] && BEFORE_SHOT=$(stable_shot)

PLATFORM=$(get_platform)
IDB=$(idb_bin)
RC=0
if [[ "$MODE" = xy || "$MODE" = pct ]] && { [ "$PLATFORM" = android ] || [ -n "$IDB" ]; }; then
  if [ "$MODE" = pct ]; then
    XY=$(pct_to_xy "$X" "$Y") || { log "❌ không đọc được kích thước màn"; exit 1; }
    read -r X Y <<< "$XY"
  fi
  if [ "$PLATFORM" = ios ]; then
    "$IDB" ui tap --udid "$(get_ios_udid)" "$X" "$Y" >&2; RC=$?
  else
    adb -s "$(get_android_serial)" shell input tap "$X" "$Y"; RC=$?
  fi
else
  TMP_FLOW=$(timestamp_file "tap-flow" "yaml")
  {
    printf 'appId: "*"\n---\n'
    case "$MODE" in
      text) printf -- '- tapOn: "%s"\n' "$TARGET" ;;
      id)   printf -- '- tapOn:\n    id: "%s"\n' "$TARGET" ;;
      xy)   printf -- '- tapOn:\n    point: "%s,%s"\n' "$X" "$Y" ;;
      pct)  printf -- '- tapOn:\n    point: "%.0f%%,%.0f%%"\n' "$X" "$Y" ;;
    esac
  } > "$TMP_FLOW"
  mst_flow "$TMP_FLOW" >&2; RC=$?
fi
[ $RC -eq 0 ] || { log "❌ tap hỏng (exit $RC)"; exit $RC; }

if [ "$VERIFY" -eq 1 ]; then
  wait_for_change "$BEFORE_SHOT"; RC=$?
  [ "$SHOT" -eq 1 ] && echo "$AFTER_SHOT"
  exit $RC
fi

# Optional: capture a downscaled screenshot right after the tap.
if [ "$SHOT" -eq 1 ]; then
  sleep 1
  "$(dirname "$0")/screenshot.sh" --label tap
fi
