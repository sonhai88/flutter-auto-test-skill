#!/bin/bash
# Vuốt theo % màn hình: swipe.sh X1 Y1 X2 Y2 [--verify] [--shot]
#   swipe.sh 50 80 50 30 --verify     # cuộn xuống; exit 4 nếu màn đứng yên
#
# idb KHÔNG truyền --duration thì cú vuốt nhanh có lúc thành cú chạm (bấm trúng nút
# bên dưới) hoặc không có tác dụng mà không báo lỗi → luôn 0.4 giây.
# Exit 4 ở cuối danh sách là bình thường: hết chỗ để cuộn.

source "$(dirname "$0")/_common.sh"
# Ghim máy một lần: các script con khỏi dò lại (mỗi lần `simctl list` mất vài trăm ms)
export FAT_DEVICE=$(get_device_id)

SHOT=0; VERIFY=0; P=()
for a in "$@"; do
  case "$a" in
    --shot) SHOT=1 ;;
    --verify) VERIFY=1 ;;
    *) P+=("$a") ;;
  esac
done
[ ${#P[@]} -eq 4 ] || { echo "Usage: $0 X1% Y1% X2% Y2% [--verify] [--shot]" >&2; exit 1; }

[ "$VERIFY" -eq 1 ] && BEFORE_SHOT=$(stable_shot)
IDB=$(idb_bin)
PLATFORM=$(get_platform)
if [ "$PLATFORM" = android ] || [ -n "$IDB" ]; then
  FROM=$(pct_to_xy "${P[0]}" "${P[1]}") && TO=$(pct_to_xy "${P[2]}" "${P[3]}") \
    || { log "❌ không đọc được kích thước màn"; exit 1; }
  if [ "$PLATFORM" = ios ]; then
    "$IDB" ui swipe --udid "$(get_ios_udid)" --duration 0.4 $FROM $TO >&2
  else
    adb -s "$(get_android_serial)" shell input swipe $FROM $TO 400
  fi
else
  FLOW=$(timestamp_file "swipe" "yaml")
  printf 'appId: "*"\n---\n- swipe:\n    start: "%.0f%%,%.0f%%"\n    end: "%.0f%%,%.0f%%"\n' "${P[@]}" > "$FLOW"
  mst_flow "$FLOW" >&2
fi
RC=$?
[ $RC -eq 0 ] || { log "❌ vuốt hỏng (exit $RC)"; exit $RC; }

if [ "$VERIFY" -eq 1 ]; then
  wait_for_change "$BEFORE_SHOT"; RC=$?
  [ "$SHOT" -eq 1 ] && echo "$AFTER_SHOT"
  exit $RC
fi
[ "$SHOT" -eq 1 ] && { sleep 1; "$(dirname "$0")/screenshot.sh" --label swipe; }
exit 0
