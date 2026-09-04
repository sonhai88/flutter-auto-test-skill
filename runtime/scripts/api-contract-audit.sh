#!/bin/bash
# API CONTRACT DRIFT audit (v1.6.0) — graduate the manual catch from the
# itg-mobile task-044 session into an automated check.
#
# Two drift classes it catches from a runtime log:
#   1. SILENT NULL  — code reads field X, but the API response never contains X
#      → store deserialises to default (false/null), UI shows wrong value, NO
#        error, NO crash. `flutter analyze` is green. (--expect mode)
#   2. WRITE NO-ECHO — app PATCHes `field=X`, but X never appears in ANY response
#      → field name mismatch / stale-env BE (the exact `auto_confirm_*` vs
#        `auto_read_*` dev↔staging case). (automatic)
#
# Usage:
#   ./api-contract-audit.sh <flutter_run_log> [--expect f1,f2,...]
#   ./api-contract-audit.sh --capture --bundle com.wssv.itg.dev --seconds 25 [--expect ...]
#
# Input = the `flutter run` CONSOLE log (where base_api prints full BODY).
# `--capture` falls back to device syslog via stream-logs (may truncate bodies).

source "$(dirname "$0")/_common.sh"
source "$(dirname "$0")/_api.sh"

LOGFILE=""
EXPECT=""
CAPTURE=0
SECONDS_LIMIT=25
BUNDLE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --expect) EXPECT="$2"; shift 2 ;;
    --capture) CAPTURE=1; shift ;;
    --seconds) SECONDS_LIMIT="$2"; shift 2 ;;
    --bundle) BUNDLE="$2"; shift 2 ;;
    -*) shift ;;
    *) LOGFILE="$1"; shift ;;
  esac
done

if [ $CAPTURE -eq 1 ]; then
  log "📋 Capturing ${SECONDS_LIMIT}s (interact with the app now)…"
  LOGFILE=$(timestamp_file "api-capture" "txt")
  UDID=$(get_ios_udid)
  if [ -n "$BUNDLE" ]; then
    xcrun simctl spawn "$UDID" log stream --level=debug --predicate "process == \"${BUNDLE##*.}\"" > "$LOGFILE" 2>/dev/null &
  else
    xcrun simctl spawn "$UDID" log stream --level=debug > "$LOGFILE" 2>/dev/null &
  fi
  LOG_PID=$!; sleep "$SECONDS_LIMIT"; kill -TERM $LOG_PID 2>/dev/null; wait $LOG_PID 2>/dev/null
fi

[ -z "$LOGFILE" ] && { echo "Usage: $0 <flutter_run_log> [--expect a,b] | --capture --bundle ID" >&2; exit 1; }
[ -f "$LOGFILE" ] || { log "❌ log not found: $LOGFILE"; exit 1; }

EXPECT="$EXPECT" python3 - "$LOGFILE" <<'PY'
import sys, re, os, json, urllib.parse as up
from collections import defaultdict, OrderedDict

path = sys.argv[1]
expect = [s.strip() for s in os.environ.get("EXPECT","").split(",") if s.strip()]
txt = open(path, errors="replace").read()
lines = txt.splitlines()

resp_re = re.compile(r'(?:POST|GET|PUT|PATCH|DELETE)\s+API\s+(\S+?):\s*response:\s*(\d+)', re.I)
body_re = re.compile(r'BODY:\s*(\{.*\}|\[.*\])\s*$')

# endpoint path -> set of data keys ever returned
ep_keys = defaultdict(set)
all_returned = set()
truncated = []   # body bắt đầu nhưng bị cắt trong log (Flutter print ~1KB limit)
body_start = re.compile(r'BODY:\s*[\{\[]')
pending = None
for ln in lines:
    m = resp_re.search(ln)
    if m:
        pending = (m.group(1), m.group(2)); continue
    b = body_re.search(ln)
    if b and pending:
        url, status = pending; pending = None
        try: doc = json.loads(b.group(1))
        except Exception:
            truncated.append(url); continue
        data = doc.get("data", doc) if isinstance(doc, dict) else doc
        path_only = up.urlparse(url).path
        if isinstance(data, dict):
            for k in data:
                ep_keys[path_only].add(k); all_returned.add(k)
    elif body_start.search(ln) and pending:
        # BODY mở ngoặc nhưng dòng không kết thúc đúng → bị cắt trong log
        truncated.append(pending[0]); pending = None

# fields the app REQUESTED to write — require a `value` sibling so we only pick
# real update bodies ({"field":"X","value":…}) / app logs (field=X value=…), NOT
# a stray `"field":"email"` in a validation error or a `?field=` query string.
requested = OrderedDict()
for m in re.finditer(r'"field"\s*:\s*"([^"]+)"\s*,\s*"value"', txt): requested[m.group(1)] = True
for m in re.finditer(r'\bfield=([A-Za-z0-9_]+)\s+value=', txt): requested.setdefault(m.group(1), True)

print("── 🔌 API CONTRACT DRIFT AUDIT ──────────────────────")
if not ep_keys:
    print("⚠️  No API responses with a JSON body found in log.")
    print("    (Đúng log `flutter run` console chưa? base_api in `BODY: {...}`)")
    sys.exit(0)

print("📡 Endpoints + data keys returned:")
for p, keys in ep_keys.items():
    print(f"   {p}")
    print(f"      {', '.join(sorted(keys))}")

if truncated:
    print("\n⚠️  Body bị CẮT trong log (Flutter print ~1KB) — KHÔNG audit được field, đừng kết luận 'thiếu':")
    for u in dict.fromkeys(truncated):
        print(f"   {up.urlparse(u).path}")
    print("   → response lớn: dùng network proxy (mitmproxy) hoặc grep field cụ thể trong log gốc.")

# Class 2 — WRITE NO-ECHO (automatic)
print("\n✍️  Fields app tried to WRITE (field=…):")
if not requested:
    print("   (none seen)")
else:
    drift = [f for f in requested if f not in all_returned]
    print(f"   requested: {', '.join(requested)}")
    if drift:
        print(f"   🔴 DRIFT — requested but NEVER returned by API: {', '.join(drift)}")
        print("      → tên field code ≠ BE (stale env / contract drift). PATCH sẽ vô nghĩa.")
    else:
        print("   ✅ every requested field appears in some response")

# Class 1 — SILENT NULL (--expect)
if expect:
    print("\n🔎 --expect (field code ĐỌC từ response):")
    missing = [f for f in expect if f not in all_returned]
    if missing:
        print(f"   🔴 SILENT NULL — code đọc nhưng API KHÔNG trả: {', '.join(missing)}")
        print("      → deserialise = default (false/null), UI sai mà KHÔNG lỗi. Đây là bug analyze-sạch.")
    else:
        print("   ✅ mọi field expected đều có trong response")

rc = 0
if requested and [f for f in requested if f not in all_returned]: rc = 3
if expect and [f for f in expect if f not in all_returned]: rc = 3
print("─────────────────────────────────────────────────────")
sys.exit(rc)
PY
