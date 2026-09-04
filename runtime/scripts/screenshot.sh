#!/bin/bash
# Capture screenshot from booted device
# Usage: ./screenshot.sh [output_path] [--label some-label] [--full] [--width N]
# Output: prints path to PNG file
#
# TOKEN OPTIMIZATION (v1.7): by default the captured PNG is DOWNSCALED to
# --width (default 600px) before returning. A retina iOS shot is 1179x2556
# (~3M px) → reading it costs ~4x the tokens of a 600px-wide copy that is
# still perfectly legible for UI/state checks. Use --full ONLY when you need
# pixel-accurate Figma diffing (then read the full-res file).

source "$(dirname "$0")/_common.sh"

LABEL="${LABEL:-screen}"
OUTPUT=""
FULL=0
WIDTH=600

while [[ $# -gt 0 ]]; do
  case "$1" in
    --label) LABEL="$2"; shift 2 ;;
    --full) FULL=1; shift ;;
    --width) WIDTH="$2"; shift 2 ;;
    *) OUTPUT="$1"; shift ;;
  esac
done

[ -z "$OUTPUT" ] && OUTPUT=$(timestamp_file "$LABEL" "png")

PLATFORM=$(get_platform)
case "$PLATFORM" in
  ios)
    UDID=$(get_ios_udid)
    log "📸 iOS screenshot: $UDID → $OUTPUT"
    xcrun simctl io "$UDID" screenshot "$OUTPUT" 2>&1 | grep -v "Detected file type" >&2
    ;;
  android)
    SERIAL=$(get_android_serial)
    log "📸 Android screenshot: $SERIAL → $OUTPUT"
    adb -s "$SERIAL" exec-out screencap -p > "$OUTPUT"
    ;;
  none)
    log "❌ No device/simulator booted"
    exit 1
    ;;
esac

# Downscale for cheap reads unless --full requested. sips ships with macOS.
if [ "$FULL" -eq 0 ] && command -v sips >/dev/null 2>&1; then
  ORIG_W=$(sips -g pixelWidth "$OUTPUT" 2>/dev/null | awk '/pixelWidth/{print $2}')
  if [ -n "$ORIG_W" ] && [ "$ORIG_W" -gt "$WIDTH" ]; then
    sips --resampleWidth "$WIDTH" "$OUTPUT" >/dev/null 2>&1 \
      && log "🪶 downscaled ${ORIG_W}px → ${WIDTH}px (use --full for pixel-diff)"
  fi
fi

echo "$OUTPUT"
