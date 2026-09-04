#!/bin/bash
# Shared helpers for API-contract runtime checks (v1.6.0).
# Source AFTER _common.sh:  source "$(dirname "$0")/_api.sh"
#
# Parses the Flutter `flutter run` console log (the print() output), NOT raw
# device syslog — because that's where REST bodies land in this stack
# (base_api.dart prints `API <url>`, `POST API <url>: response: <code>`,
# `BODY: {json}`). Override the matchers via env for other log formats:
#   API_RESP_PAT  (default below) — line carrying URL + HTTP status
#   API_BODY_PAT  (default below) — line carrying the JSON body
#
# All parsing is python3-based (robust JSON) — no brittle grep on JSON.

# NOTE: set with single-quotes + [ -z ] guard, NOT ${VAR:-default} — a `}` inside
# a regex default closes the parameter expansion early and silently corrupts it.
if [ -z "$API_RESP_PAT" ]; then
  API_RESP_PAT='(?:POST|GET|PUT|PATCH|DELETE)\s+API\s+(\S+?):\s*response:\s*(\d+)'
fi
if [ -z "$API_BODY_PAT" ]; then
  API_BODY_PAT='BODY:\s*(\{.*\}|\[.*\])\s*$'
fi

# extract_api_calls <logfile>
# Emits TSV per resolved call:  url <TAB> status <TAB> json_body
# Pairs each response-status line with the next BODY line (the order base_api
# prints them). Invalid/again-truncated JSON bodies are skipped.
extract_api_calls() {
  API_RESP_PAT="$API_RESP_PAT" API_BODY_PAT="$API_BODY_PAT" \
  python3 - "$1" <<'PY'
import sys, re, os, json
path = sys.argv[1]
resp_re = re.compile(os.environ["API_RESP_PAT"], re.I)
body_re = re.compile(os.environ["API_BODY_PAT"])
try:
    lines = open(path, errors="replace").read().splitlines()
except FileNotFoundError:
    sys.exit(0)
pending = None
for ln in lines:
    m = resp_re.search(ln)
    if m:
        pending = (m.group(1), m.group(2))
        continue
    b = body_re.search(ln)
    if b and pending:
        body = b.group(1)
        try:
            json.loads(body)
        except Exception:
            pending = None
            continue
        sys.stdout.write(f"{pending[0]}\t{pending[1]}\t{body}\n")
        pending = None
PY
}

# data_keys <json_string>
# Prints the top-level keys of the `data` object (or root if no `data`), one per
# line. Mirrors how this backend wraps payloads as {success, data:{...}}.
data_keys() {
  python3 - "$1" <<'PY'
import sys, json
try:
    d = json.loads(sys.argv[1])
except Exception:
    sys.exit(0)
data = d.get("data", d) if isinstance(d, dict) else d
if isinstance(data, dict):
    for k in data:
        print(k)
PY
}

# url_path <url>  → prints just the path (host + query stripped) for grouping.
url_path() {
  python3 -c "import sys,urllib.parse as u; print(u.urlparse(sys.argv[1]).path)" "$1" 2>/dev/null
}

# cfg_endpoints <config.dart>
# Prints "flavor <TAB> endpoint" for each flavor block. Assumes each flavor map
# carries both "API_ENDPOINT" and "FLAVOR" (itg config.dart shape).
cfg_endpoints() {
  python3 - "$1" <<'PY'
import sys, re
try:
    txt = open(sys.argv[1], errors="replace").read()
except FileNotFoundError:
    sys.exit(0)
eps = re.findall(r'"API_ENDPOINT"\s*:\s*"([^"]+)"', txt)
fls = re.findall(r'"FLAVOR"\s*:\s*"([^"]+)"', txt)
for f, e in zip(fls, eps):
    print(f"{f}\t{e}")
PY
}

# bundle_flavor <bundle_id>  → dev|staging|prod|unknown (by suffix convention).
bundle_flavor() {
  case "${1##*.}" in
    dev) echo dev ;;
    stg|staging) echo staging ;;
    prod|"") echo prod ;;
    *) echo unknown ;;
  esac
}
