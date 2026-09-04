#!/usr/bin/env python3
"""Regression suite runner for flutter-auto-test (v2.0).

An audit is only worth what it can prove TOMORROW. This runner replays the
cases an audit produced — logic (integration_test), visual (screenshot vs
pixel baseline) and flow (Maestro) — and prints a PASS/FAIL table plus a
machine-readable record, so a re-run costs ~0 vision tokens.

Invoked through run-suite.sh; see suite/README.md for the YAML format.
"""
import argparse, json, os, re, shutil, subprocess, sys, time
from datetime import datetime

try:
    import yaml
except ImportError:
    print("❌ needs pyyaml: pip3 install pyyaml", file=sys.stderr)
    sys.exit(2)

SCRIPTS = os.path.dirname(os.path.abspath(__file__))
SKILL_ROOT = os.path.dirname(os.path.dirname(SCRIPTS))
BASELINES = os.path.join(SKILL_ROOT, "baselines")
SUITES = os.path.join(SKILL_ROOT, "suite")
MEMORY = os.path.join(SKILL_ROOT, "memory", "per-project")

# Status → exit-code weight. NO_BASELINE is not a failure: it means "record me".
FAIL_STATUSES = {"FAIL", "DRIFT", "ERROR", "UNSTABLE"}
ICON = {"PASS": "✅", "FAIL": "❌", "DRIFT": "🔴", "ERROR": "💥",
        "NO_BASELINE": "📸", "SKIP": "⏭", "UNSTABLE": "🌀"}


def log(m):
    print(m, file=sys.stderr)


