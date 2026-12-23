#!/bin/bash
# Common helpers for runtime audit scripts
# Source this from other scripts: source "$(dirname "$0")/_common.sh"

# Ensure Maestro is in PATH
export PATH="$HOME/.maestro/bin:$PATH"
export MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED=true

# Artifacts folder (gitignored)
ARTIFACTS_DIR="${ARTIFACTS_DIR:-$HOME/.flutter-auto-test/artifacts/$(date +%Y-%m-%d)}"
mkdir -p "$ARTIFACTS_DIR"

# Chọn máy (v2.3): đặt FAT_DEVICE=<udid|serial> để ghim ĐÚNG một máy. Không đặt thì
# lấy máy đầu tiên đang bật — chỉ an toàn khi có đúng một máy (xem device-guard.sh).
_is_udid() { [[ "$1" =~ ^[A-F0-9]{8}(-[A-F0-9]{4}){3}-[A-F0-9]{12}$ ]]; }

get_ios_udid() {
  if [ -n "${FAT_DEVICE:-}" ]; then
    _is_udid "$FAT_DEVICE" && echo "$FAT_DEVICE"
    return 0
  fi
  xcrun simctl list devices booted 2>/dev/null \
    | grep -oE '\([A-F0-9-]{36}\)' \
    | head -1 \
    | tr -d '()'
}

get_android_serial() {
  if [ -n "${FAT_DEVICE:-}" ]; then
    _is_udid "$FAT_DEVICE" || echo "$FAT_DEVICE"
    return 0
  fi
  adb devices 2>/dev/null | grep -v "List of" | awk '/device$/ {print $1; exit}'
}

# Detect which platform is available (prefer iOS)
get_platform() {
  if [ -n "$(get_ios_udid)" ]; then
    echo "ios"
  elif [ -n "$(get_android_serial)" ]; then
    echo "android"
  else
    echo "none"
  fi
}

get_device_id() {
  case "$(get_platform)" in
    ios) get_ios_udid ;;
    android) get_android_serial ;;
  esac
}

# Maestro LUÔN kèm --device: không kèm thì nó tự chọn máy, có emulator Android
# đang bật là tap sang đó trong khi screenshot.sh chụp iOS.
mst() { maestro --device "$(get_device_id)" "$@"; }

# Chạy một flow, in vài dòng cuối nhưng GIỮ exit code (`maestro | tail` luôn ra 0
# nên tap trượt từng được tính là PASS).
mst_flow() {
  local out rc
  out=$(mst test "$1" 2>&1); rc=$?
  echo "$out" | tail -"${2:-5}"
  return $rc
}

# idb (nếu có): tap tức thì, trong khi maestro mất 8–9 giây mỗi phát.
# pip --user không đưa idb vào PATH.
idb_bin() {
  command -v idb 2>/dev/null && return 0
  ls "$HOME"/Library/Python/*/bin/idb 2>/dev/null | head -1
}

# "W H" theo điểm (iOS, cần idb) hoặc pixel (Android)
screen_size() {
  case "$(get_platform)" in
    ios) "$(idb_bin)" describe --udid "$(get_ios_udid)" --json 2>/dev/null | python3 -c '
import json, sys
d = json.load(sys.stdin)["screen_dimensions"]; print(d["width_points"], d["height_points"])' ;;
    android) adb -s "$(get_android_serial)" shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1 | tr x ' ' ;;
  esac
}

# % → toạ độ thiết bị. pct_to_xy 50 9.5
pct_to_xy() {
  local size; size=$(screen_size)
  [ -n "$size" ] || return 1
  python3 -c '
import sys
px, py, w, h = map(float, sys.argv[1:5]); print(round(px*w/100), round(py*h/100))' "$1" "$2" $size
}

# % ảnh khác nhau giữa hai ảnh chụp, bỏ thanh trạng thái và thanh home
# (thanh home của iOS tự đổi màu mỗi khi chạm → tap trượt vẫn ra 0.245%)
screen_diff() {
  python3 "$(dirname "${BASH_SOURCE[0]}")/image-diff.py" "$1" "$2" --tolerance 12 --threshold 100 \
      --ignore-status-bar --ignore "25%,97%,50%,3%" 2>/dev/null \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["diff_pct"])'
}

# Ảnh mốc: chụp tới khi hai khung liên tiếp trùng nhau. Lấy mốc lúc màn còn đang
# chuyển cảnh thì phần đuôi hoạt ảnh bị tính là "tap có tác dụng".
stable_shot() {
  local here prev cur diff i
  here="$(dirname "${BASH_SOURCE[0]}")"
  prev=$("$here/screenshot.sh" "$(timestamp_file "before-0" png)" 2>/dev/null)
  for i in 1 2 3 4; do
    sleep 0.4
    cur=$("$here/screenshot.sh" "$(timestamp_file "before-$i" png)" 2>/dev/null)
    diff=$(screen_diff "$prev" "$cur")
    prev="$cur"
    [ -n "$diff" ] && python3 -c "import sys; sys.exit(0 if $diff <= 0.02 else 1)" && { echo "$cur"; return 0; }
  done
  log "⚠️  màn không chịu đứng yên (${diff:-?}%) — --verify kém tin cậy trên màn có hoạt ảnh"
  echo "$prev"
}

# Màn có đổi so với ảnh $1 không? Chờ tối đa ~3 giây. Đường dẫn ảnh sau ở $AFTER_SHOT.
# Trả 4 khi không đổi: thao tác trượt / bị nuốt / màn đang đứng.
wait_for_change() {
  local before="$1" here i diff
  here="$(dirname "${BASH_SOURCE[0]}")"
  for i in 1 2 3; do
    sleep 0.7
    AFTER_SHOT=$("$here/screenshot.sh" --label after 2>/dev/null)
    diff=$(screen_diff "$before" "$AFTER_SHOT")
    if [ -n "$diff" ] && python3 -c "import sys; sys.exit(0 if $diff > 0.05 else 1)"; then
      log "✅ màn đổi ${diff}%"; return 0
    fi
  done
  log "❌ màn KHÔNG đổi (${diff:-?}%) — thao tác trượt hoặc bị nuốt: $AFTER_SHOT"
  return 4
}

# Timestamped filename
timestamp_file() {
  local prefix="${1:-out}"
  local ext="${2:-txt}"
  echo "$ARTIFACTS_DIR/${prefix}-$(date +%H%M%S).${ext}"
}

# Log to stderr (so stdout is clean for parseable output)
log() {
  echo "[$(date +%H:%M:%S)] $*" >&2
}
