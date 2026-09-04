#!/bin/bash
# Run Flutter integration_test on booted simulator — HARDENED (v1.8)
# Usage: ./run-integration-test.sh <project_path> <test_file> [--flavor F] [--timeout S]
#
# Hardening vs v1.3:
#   • Portable WATCHDOG (default 360s) — a VM-handshake hang can no longer wedge
#     the session (it hung 12 min once). On timeout: kill the run, exit 124.
#   • AUTO-FLAVOR — if --flavor omitted, derive it from the RUNNING app's bundle
#     suffix (.dev/.stg/.prod) so the test build matches what's installed and
#     doesn't trigger a surprise full rebuild for a different flavor.

source "$(dirname "$0")/_common.sh"

PROJECT="$1"
TEST_FILE="$2"
shift 2 2>/dev/null

FLAVOR=""
TIMEOUT=360
while [[ $# -gt 0 ]]; do
  case "$1" in
    --flavor) FLAVOR="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    *) shift ;;
  esac
done

if [ -z "$PROJECT" ] || [ -z "$TEST_FILE" ]; then
  cat <<EOF >&2
Usage: $0 <project_path> <test_file> [--flavor F] [--timeout S]
Example:
  $0 /Volumes/hai/itg-mobile integration_test/audit_user_info_test.dart
  (flavor auto-detected from the running app if omitted)
EOF
  exit 1
fi

PLATFORM=$(get_platform)
[ "$PLATFORM" = "none" ] && { log "❌ No device booted"; exit 1; }

if [ "$PLATFORM" = "ios" ]; then
  DEVICE=$(get_ios_udid)
  # Auto-detect flavor from the running app bundle suffix
  if [ -z "$FLAVOR" ]; then
    BUNDLE=$(xcrun simctl spawn "$DEVICE" launchctl list 2>/dev/null \
      | grep "UIKitApplication" \
      | sed -E 's/.*UIKitApplication:([^[]+)\[.*/\1/' \
      | grep -iE "itg|wssv|instagram|example" | head -1)
    case "$BUNDLE" in
      *.dev) FLAVOR="dev" ;;
      *.stg) FLAVOR="staging" ;;
      *.prod) FLAVOR="prod" ;;
    esac
    [ -n "$FLAVOR" ] && log "🎚  auto-flavor: $FLAVOR (from $BUNDLE)"
  fi
else
  DEVICE=$(get_android_serial)
fi

FLAVOR_ARG=""
[ -n "$FLAVOR" ] && FLAVOR_ARG="--flavor $FLAVOR"

log "🧪 integration_test  project=$PROJECT  test=$TEST_FILE  device=$DEVICE  flavor=${FLAVOR:-none}  timeout=${TIMEOUT}s"

cd "$PROJECT" || exit 1

# Portable watchdog: run flutter test in background, kill it if it exceeds
# TIMEOUT (macOS has no `timeout` by default).
flutter test "$TEST_FILE" -d "$DEVICE" $FLAVOR_ARG --reporter expanded &
RUN_PID=$!

( sleep "$TIMEOUT"; kill -0 "$RUN_PID" 2>/dev/null && {
    log "⏱️  TIMEOUT ${TIMEOUT}s — killing run (likely VM-handshake hang)."
    pkill -P "$RUN_PID" 2>/dev/null; kill -9 "$RUN_PID" 2>/dev/null
  } ) &
WATCHDOG_PID=$!

wait "$RUN_PID" 2>/dev/null
CODE=$?
kill "$WATCHDOG_PID" 2>/dev/null

if [ "$CODE" -eq 137 ] || [ "$CODE" -eq 143 ]; then
  log "❌ run killed by watchdog (exit $CODE → reporting 124)"
  exit 124
fi
exit "$CODE"
