#!/usr/bin/env python3
"""Bắt lỗi "nháy một cái" mà ảnh chụp không thấy: đo độ sáng từng khung của video.

  flash-frames.py rec.mp4                       # cả màn
  flash-frames.py rec.mp4 --band 0,0.06         # chỉ dải trên cùng (thanh trạng thái / appbar)
  flash-frames.py rec.mp4 --strip out.png       # ghép 5 khung quanh cú nháy đầu tiên

Nháy = độ sáng lệch hẳn khỏi trước VÀ sau nó, rồi quay lại mức cũ trong --max-ms.
Chuyển màn (đổi sang mức mới rồi ở lại) không bị tính.

Quay: iOS record-video.sh · Android `adb shell screenrecord`, chờ QUÁ time-limit rồi mới
pull (pull sớm = "moov atom not found"). Android debug build giật vì lớp kiểm Vulkan →
đo nháy/jank thì dùng --profile.

Exit 0 = không nháy · 3 = có nháy · 2 = lỗi.
"""
import argparse, re, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument("video")
ap.add_argument("--band", default="0,1", help="dải dọc theo tỉ lệ: trên,dưới")
ap.add_argument("--fps", type=int, default=30)
ap.add_argument("--delta", type=float, default=20, help="chênh độ sáng tối thiểu (0–255)")
ap.add_argument("--max-ms", type=int, default=700)
ap.add_argument("--strip", help="xuất ảnh ghép quanh cú nháy đầu tiên")
args = ap.parse_args()

top, bottom = map(float, args.band.split(","))
chain = f"fps={args.fps},crop=iw:ih*{bottom - top}:0:ih*{top},scale=64:-2,signalstats,metadata=print:file=-"
run = subprocess.run(["ffmpeg", "-v", "error", "-i", args.video, "-vf", chain, "-f", "null", "-"],
                     capture_output=True, text=True)
luma = [float(v) for v in re.findall(r"YAVG=([\d.]+)", run.stdout)]
if not luma:
    print(run.stderr.strip() or "không đọc được khung nào", file=sys.stderr)
    sys.exit(2)

limit = max(1, args.max_ms * args.fps // 1000)
flashes, i = [], 1
while i < len(luma):
    before = luma[i - 1]
    if abs(luma[i] - before) >= args.delta:
        end = next((j for j in range(i + 1, min(i + limit, len(luma) - 1) + 1)
                    if abs(luma[j] - before) < args.delta / 2), None)
        if end:
            flashes.append((i, end))
            i = end
    i += 1

print(f"{len(luma)} khung @ {args.fps}fps, độ sáng {min(luma):.0f}–{max(luma):.0f}")
for a, b in flashes:
    peak = max(luma[a:b], key=lambda v: abs(v - luma[a - 1]))
    print(f"⚡ {a / args.fps:.2f}s: nháy {(b - a) * 1000 // args.fps}ms, sáng {luma[a - 1]:.0f} → {peak:.0f} → {luma[b]:.0f}")
if not flashes:
    print("✅ không có cú nháy nào")
    sys.exit(0)
if args.strip:
    a, b = flashes[0]
    first = max(0, a - 2)
    step = max(1, (b + 2 - first) // 5)
    # Lọc theo số khung, không dùng -ss trước -i: nó nhảy theo keyframe nên lệch chỗ.
    pick = f"fps={args.fps},select='between(n,{first},{first + 5 * step - 1})*not(mod(n-{first},{step}))',scale=240:-2,tile=5x1"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", args.video, "-vf", pick, "-frames:v", "1", args.strip], check=True)
    print(args.strip)
sys.exit(3)
