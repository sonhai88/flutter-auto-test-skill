#!/bin/bash
# Stream Flutter/native logs from booted device
# Usage: ./stream-logs.sh [--seconds N] [--filter PATTERN] [--bundle BUNDLE_ID]
# Output: log lines, parseable

source "$(dirname "$0")/_common.sh"
source "$(dirname "$0")/_api.sh"

SECONDS_LIMIT=10
FILTER=""
BUNDLE=""
AUDIT=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --seconds) SECONDS_LIMIT="$2"; shift 2 ;;
    --filter) FILTER="$2"; shift 2 ;;
    --bundle) BUNDLE="$2"; shift 2 ;;
    --audit) AUDIT=1; shift ;;
    *) shift ;;
  esac
done

# --audit: turn a captured log into a triage — API health (non-2xx) +
# exception/jank classes — instead of a raw grep dump. Generic across stacks.
audit_log() {
  local f="$1"
  echo "── 🔎 RUNTIME AUDIT ─────────────────────────────────"
  local calls total bad
  calls=$(extract_api_calls "$f")
  total=$(printf '%s' "$calls" | grep -c .)
  if [ "$total" -gt 0 ]; then
    bad=$(printf '%s\n' "$calls" | awk -F'\t' 'NF && $2 !~ /^2/ {print}')
    echo "🌐 API calls: $total"
    if [ -n "$bad" ]; then
      echo "   🔴 non-2xx:"
      printf '%s\n' "$bad" | awk -F'\t' 'NF{printf "      [%s] %s\n",$2,$1}'
    else
      echo "   ✅ all 2xx"
    fi
  fi
  local exc
  exc=$(grep -inE "RenderFlex overflow|setState\(\) called after dispose|widget has been unmounted|PlatformException|MissingPluginException|SocketException|HandshakeException|Unhandled|EXCEPTION CAUGHT|Failed assertion|Skipped [0-9]+ frames" "$f" | head -25)
  echo "💥 Exceptions / jank:"
  if [ -n "$exc" ]; then printf '%s\n' "$exc" | sed 's/^/   /'; else echo "   ✅ none"; fi
  echo "─────────────────────────────────────────────────────"
}

PLATFORM=$(get_platform)
case "$PLATFORM" in
  ios)
    UDID=$(get_ios_udid)
    OUTPUT=$(timestamp_file "logs" "txt")
    log "📋 Streaming logs ${SECONDS_LIMIT}s from $UDID → $OUTPUT"

    # macOS doesn't have `timeout` by default — use background + kill pattern
    if [ -n "$BUNDLE" ]; then
      xcrun simctl spawn "$UDID" log stream --level=debug --predicate "process == \"${BUNDLE##*.}\"" > "$OUTPUT" 2>/dev/null &
    else
      xcrun simctl spawn "$UDID" log stream --level=debug > "$OUTPUT" 2>/dev/null &
    fi
    LOG_PID=$!
    sleep "$SECONDS_LIMIT"
    kill -TERM $LOG_PID 2>/dev/null
    wait $LOG_PID 2>/dev/null

    if [ $AUDIT -eq 1 ]; then
      audit_log "$OUTPUT"
    elif [ -n "$FILTER" ]; then
      grep -E "$FILTER" "$OUTPUT" | head -50
    else
      # Default: extract Flutter errors + exceptions
      grep -iE "(exception|error|flutter:|EXCEPTION CAUGHT|PlatformException|Unhandled)" "$OUTPUT" | head -30
    fi

    log "Full log: $OUTPUT"
    ;;
  android)
    SERIAL=$(get_android_serial)
    OUTPUT=$(timestamp_file "logs-android" "txt")
    log "📋 Streaming Android logs ${SECONDS_LIMIT}s"
    adb -s "$SERIAL" logcat > "$OUTPUT" 2>/dev/null &
    LOG_PID=$!
    sleep "$SECONDS_LIMIT"
    kill -TERM $LOG_PID 2>/dev/null
    wait $LOG_PID 2>/dev/null
    if [ $AUDIT -eq 1 ]; then
      audit_log "$OUTPUT"
    else
      grep -iE "(flutter|exception|error)" "$OUTPUT" | head -50
    fi
    ;;
  *) log "❌ No device booted"; exit 1 ;;
esac
