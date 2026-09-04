#!/bin/bash
# Manage visual baselines for the regression suite (v2.0)
# Usage:
#   ./baseline.sh list [project] [suite]        # what's recorded, when, on which device
#   ./baseline.sh show <project> <suite> <file> # print absolute path
#   ./baseline.sh accept <project> <suite> <file> <png>   # promote a screenshot
#   ./baseline.sh orphans <project>             # baselines no suite case references
#
# Baselines live in baselines/<project>/<suite>/<file>.png next to a .meta.json
# recording device + capture width — a diff across different devices is noise.

source "$(dirname "$0")/_common.sh"
SKILL_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BASE_DIR="$SKILL_ROOT/baselines"
CMD="${1:-list}"; shift 2>/dev/null

case "$CMD" in
  list)
    P="${1:-}"; S="${2:-}"
    ROOT="$BASE_DIR${P:+/$P}${S:+/$S}"
    [ ! -d "$ROOT" ] && { echo "(no baselines under ${ROOT#$SKILL_ROOT/})"; exit 0; }
    COUNT=$(find "$ROOT" -name '*.png' | wc -l | tr -d ' ')
    [ "$COUNT" = "0" ] && { echo "(chưa có baseline nào dưới ${ROOT#$SKILL_ROOT/} — chạy run-suite.sh --update-baseline)"; exit 0; }
    find "$ROOT" -name '*.png' | sort | while read -r f; do
      META="$f.meta.json"
      INFO="—"
      [ -f "$META" ] && INFO=$(python3 -c "
import json,sys
m=json.load(open('$META'))
print(f\"{m.get('created','?')}  {m.get('device','?')}  w={m.get('width') or 'full'}  {m.get('case','')}\")" 2>/dev/null)
      SIZE=$(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixel/{printf "%s ", $2}')
      echo "📸 ${f#$BASE_DIR/}  [${SIZE% }]  $INFO"
    done
    ;;
  show)
    echo "$BASE_DIR/$1/$2/$3"
    ;;
  accept)
    P="$1"; S="$2"; F="$3"; SRC="$4"
    [ -z "$SRC" ] || [ ! -f "$SRC" ] && { log "❌ usage: accept <project> <suite> <file.png> <source.png>"; exit 2; }
    DST="$BASE_DIR/$P/$S/$F"
    mkdir -p "$(dirname "$DST")"
    cp "$SRC" "$DST"
    W=$(sips -g pixelWidth "$DST" 2>/dev/null | awk '/pixelWidth/{print $2}')
    DEV=$(xcrun simctl list devices booted 2>/dev/null | grep -oE '^\s+[A-Za-z].*\(' | head -1 | sed 's/($//;s/[ (]*$//;s/^ *//')
    python3 - "$DST" "$W" "$DEV" "$S" "$F" <<'PY'
import json,sys,datetime
dst,w,dev,suite,f=sys.argv[1:6]
json.dump({"created":datetime.datetime.now().isoformat(timespec="seconds"),
           "device":dev or "unknown","width":int(w) if w.isdigit() else None,
           "suite":suite,"case":f.rsplit(".",1)[0],"accepted_manually":True},
          open(dst+".meta.json","w"),indent=2)
PY
    echo "✅ baseline accepted: ${DST#$SKILL_ROOT/}"
    ;;
  orphans)
    P="$1"
    [ -z "$P" ] && { log "❌ usage: orphans <project>"; exit 2; }
    python3 - "$SKILL_ROOT" "$P" <<'PY'
import os,sys,glob,yaml
root,proj=sys.argv[1],sys.argv[2]
refs=set()
for p in glob.glob(os.path.join(root,"suite",proj,"*.y*ml")):
    doc=yaml.safe_load(open(p)) or {}
    suite=doc.get("suite") or os.path.splitext(os.path.basename(p))[0]
    for c in doc.get("cases") or []:
        if c.get("lane","visual")=="visual":
            refs.add((suite, c.get("baseline") or f"{c.get('id')}.png"))
base=os.path.join(root,"baselines",proj)
found=False
for d,_,files in os.walk(base):
    for f in files:
        if not f.endswith(".png"): continue
        key=(os.path.basename(d), f)
        if key not in refs:
            found=True; print("🗑  orphan:", os.path.relpath(os.path.join(d,f), root))
print("✅ no orphans" if not found else "")
PY
    ;;
  *)
    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