def sh(cmd, timeout=120, cwd=None):
    """Run a command, return (rc, stdout, stderr). Never raises on failure."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=cwd)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired:
        return 124, "", f"timeout after {timeout}s"
    except Exception as e:  # missing binary, bad path…
        return 127, "", str(e)


def device_model():
    rc, out, _ = sh(["xcrun", "simctl", "list", "devices", "booted"], timeout=20)
    if rc == 0:
        m = re.search(r"^\s+(.+?)\s+\(([0-9A-F-]{36})\)", out, re.M)
        if m:
            return f"{m.group(1)} [{m.group(2)[:8]}]"
    rc, out, _ = sh(["adb", "devices"], timeout=20)
    for line in out.splitlines():
        if line.strip().endswith("device") and "List of" not in line:
            return f"android:{line.split()[0]}"
    return "unknown"


def git_head(path):
    if not path or not os.path.isdir(path):
        return None
    rc, out, _ = sh(["git", "-C", path, "rev-parse", "--short", "HEAD"], timeout=20)
    return out.strip() if rc == 0 else None


# ── steps ───────────────────────────────────────────────────────────────────
# Whitelisted vocabulary only: a suite file must never be able to run arbitrary
# shell. Every step maps onto an existing runtime script.
def run_step(step, dry=False):
    if not isinstance(step, dict) or len(step) != 1:
        return 1, f"bad step (want one key): {step!r}"
    kind, val = next(iter(step.items()))
    S = lambda n: os.path.join(SCRIPTS, n)

    if kind == "wait":
        cmd, timeout = None, 0
        if not dry:
            time.sleep(float(val))
        return 0, f"wait {val}s"
    elif kind == "launch":
        cmd, timeout = [S("launch-app.sh"), str(val)], 90
    elif kind == "launch_cold":
        cmd, timeout = [S("launch-app.sh"), str(val), "--cold", "--terminate-first"], 120
    elif kind == "deep_link":
        cmd, timeout = [S("deep-link.sh"), str(val)], 60
    elif kind == "tap_pct":
        if not (isinstance(val, (list, tuple)) and len(val) == 2):
            return 1, f"tap_pct wants [x, y] — got {val!r}"
        cmd, timeout = [S("tap.sh"), "--pct", str(val[0]), str(val[1])], 90
    elif kind == "tap_text":
        cmd, timeout = [S("tap.sh"), str(val)], 90
    elif kind == "tap_id":
        cmd, timeout = [S("tap.sh"), "--id", str(val)], 90
    elif kind == "type":
        cmd, timeout = [S("type-text.sh"), str(val)], 90
    elif kind == "back":
        cmd, timeout = [S("tap.sh"), "--pct", "5", "5"], 60   # iOS back-chevron zone
    elif kind == "status_bar":
        cmd, timeout = [S("status-bar.sh"), str(val)], 60
    elif kind == "swipe":
        frm = val.get("from", [50, 80]); to = val.get("to", [50, 30])
        flow = os.path.join(os.environ.get("TMPDIR", "/tmp"), f"swipe-{int(time.time()*1000)}.yaml")
        if not dry:
            with open(flow, "w") as f:
                f.write('appId: "*"\n---\n- swipe:\n'
                        f'    start: "{frm[0]}%,{frm[1]}%"\n    end: "{to[0]}%,{to[1]}%"\n')
        cmd, timeout = ["maestro", "test", flow], 90
    else:
        return 1, (f"unknown step {kind!r} — allowed: wait/launch/launch_cold/"
                   "deep_link/tap_pct/tap_text/tap_id/type/back/status_bar/swipe")

    if dry:
        return 0, " ".join(os.path.basename(c) if c.startswith("/") else c for c in cmd)
    rc, out, err = sh(cmd, timeout=timeout)
    return rc, (err or out).strip().splitlines()[-1] if (err or out).strip() else f"{kind} ok"


def capture(width, full, label):
    cmd = [os.path.join(SCRIPTS, "screenshot.sh"), "--label", label]
    cmd += ["--full"] if full else ["--width", str(width)]
    rc, out, err = sh(cmd, timeout=120)
    path = out.strip().splitlines()[-1] if out.strip() else ""
    if rc != 0 or not os.path.isfile(path):
        return None, (err.strip() or "screenshot failed")
    return path, None


def diff_pct(a, b, tolerance, ignore_status_bar):
    """Raw % of pixels differing between two PNGs (no verdict, no artifacts)."""
    cmd = [sys.executable, os.path.join(SCRIPTS, "image-diff.py"), a, b,
           "--tolerance", str(tolerance), "--threshold", "100"]
    if ignore_status_bar:
        cmd.append("--ignore-status-bar")
    rc, out, _ = sh(cmd, timeout=120)
    try:
        return json.loads(out).get("diff_pct")
    except json.JSONDecodeError:
        return None


def settle_screen(width, full, label, tolerance, ignore_sb, threshold, tries=3):
    """Shoot until two consecutive frames agree — a screen mid-animation must
    not be reported as a Figma drift. Returns (path, self_diff, stable?)."""
    prev, _ = capture(width, full, label)
    if prev is None:
        return None, None, False
    last = None
    for _ in range(tries):
        time.sleep(0.6)
        cur, err = capture(width, full, label)
        if cur is None:
            return prev, last, False
        last = diff_pct(prev, cur, tolerance, ignore_sb)
        prev = cur
        if last is not None and last <= threshold:
            return cur, last, True
    return prev, last, False


def baseline_paths(project, suite_name, filename):
    d = os.path.join(BASELINES, project, suite_name)
    return os.path.join(d, filename), os.path.join(d, filename + ".meta.json")


def save_baseline(src, project, suite_name, filename, meta_extra):
    dst, meta_p = baseline_paths(project, suite_name, filename)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(src, dst)
    meta = {"created": datetime.now().isoformat(timespec="seconds"),
            "device": device_model(), **meta_extra}
    with open(meta_p, "w") as f:
        json.dump(meta, f, indent=2)
    return dst


# ── lanes ───────────────────────────────────────────────────────────────────
def run_visual(case, cfg, args):
    name = case.get("baseline") or f"{case['id']}.png"
    bl, meta_p = baseline_paths(cfg["project"], cfg["suite"], name)
    detail, artifacts = [], {}

    for step in case.get("steps", []):
        rc, msg = run_step(step, dry=args.dry_run)
        detail.append(("· " if rc == 0 else "✗ ") + msg)
        if rc != 0:
            # Even in --dry-run: a malformed step is an error worth failing on,
            # that IS what the dry run is for.
            return "ERROR", detail, artifacts
    if args.dry_run:
        detail.append(f"→ would diff vs {os.path.relpath(bl, SKILL_ROOT)}")
        return "SKIP", detail, artifacts

    time.sleep(float(case.get("settle", cfg.get("settle", 1.5))))
    width = case.get("width", cfg.get("width", 900))
    full = bool(case.get("full", cfg.get("full", False)))
    thr = float(case.get("threshold", cfg.get("threshold", 1.0)))
    tol = int(case.get("tolerance", cfg.get("tolerance", 12)))
    ign_sb = bool(case.get("ignore_status_bar", cfg.get("ignore_status_bar", True)))
    label = f"{cfg['suite']}-{case['id']}"

    if case.get("stabilize", cfg.get("stabilize", True)):
        cand, self_diff, stable = settle_screen(width, full, label, tol, ign_sb, thr)
        if cand is None:
            detail.append("✗ screenshot failed")
            return "ERROR", detail, artifacts
        if not stable:
            artifacts["candidate"] = cand
            detail.append(f"màn còn động: 2 frame liên tiếp lệch {self_diff}% (> {thr}%)")
            detail.append("  → tăng `settle:` cho case này, hoặc `ignore:` vùng animate")
            return "UNSTABLE", detail, artifacts
        if self_diff is not None:      # 0.0 is the GOOD case — don't hide it
            detail.append(f"màn ổn định (self-diff {self_diff}%)")
    else:
        cand, err = capture(width, full, label)
        if err:
            detail.append(f"✗ {err}")
            return "ERROR", detail, artifacts
    artifacts["candidate"] = cand

    meta_extra = {"width": None if full else width, "full_res": full,
                  "suite": cfg["suite"], "case": case["id"], "desc": case.get("desc", "")}
    if not os.path.isfile(bl):
        if args.update_baseline:
            save_baseline(cand, cfg["project"], cfg["suite"], name, meta_extra)
            detail.append(f"📸 baseline created: {os.path.relpath(bl, SKILL_ROOT)}")
            return "PASS", detail, artifacts
        detail.append(f"no baseline yet → run with --update-baseline to record "
                      f"{os.path.relpath(bl, SKILL_ROOT)}")
        return "NO_BASELINE", detail, artifacts

    diff_img = os.path.splitext(cand)[0] + "-diff.png"
    cmd = [sys.executable, os.path.join(SCRIPTS, "image-diff.py"), bl, cand,
           "--out", diff_img, "--label", case["id"],
           "--threshold", str(case.get("threshold", cfg.get("threshold", 1.0))),
           "--tolerance", str(case.get("tolerance", cfg.get("tolerance", 12)))]
    if case.get("ignore_status_bar", cfg.get("ignore_status_bar", True)):
        cmd.append("--ignore-status-bar")
    for r in case.get("ignore", []) or []:
        cmd += ["--ignore", str(r)]

    rc, out, err = sh(cmd, timeout=180)
    try:
        res = json.loads(out)
    except json.JSONDecodeError:
        detail.append(f"✗ diff failed: {(err or out).strip()[:200]}")
        return "ERROR", detail, artifacts

    artifacts["diff"] = res.get("diff_image")
    artifacts["baseline"] = bl
    detail.append(f"diff {res['diff_pct']}% (allow ≤{res['threshold_pct']}%)")
    for r in res.get("regions", [])[:3]:
        detail.append(f"  ▸ region {r['w']}×{r['h']} @ ({r['x']},{r['y']}) — {r['pct_of_frame']}% of frame")
    if res.get("resized_candidate"):
        detail.append("  ⚠️ candidate resized to baseline size — device/width mismatch?")

    if res["verdict"] == "PASS":
        return "PASS", detail, artifacts
    if args.update_baseline:
        save_baseline(cand, cfg["project"], cfg["suite"], name, meta_extra)
        detail.append("📸 baseline updated (--update-baseline)")
        return "PASS", detail, artifacts
    detail.append(f"  → xem: {res.get('diff_image')}")
    detail.append(f"  → nếu UI mới ĐÚNG: run-suite.sh <suite> --only {case['id']} --update-baseline")
    return "DRIFT", detail, artifacts


def run_logic(case, cfg, args):
    project_path = cfg.get("project_path")
    test_file = case.get("test_file")
    detail = []
    if not project_path or not test_file:
        return "ERROR", ["needs project_path (suite) + test_file (case)"], {}
    cmd = [os.path.join(SCRIPTS, "run-integration-test.sh"), project_path, test_file,
           "--timeout", str(case.get("timeout", cfg.get("timeout", 360)))]
    if cfg.get("flavor"):
        cmd += ["--flavor", cfg["flavor"]]
    if args.dry_run:
        return "SKIP", [" ".join(cmd[1:])], {}

    rc, out, err = sh(cmd, timeout=int(case.get("timeout", cfg.get("timeout", 360))) + 60)
    blob = out + err
    if case.get("test_name") and f"+{case['test_name']}" not in blob and case["test_name"] not in blob:
        detail.append(f"⚠️ test_name {case['test_name']!r} not seen in output")
    tail = [l for l in blob.strip().splitlines() if l.strip()][-4:]
    detail += tail
    if rc == 124:
        return "ERROR", ["⏱ watchdog timeout"] + tail, {}
    return ("PASS" if rc == 0 else "FAIL"), detail, {}


def run_flow(case, cfg, args):
    flow = case.get("flow")
    if not flow:
        return "ERROR", ["case needs `flow:` (path to maestro yaml)"], {}
    if not os.path.isabs(flow):
        flow = os.path.join(SKILL_ROOT, flow)
    if not os.path.isfile(flow):
        return "ERROR", [f"flow not found: {flow}"], {}
    if args.dry_run:
        return "SKIP", [f"maestro {os.path.basename(flow)}"], {}
    rc, out, err = sh([os.path.join(SCRIPTS, "run-flow.sh"), flow],
                      timeout=int(case.get("timeout", 300)))
    tail = [l for l in (out + err).strip().splitlines() if l.strip()][-4:]
    return ("PASS" if rc == 0 else "FAIL"), tail, {}


LANES = {"visual": run_visual, "logic": run_logic, "flow": run_flow}


# ── suite loading / reporting ───────────────────────────────────────────────
def load_suites(target):
    paths = []
    if os.path.isfile(target):
        paths = [target]
    elif os.path.isdir(target):
        paths = sorted(f.path for f in os.scandir(target) if f.name.endswith((".yaml", ".yml"))
                       and not f.name.startswith("_"))
    else:
        cand = os.path.join(SUITES, target)
        for p in (cand, cand + ".yaml", cand + ".yml"):
            if os.path.isfile(p):
                paths = [p]; break
        else:
            if os.path.isdir(cand):
                paths = sorted(f.path for f in os.scandir(cand) if f.name.endswith((".yaml", ".yml"))
                               and not f.name.startswith("_"))
    return paths


def previous_run(project, suite):
    rec = os.path.join(MEMORY, project, "suite-runs.jsonl")
    if not os.path.isfile(rec):
        return None
    last = None
    with open(rec) as f:
        for line in f:
            try:
                r = json.loads(line)
            except json.JSONDecodeError:
                continue
            if r.get("suite") == suite:
                last = r
    return last


def write_run(project, record):
    d = os.path.join(MEMORY, project)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "suite-runs.jsonl"), "a") as f:
        f.write(json.dumps(record) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("target", help="suite file, suite dir, '<project>' or '<project>/<suite>'")
    ap.add_argument("--only", action="append", default=[], help="case id (repeatable)")
    ap.add_argument("--lane", choices=list(LANES), help="run one lane only")
    ap.add_argument("--update-baseline", action="store_true", help="record/refresh visual baselines")
    ap.add_argument("--dry-run", action="store_true", help="print the plan, touch nothing")
    ap.add_argument("--json", help="also write the full run record here")
    args = ap.parse_args()

    paths = load_suites(args.target)
    if not paths:
        log(f"❌ no suite found for {args.target!r} (looked in {SUITES})")
        sys.exit(2)

    overall, all_records = "PASS", []
    for path in paths:
        with open(path) as f:
            doc = yaml.safe_load(f) or {}
        cfg = dict(doc.get("defaults") or {})
        cfg.update({k: doc.get(k) for k in ("project", "project_path", "flavor", "figma") if doc.get(k)})
        cfg["suite"] = doc.get("suite") or os.path.splitext(os.path.basename(path))[0]
        cfg.setdefault("project", "unknown")
        cases = doc.get("cases") or []

        shown = os.path.relpath(path, SKILL_ROOT)
        if shown.startswith(".."):
            shown = path
        print(f"\n## 🧪 {cfg['suite']}  ({cfg['project']})  — {shown}")
        if not args.dry_run:
            print(f"device: {device_model()}   commit: {git_head(cfg.get('project_path')) or '—'}")

        rows, started = [], time.time()
        for case in cases:
            cid = case.get("id") or "?"
            lane = case.get("lane", "visual")
            if args.only and cid not in args.only:
                continue
            if args.lane and lane != args.lane:
                continue
            if lane not in LANES:
                rows.append((cid, lane, "ERROR", case.get("desc", ""), [f"unknown lane {lane!r}"], {}))
                continue
            t0 = time.time()
            status, detail, artifacts = LANES[lane](case, cfg, args)
            rows.append((cid, lane, status, case.get("desc", ""), detail, artifacts,
                         round(time.time() - t0, 1)))
            print(f"{ICON.get(status,'•')} {cid:<8} {lane:<7} {status:<12} {case.get('desc','')}")
            for d in detail:
                print(f"      {d}")

        counts = {}
        for r in rows:
            counts[r[2]] = counts.get(r[2], 0) + 1
        failed = [r[0] for r in rows if r[2] in FAIL_STATUSES]
        nobase = [r[0] for r in rows if r[2] == "NO_BASELINE"]

        prev = None if args.dry_run else previous_run(cfg["project"], cfg["suite"])
        trend = ""
        if prev:
            pf = set(prev.get("failed", []))
            new_f, fixed = sorted(set(failed) - pf), sorted(pf - set(failed))
            if new_f:
                trend += f"  🆕 REGRESSION: {', '.join(new_f)}"
            if fixed:
                trend += f"  💚 fixed since last run: {', '.join(fixed)}"
            if not new_f and not fixed:
                trend = "  ↔️ same as previous run"

        print(f"\n**{cfg['suite']}**: " +
              "  ".join(f"{ICON.get(k,'')}{k} {v}" for k, v in sorted(counts.items())) +
              f"  ({round(time.time()-started,1)}s){trend}")
        if nobase:
            print(f"📸 needs baseline: {', '.join(nobase)} → re-run with --update-baseline")

        record = {
            "ts": datetime.now().isoformat(timespec="seconds"),
            "suite": cfg["suite"], "project": cfg["project"],
            "commit": git_head(cfg.get("project_path")), "device": device_model() if not args.dry_run else None,
            "counts": counts, "failed": failed, "no_baseline": nobase,
            "cases": [{"id": r[0], "lane": r[1], "status": r[2], "desc": r[3],
                       "detail": r[4], "artifacts": r[5],
                       "seconds": r[6] if len(r) > 6 else None} for r in rows],
        }
        all_records.append(record)
        if not args.dry_run:
            write_run(cfg["project"], record)
        if failed:
            overall = "FAIL"
        elif nobase and overall == "PASS":
            overall = "NO_BASELINE"

    if args.json:
        with open(args.json, "w") as f:
            json.dump(all_records, f, indent=2)
        log(f"📝 run record → {args.json}")

    sys.exit({"PASS": 0, "FAIL": 3, "NO_BASELINE": 4}[overall])


if __name__ == "__main__":
    main()
