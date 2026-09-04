#!/bin/bash
# Lane 0 — Capability probe (run ONCE per session, before choosing a test lane).
# Answers the 3 questions that decide HOW to drive the app, so the session never
# rediscovers them by trial-and-error:
#   1. Which device is booted?
#   2. Which app/flavor is actually RUNNING? (often not the one you assume)
#   3. Does the app expose widget text to the a11y tree?  → tap strategy
#
# Why it matters (proven on itg-mobile 2026-06-09): the app exposed NO text to
# either idb OR XCUITest, so `tapOn text` / `assertVisible` / tap-element.sh all
# miss. When a11y is blind, LOGIC must go through integration_test (in-process,
# reads the widget tree directly) and taps fall back to `tap.sh --pct` (coords
# read from a screenshot). When a11y is rich, black-box maestro text works.
#
# Usage: ./probe-capability.sh [--bundle-match REGEX]
#   --bundle-match  regex to pick the app among running UIKitApplications
#                   (default: itg|wssv|instagram|example)

source "$(dirname "$0")/_common.sh"

BUNDLE_MATCH="itg|wssv|instagram|example"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --bundle-match) BUNDLE_MATCH="$2"; shift 2 ;;
    *) shift ;;
  esac
done

UDID=$(get_ios_udid)
if [ -z "$UDID" ]; then
  echo "❌ No booted iOS simulator. (Android probe not implemented.)"
  exit 1
fi

echo "── 🧭 CAPABILITY PROBE ──────────────────────────────"
echo "device.udid : $UDID"

# 2. Running app + flavor (the foreground/most-recent app matching the regex)
RUNNING=$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null \
  | grep "UIKitApplication" \
  | sed -E 's/.*UIKitApplication:([^[]+)\[.*/\1/' \
  | grep -iE "$BUNDLE_MATCH" \
  | head -1)
if [ -n "$RUNNING" ]; then
  case "$RUNNING" in
    *.dev|*dev)   FLAVOR="dev" ;;
    *.stg|*stg|*staging) FLAVOR="staging" ;;
    *.prod|*prod) FLAVOR="prod" ;;
    *) FLAVOR="(unknown — inspect bundle)" ;;
  esac
  echo "app.bundle  : $RUNNING"
  echo "app.flavor  : $FLAVOR   ⚠️ confirm this is the flavor you mean"
  echo "app.process : Runner    (logs: predicate 'process == \"Runner\"')"
else
  echo "app.bundle  : (none matching /$BUNDLE_MATCH/ running — launch it first)"
fi

# 3. a11y text capability: dump hierarchy, count text nodes that are NOT the
#    iOS status bar. Near-zero ⇒ a11y-blind ⇒ integration_test + --pct lane.
HIER=$("$(dirname "$0")/hierarchy.sh" --save 2>/dev/null | grep -oE '/[^ ]+\.json' | tail -1)
A11Y_COUNT=-1
if [ -n "$HIER" ] && [ -f "$HIER" ]; then
  A11Y_COUNT=$(python3 - "$HIER" <<'PY'
import json,sys,re
try:
    d=json.load(open(sys.argv[1]))
except Exception:
    print(-1); sys.exit()
# status-bar / system chrome text to ignore
NOISE=re.compile(r'^\s*$|battery|wi-?fi|cellular|ssid|signal|\d{1,2}:\d{2}|bars|charged|^\.[a-z]')
n=0
def walk(x):
    global n
    if isinstance(x,dict):
        a=x.get('attributes',{})
        t=(a.get('accessibilityText') or a.get('text') or a.get('title') or '').strip()
        if t and not NOISE.search(t.lower()):
            n+=1
        for c in x.get('children',[]): walk(c)
walk(d)
print(n)
PY
)
fi

echo "a11y.appText: $A11Y_COUNT non-status-bar text node(s)"
if [ "$A11Y_COUNT" -ge 0 ] 2>/dev/null && [ "$A11Y_COUNT" -lt 3 ]; then
  echo ""
  echo "🔴 a11y BLIND → black-box tap-by-text/assertVisible WILL miss."
  echo "   • LOGIC  → integration_test (find.text/byKey + expect). No screenshots."
  echo "   • TAP    → tap.sh --pct X Y  (read screenshot, tap by %)."
  echo "   • VISUAL → screenshot.sh (downscaled) at keystate; --full for Figma diff."
elif [ "$A11Y_COUNT" -ge 3 ] 2>/dev/null; then
  echo ""
  echo "🟢 a11y RICH → maestro text works."
  echo "   • TAP/ASSERT → tap.sh \"<text>\" + maestro assertVisible (cheap, deterministic)."
  echo "   • VISUAL → screenshot only for fidelity."
else
  echo "   (could not parse hierarchy — re-run, or assume a11y-blind)"
fi
echo "─────────────────────────────────────────────────────"
echo "💡 Cache this in memory/per-project/<project>/capability.yaml so the next"
echo "   session skips this probe."
