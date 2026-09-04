#!/bin/bash
# Pixel-diff a screenshot against a baseline (v2.0)
# Usage: ./image-diff.sh <baseline.png> <candidate.png> [--threshold 1.0]
#                        [--tolerance 12] [--ignore X,Y,W,H] [--ignore-status-bar]
#                        [--out diff.png]
# Prints JSON. Exit: 0 PASS · 3 DRIFT · 2 error.
#
# Read the returned diff_pct/regions FIRST — only spend vision tokens on the
# diff PNG when the verdict is DRIFT. Regions tell you where to look.

source "$(dirname "$0")/_common.sh"

BASE="$1"; CAND="$2"
if [ -z "$BASE" ] || [ -z "$CAND" ]; then
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
shift 2

HAS_OUT=0
for a in "$@"; do [ "$a" = "--out" ] && HAS_OUT=1; done
EXTRA=()
if [ "$HAS_OUT" -eq 0 ]; then
  EXTRA=(--out "$(timestamp_file "diff" "png")")
fi

python3 "$(dirname "$0")/image-diff.py" "$BASE" "$CAND" "${EXTRA[@]}" "$@"
