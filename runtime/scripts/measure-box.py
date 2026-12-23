#!/usr/bin/env python3
"""Đo kích thước THẬT của một khối trên ảnh chụp, tính bằng điểm logic (pt).

Nhìn ảnh thu nhỏ thì lệch 3–5pt biến mất: một màn từng được ký "khớp thiết kế" trong khi
ô tìm cao 41.7 thay vì 38, ảnh đại diện 24 thay vì 30.

  screenshot.sh /tmp/full.png --full
  measure-box.py /tmp/full.png --width 390 --at 195,120
  measure-box.py /tmp/full.png --width 390 --at 195,120 --expect 358x38

  --width   bề rộng logic của máy (iPhone 17e: 390)
  --at      một điểm nằm trên NỀN của khối (pt), tránh chữ và icon
  --expect  RxC lấy từ bản thiết kế; lệch quá --slack thì exit 3

Cách đo: từ điểm đó loang ra mọi pixel cùng màu nền liền nhau, lấy khung bao. Khối có
viền thì số đo là phần BÊN TRONG viền; nền gradient thì tăng --tolerance.
"""
import argparse, sys
from collections import deque

import numpy as np
from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("image")
ap.add_argument("--width", type=float, required=True)
ap.add_argument("--at", required=True)
ap.add_argument("--expect")
ap.add_argument("--tolerance", type=int, default=6)
ap.add_argument("--slack", type=float, default=0.7)
args = ap.parse_args()

pixels = np.asarray(Image.open(args.image).convert("RGB")).astype(int)
height, width = pixels.shape[:2]
scale = width / args.width
if abs(scale - round(scale)) > 0.01:
    print(f"⚠️  tỉ lệ {scale:.2f}x không tròn → ảnh đã bị thu nhỏ hoặc sai --width; chụp lại với --full")
x, y = (int(float(v) * scale) for v in args.at.split(","))
if not (0 <= x < width and 0 <= y < height):
    sys.exit(f"--at {args.at} nằm ngoài ảnh")
same = np.abs(pixels - pixels[y, x]).max(axis=2) <= args.tolerance

seen = np.zeros_like(same)
seen[y, x] = True
queue = deque([(y, x)])
left = right = x
upper = lower = y
while queue:
    cy, cx = queue.popleft()
    left, right, upper, lower = min(left, cx), max(right, cx), min(upper, cy), max(lower, cy)
    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
        if 0 <= ny < height and 0 <= nx < width and same[ny, nx] and not seen[ny, nx]:
            seen[ny, nx] = True
            queue.append((ny, nx))

w, h = (right - left + 1) / scale, (lower - upper + 1) / scale
color = "#%02X%02X%02X" % tuple(pixels[y, x])
print(f"{w:.1f}x{h:.1f}pt tại ({left / scale:.1f},{upper / scale:.1f}) nền {color}")
if args.expect:
    ew, eh = map(float, args.expect.lower().split("x"))
    if abs(w - ew) > args.slack or abs(h - eh) > args.slack:
        print(f"❌ thiết kế {ew:g}x{eh:g} → lệch {w - ew:+.1f} x {h - eh:+.1f}")
        sys.exit(3)
    print("✅ khớp thiết kế")
