#!/bin/bash
# Run Flutter integration_test on booted simulator
# Usage: ./run-integration-test.sh <project_path> <test_file> [--flavor FLAVOR]

source "$(dirname "$0")/_common.sh"

PROJECT="$1"
TEST_FILE="$2"
shift 2 2>/dev/null

FLAVOR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --flavor) FLAVOR="--flavor $2"; shift 2 ;;
    *) shift ;;
  esac
done

if [ -z "$PROJECT" ] || [ -z "$TEST_FILE" ]; then
  cat <<EOF >&2
Usage: $0 <project_path> <test_file> [--flavor FLAVOR]

Example:
  $0 /Volumes/hai/itg-mobile integration_test/audit_demo_test.dart --flavor staging

Note: Make sure simulator is booted + integration_test deps installed in project pubspec.
EOF
  exit 1
fi

PLATFORM=$(get_platform)
case "$PLATFORM" in
  ios)
    UDID=$(get_ios_udid)
    log "🧪 Running integration test"
    log "   Project: $PROJECT"
    log "   Test: $TEST_FILE"
    log "   Device: $UDID"
    log "   Flavor: ${FLAVOR:-(none)}"

    cd "$PROJECT" || exit 1
    flutter test "$TEST_FILE" -d "$UDID" $FLAVOR --reporter expanded
    ;;
  android)
    SERIAL=$(get_android_serial)
    log "🧪 Running integration test on Android $SERIAL"
    cd "$PROJECT" || exit 1
    flutter test "$TEST_FILE" -d "$SERIAL" $FLAVOR --reporter expanded
    ;;
  *) log "❌ No device booted"; exit 1 ;;
esac
