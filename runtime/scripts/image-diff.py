#!/usr/bin/env python3
"""Deterministic screenshot diff for flutter-auto-test (v2.0).

Compares a CANDIDATE screenshot against a stored BASELINE and reports how much
of the frame actually changed — in numbers, not vibes. The agent only needs to
spend vision tokens (Read the PNG) when the verdict is DRIFT.

    image-diff.py BASELINE CANDIDATE [--out diff.png] [--threshold 1.0]
                  [--tolerance 12] [--ignore X,Y,W,H ...] [--ignore-status-bar]

Exit codes:  0 = PASS (within threshold)   3 = DRIFT   2 = error (missing file)
Stdout: one JSON object. Logs go to stderr so stdout stays parseable.
"""
import argparse, json, os, sys
from collections import deque

try:
    import numpy as np
    from PIL import Image
except ImportError as e:  # pragma: no cover
    print(json.dumps({"error": f"missing dependency: {e}. pip3 install pillow numpy"}))
    sys.exit(2)

BLOCK = 16          # grid size for clustering changed pixels into regions
MAX_REGIONS = 6     # only the biggest clusters are worth reporting


def log(msg):
    print(msg, file=sys.stderr)


def parse_rect(s, w, h):
    """'x,y,w,h' in pixels, or with % suffix on each value: '0,0,100%,6%'."""
    parts = [p.strip() for p in s.split(",")]
    if len(parts) != 4:
        raise ValueError(f"--ignore expects X,Y,W,H — got {s!r}")
    dims = (w, h, w, h)
    out = []
    for p, full in zip(parts, dims):
        out.append(int(round(full * float(p[:-1]) / 100.0)) if p.endswith("%") else int(float(p)))
    return out


def cluster(mask):
    """Group changed pixels into bounding boxes via BFS over a coarse grid."""
    h, w = mask.shape
    gh, gw = (h + BLOCK - 1) // BLOCK, (w + BLOCK - 1) // BLOCK
    # A grid cell is "hot" if any pixel inside it changed.
    pad = np.zeros((gh * BLOCK, gw * BLOCK), dtype=bool)
    pad[:h, :w] = mask
    grid = pad.reshape(gh, BLOCK, gw, BLOCK).any(axis=(1, 3))

    seen = np.zeros_like(grid)
    regions = []
    for gy in range(gh):
        for gx in range(gw):
            if not grid[gy, gx] or seen[gy, gx]:
                continue
            q, cells = deque([(gy, gx)]), []
            seen[gy, gx] = True
            while q:
                cy, cx = q.popleft()
                cells.append((cy, cx))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < gh and 0 <= nx < gw and grid[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
            ys = [c[0] for c in cells]; xs = [c[1] for c in cells]
            x0, y0 = min(xs) * BLOCK, min(ys) * BLOCK
            x1, y1 = min((max(xs) + 1) * BLOCK, w), min((max(ys) + 1) * BLOCK, h)
            changed = int(mask[y0:y1, x0:x1].sum())
            regions.append({
                "x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0,
                "changed_pixels": changed,
                "pct_of_frame": round(changed / mask.size * 100, 3),
            })
    regions.sort(key=lambda r: -r["changed_pixels"])
    return regions


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("baseline"); ap.add_argument("candidate")
    ap.add_argument("--out", help="write an annotated diff PNG here")
    ap.add_argument("--threshold", type=float, default=1.0, help="%% of frame allowed to differ")
    ap.add_argument("--tolerance", type=int, default=12,
                    help="per-channel delta ignored as anti-alias/compression noise")
    ap.add_argument("--ignore", action="append", default=[],
                    help="X,Y,W,H region to mask out (px or %%), repeatable")
    ap.add_argument("--ignore-status-bar", action="store_true",
                    help="mask the top 6%% (clock/battery churn between runs)")
    ap.add_argument("--label", default="")
    a = ap.parse_args()

    for p, kind in ((a.baseline, "baseline"), (a.candidate, "candidate")):
        if not os.path.isfile(p):
            print(json.dumps({"error": f"{kind} not found: {p}", "verdict": "ERROR"}))
            sys.exit(2)

    base = Image.open(a.baseline).convert("RGB")
    cand = Image.open(a.candidate).convert("RGB")
    resized = False
    if cand.size != base.size:
        log(f"⚠️  size mismatch {cand.size} vs baseline {base.size} — resizing candidate")
        cand = cand.resize(base.size, Image.LANCZOS)
        resized = True

    b = np.asarray(base, dtype=np.int16)
    c = np.asarray(cand, dtype=np.int16)
    delta = np.abs(b - c).max(axis=2)
    mask = delta > a.tolerance

    w, h = base.size
    ignored = []
    rects = list(a.ignore)
    if a.ignore_status_bar:
        rects.append("0,0,100%,6%")
    for r in rects:
        x, y, rw, rh = parse_rect(r, w, h)
        mask[max(0, y):y + rh, max(0, x):x + rw] = False
        ignored.append({"x": x, "y": y, "w": rw, "h": rh})

    changed = int(mask.sum())
    pct = round(changed / mask.size * 100, 3)
    verdict = "PASS" if pct <= a.threshold else "DRIFT"
    regions = cluster(mask)[:MAX_REGIONS] if changed else []

    diff_path = None
    if a.out and changed:
        # Faded baseline + red overlay on every changed pixel: one glance tells
        # you WHERE it moved, so a human/agent read is targeted.
        canvas = (b * 0.35 + 255 * 0.65).astype(np.uint8)
        canvas[mask] = [255, 32, 32]
        img = Image.fromarray(canvas)
        os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
        img.save(a.out)
        diff_path = a.out

    result = {
        "label": a.label,
        "baseline": a.baseline,
        "candidate": a.candidate,
        "size": [w, h],
        "resized_candidate": resized,
        "tolerance": a.tolerance,
        "threshold_pct": a.threshold,
        "diff_pct": pct,
        "changed_pixels": changed,
        "total_pixels": int(mask.size),
        "ignored_regions": ignored,
        "regions": regions,
        "diff_image": diff_path,
        "verdict": verdict,
    }
    print(json.dumps(result, indent=2))
    sys.exit(0 if verdict == "PASS" else 3)


if __name__ == "__main__":
    main()
