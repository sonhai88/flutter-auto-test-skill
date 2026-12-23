#!/bin/bash
# Kiểm TRƯỚC khi chạm vào máy: đúng máy, không ai khác đang dùng, đúng app ở trên cùng.
#
# Đã trả giá: hai phiên agent dùng chung một simulator, tap của phiên này rơi vào app
# của phiên kia; app khác tự bật lên giữa chừng, ảnh chụp ra màn lạ và bị đọc thành bug.
#
#   device-guard.sh --project /path/app --app "Tên hiển thị|bundle.id"
#     --project  thư mục app của mình; tiến trình chạy từ đây không bị coi là của người khác
#     --app      iOS: tên hiển thị dưới icon · Android: application id
#
# Exit 0 = được chạm · 3 = DỪNG (lý do in ra). Không kill hay tắt gì của phiên khác.

source "$(dirname "$0")/_common.sh"

PROJECT=""; APP=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT=$(cd "$2" 2>/dev/null && pwd -P); shift 2 ;;
    --app) APP="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 1 ;;
  esac
done
BAD=0
no() { echo "❌ $1"; BAD=1; }

# 1. Đúng một máy, hoặc đã ghim
BOOTED=$( { xcrun simctl list devices booted 2>/dev/null | grep -oE '[A-F0-9-]{36}'
            adb devices 2>/dev/null | awk '/\tdevice$/ {print $1}'; } )
COUNT=$(grep -c . <<< "$BOOTED")
ID=$(get_device_id)
[ -n "$ID" ] || { no "không có máy nào đang bật (simx launch <tên>)"; exit 3; }
if [ -n "${FAT_DEVICE:-}" ]; then
  grep -qxF "$FAT_DEVICE" <<< "$BOOTED" || { no "FAT_DEVICE=$FAT_DEVICE không bật"; exit 3; }
elif [ "$COUNT" -gt 1 ]; then
  no "$COUNT máy đang bật mà chưa ghim → export FAT_DEVICE=<một trong số này>:"
  sed 's/^/     /' <<< "$BOOTED"
fi
echo "📱 máy: $ID ($(get_platform))"

# 2. Phiên khác đang giữ máy này?
while read -r pid cmd; do
  [ -n "$pid" ] || continue
  cwd=$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
  if [ -n "$PROJECT" ] && [[ "$cwd" == "$PROJECT"* ]]; then continue; fi
  no "tiến trình $pid đang dùng máy này, chạy từ ${cwd:-?}: ${cmd:0:90}"
done < <(ps -axo pid=,command= | grep -F -- "$ID" \
          | grep -E 'flutter_tools|maestro|xcodebuild|flutter (run|test|drive)' | grep -v grep)
[ $BAD -eq 1 ] && echo "   → bật máy khác rồi export FAT_DEVICE; đừng kill phiên kia."

# 3. App nào đang ở trên cùng?
if [ -n "$APP" ]; then
  case "$(get_platform)" in
    ios)
      IDB=$(idb_bin)
      [ -n "$IDB" ] && FRONT=$("$IDB" ui describe-all --udid "$ID" 2>/dev/null | python3 -c '
import json, sys
try: tree = json.load(sys.stdin)
except Exception: sys.exit()
print(next((n.get("AXLabel") or "" for n in tree if n.get("type") == "Application"), ""))') ;;
    android)
      FRONT=$(adb -s "$ID" shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' \
              | grep -oE '[A-Za-z0-9_.]+/' | tr -d /) ;;
  esac
  if [ -z "${FRONT:-}" ]; then
    no "không đọc được app đang ở trên cùng → chụp screenshot.sh và nhìn trước khi chạm"
  elif [ "$FRONT" != "$APP" ]; then
    no "đang ở app \"$FRONT\", không phải \"$APP\" → mở lại app rồi mới chạm"
  else echo "🪟 app: $FRONT"; fi
fi

[ $BAD -eq 0 ] && { echo "✅ được chạm"; exit 0; }
exit 3
