#!/bin/bash
# Gõ chữ vào ô đang focus
# Usage: ./type-text.sh "hello@example.com"
#
# Gõ cả chuỗi một lần là rơi ký tự (idb lẫn adb) → chia đoạn 4 ký tự.
# Không driver nào gõ được chữ Nhật/Trung/Hàn: báo lỗi ngay thay vì gõ thiếu.

source "$(dirname "$0")/_common.sh"

TEXT="$1"
if [ -z "$TEXT" ]; then
  echo "Usage: $0 <text>" >&2
  exit 1
fi

if ! LC_ALL=C grep -q '^[ -~]*$' <<< "$TEXT"; then
  log "❌ chuỗi có ký tự ngoài ASCII — idb/adb không gõ được."
  log "   Dùng từ khoá ASCII có sẵn trong dữ liệu, hoặc widget test: tester.enterText(finder, 'かな')"
  exit 2
fi

IDB=$(idb_bin)
log "⌨️  Typing ${#TEXT} ký tự"
case "$(get_platform)" in
  ios)
    if [ -n "$IDB" ]; then
      for ((i = 0; i < ${#TEXT}; i += 4)); do
        # `--`: đoạn bắt đầu bằng dấu gạch không bị hiểu là tham số
        "$IDB" ui text --udid "$(get_ios_udid)" -- "${TEXT:i:4}" || exit 1
        sleep 0.2
      done
      exit 0
    fi ;;
  android)
    for ((i = 0; i < ${#TEXT}; i += 4)); do
      CHUNK="${TEXT:i:4}"
      adb -s "$(get_android_serial)" shell "input text $(printf '%q' "${CHUNK// /%s}")" || exit 1
      sleep 0.4
    done
    exit 0 ;;
  *) log "❌ No device booted"; exit 1 ;;
esac

TMP_FLOW=$(timestamp_file "type-flow" "yaml")
printf 'appId: "*"\n---\n- inputText: "%s"\n' "$TEXT" > "$TMP_FLOW"
mst_flow "$TMP_FLOW"
