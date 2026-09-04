#!/bin/bash
# Replay a saved regression suite (v2.0)
# Usage:
#   ./run-suite.sh <project>                      # every suite of that project
#   ./run-suite.sh <project>/<suite>              # one suite
#   ./run-suite.sh path/to/suite.yaml [options]
# Options:
#   --only ID            run just this case (repeatable)
#   --lane logic|visual|flow
#   --update-baseline    record missing baselines / accept current pixels
#   --dry-run            print the plan without touching the device
#   --json FILE          also dump the full run record as JSON
#
# Exit: 0 all green · 3 a case FAILED/DRIFTED · 4 baselines missing · 2 bad input
#
# WHY: an audit that isn't replayable dies with its session. Cases live in
# suite/<project>/<screen>.yaml; this runner re-proves them for ~0 vision
# tokens (logic asserts in-process, visual compares pixels deterministically).

source "$(dirname "$0")/_common.sh"

if [ -z "$1" ] || [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
  sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi

exec python3 "$(dirname "$0")/_suite_runner.py" "$@"
