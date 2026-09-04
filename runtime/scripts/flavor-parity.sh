#!/bin/bash
# CROSS-FLAVOR CONTRACT PARITY (v1.6.0) — diff the API response shape of the
# SAME screen across two environments (dev vs staging). Catches contract drift
# BETWEEN environments — the exact itg-mobile case where dev BE still returned
# `auto_confirm_*` while staging returned `auto_read_*`.
#
# Capture flow (do the SAME navigation on each flavor, save each console log):
#   flutter run --flavor dev     ... > /tmp/dev.log     # open screen, toggle
#   flutter run --flavor staging ... > /tmp/stg.log     # same actions
#   ./flavor-parity.sh /tmp/dev.log /tmp/stg.log
#
# Optional labels:  ./flavor-parity.sh dev.log stg.log --labels dev,staging
#
# Reports per shared endpoint: keys only-in-A, only-in-B, common count.
# Any only-in-X key = a field one env exposes and the other doesn't = drift.

source "$(dirname "$0")/_common.sh"
source "$(dirname "$0")/_api.sh"

LOG_A=""; LOG_B=""; LABELS="A,B"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --labels) LABELS="$2"; shift 2 ;;
    -*) shift ;;
    *) if [ -z "$LOG_A" ]; then LOG_A="$1"; elif [ -z "$LOG_B" ]; then LOG_B="$1"; fi; shift ;;
  esac
done

[ -f "$LOG_A" ] && [ -f "$LOG_B" ] || {
  echo "Usage: $0 <logA> <logB> [--labels dev,staging]" >&2; exit 1; }

LABELS="$LABELS" python3 - "$LOG_A" "$LOG_B" <<'PY'
import sys, re, os, json, urllib.parse as up
from collections import defaultdict

la, lb = (os.environ.get("LABELS","A,B").split(",") + ["A","B"])[:2]
resp_re = re.compile(r'(?:POST|GET|PUT|PATCH|DELETE)\s+API\s+(\S+?):\s*response:\s*(\d+)', re.I)
body_re = re.compile(r'BODY:\s*(\{.*\}|\[.*\])\s*$')

def ep_keys(path):
    out = defaultdict(set)
    pending = None
    for ln in open(path, errors="replace").read().splitlines():
        m = resp_re.search(ln)
        if m: pending = m.group(1); continue
        b = body_re.search(ln)
        if b and pending:
            url, pending = pending, None
            try: doc = json.loads(b.group(1))
            except Exception: continue
            data = doc.get("data", doc) if isinstance(doc, dict) else doc
            if isinstance(data, dict):
                out[up.urlparse(url).path].update(data.keys())
    return out

A, B = ep_keys(sys.argv[1]), ep_keys(sys.argv[2])
shared = sorted(set(A) & set(B))

print(f"── 🔀 CROSS-FLAVOR PARITY  ({la} ↔ {lb}) ─────────────")
if not shared:
    print("⚠️  No common endpoint with JSON bodies in both logs.")
    only_a, only_b = sorted(set(A)-set(B)), sorted(set(B)-set(A))
    if only_a: print(f"   endpoints only in {la}: {only_a}")
    if only_b: print(f"   endpoints only in {lb}: {only_b}")
    sys.exit(0)

drift_found = 0
for p in shared:
    only_a = sorted(A[p] - B[p])
    only_b = sorted(B[p] - A[p])
    common = len(A[p] & B[p])
    head = "🔴 DRIFT" if (only_a or only_b) else "✅ match"
    print(f"\n{head}  {p}   ({common} chung)")
    if only_a:
        drift_found += 1
        print(f"   chỉ ở {la}: {', '.join(only_a)}")
    if only_b:
        drift_found += 1
        print(f"   chỉ ở {lb}: {', '.join(only_b)}")

print("─────────────────────────────────────────────────────")
if drift_found:
    print(f"🔴 {drift_found} field-set khác nhau → contract drift giữa {la} và {lb}.")
    print("   Code chỉ map đúng 1 env → env kia field về null. Deploy lệch hoặc đổi tên field.")
sys.exit(3 if drift_found else 0)
PY
