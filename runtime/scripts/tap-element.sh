#!/bin/bash
# Tap an element by reading its REAL bounds from the UI hierarchy, then tapping
# the computed center (point coords, same unit as bounds). Kills the
# "%-vs-point" guessing + missed taps that plague `tap.sh --xy` on Flutter
# (whose a11y tree Maestro can't always target by text). (v1.6.0)
#
# Usage:
#   ./tap-element.sh "チャット設定"            # smallest node containing text → tap center
#   ./tap-element.sh "すべて" --right          # tap RIGHT edge of the row (toggles/switches)
#   ./tap-element.sh "有効にする" --right 28    # custom right inset (pt from right edge)
#   ./tap-element.sh "設定" --index 1          # 2nd match (0-based, reading order)
#   ./tap-element.sh "設定" --dry              # print computed (x,y)+bounds, DON'T tap
#
# Why "smallest node": Flutter merges siblings into giant a11y blocks. Matching
# on the smallest-area node containing the text avoids tapping a whole section.

source "$(dirname "$0")/_common.sh"

[ $# -eq 0 ] && { echo "Usage: $0 <text> [--right [INSET]] [--index N] [--dry]" >&2; exit 1; }

QUERY="$1"; shift
RIGHT=0
RIGHT_INSET=28
INDEX=0
DRY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --right)
      RIGHT=1
      # optional numeric inset right after --right
      if [[ "${2:-}" =~ ^[0-9]+$ ]]; then RIGHT_INSET="$2"; shift; fi
      shift ;;
    --index) INDEX="$2"; shift 2 ;;
    --dry) DRY=1; shift ;;
    *) shift ;;
  esac
done

HIER=$(timestamp_file "hierarchy" "json")
maestro hierarchy > "$HIER" 2>/dev/null

COORDS=$(python3 - "$HIER" "$QUERY" "$INDEX" "$RIGHT" "$RIGHT_INSET" <<'PY'
import sys, json, re
hier, query, index, right, inset = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
try:
    root = json.load(open(hier))
except Exception:
    sys.exit(0)

b_re = re.compile(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]')
matches = []

def walk(n):
    if not isinstance(n, dict):
        if isinstance(n, list):
            for c in n: walk(c)
        return
    a = n.get("attributes", {})
    txt = (a.get("text") or "") + " " + (a.get("accessibilityText") or "")
    b = a.get("bounds", "")
    m = b_re.search(b)
    if query.lower() in txt.lower() and m:
        x1, y1, x2, y2 = map(int, m.groups())
        if x2 > x1 and y2 > y1:
            matches.append((x1, y1, x2, y2, (x2-x1)*(y2-y1)))
    for c in n.get("children", []) or []:
        walk(c)

walk(root)
if not matches:
    sys.exit(0)
# smallest-area match first; stable reading order preserved within same node
matches.sort(key=lambda t: t[4])
if index >= len(matches):
    sys.stderr.write(f"⚠️ index {index} out of range — found {len(matches)} match(es)\n")
    sys.exit(0)  # no stdout → caller reports no-match (don't silently tap wrong node)
x1, y1, x2, y2, _ = matches[index]
cy = (y1 + y2) // 2
cx = (x2 - inset) if right else (x1 + x2) // 2
print(f"{cx} {cy} [{x1},{y1}][{x2},{y2}] matches={len(matches)}")
PY
)

if [ -z "$COORDS" ]; then
  log "❌ tap-element: no node matching '$QUERY' (hierarchy: $HIER)"
  exit 2
fi

X=$(echo "$COORDS" | awk '{print $1}')
Y=$(echo "$COORDS" | awk '{print $2}')
BOUNDS=$(echo "$COORDS" | awk '{print $3}')
NMATCH=$(echo "$COORDS" | awk '{print $4}')
log "🎯 '$QUERY' → ($X,$Y) bounds=$BOUNDS $NMATCH right=$RIGHT"

if [ $DRY -eq 1 ]; then
  echo "$X $Y $BOUNDS"
  exit 0
fi

FLOW=$(timestamp_file "tap-el" "yaml")
cat > "$FLOW" <<EOF
appId: "*"
---
- tapOn:
    point: "${X},${Y}"
EOF
maestro test "$FLOW" 2>&1 | tail -3
