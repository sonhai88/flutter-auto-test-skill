#!/usr/bin/env python3
"""Ghép 2–4 ảnh chụp cạnh nhau thành MỘT ảnh (v2.2.0).

Dùng khi cần so trạng thái trước/sau một thao tác (`送信中` → `たった今`, lọc
bật/tắt, iOS vs Android): đọc 1 ảnh ghép thay vì 2–4 ảnh rời — ít token hơn và
mắt so được ngay cùng một hàng.

Usage:
  pair-shots.py out.png a.png b.png [c.png d.png] [--width 450] [--crop 0.3,1.0]

  --width  bề ngang mỗi ô sau khi thu (mặc định 450 — vẫn đọc rõ chữ Nhật)
  --crop   chỉ giữ dải dọc từ tỉ lệ top tới bottom (0.3,1.0 = bỏ 30% trên),
           khi chỗ cần so nằm ở một vùng của màn
"""
import argparse

from PIL import Image, ImageDraw

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("images", nargs="+")
ap.add_argument("--width", type=int, default=450)
ap.add_argument("--crop", default="0,1")
args = ap.parse_args()
if not 2 <= len(args.images) <= 4:
    ap.error("cần 2–4 ảnh")

top, bottom = (float(v) for v in args.crop.split(","))
tiles = []
for path in args.images:
    image = Image.open(path).convert("RGB")
    image = image.resize((args.width, round(image.height * args.width / image.width)))
    tiles.append(image.crop((0, round(image.height * top), image.width, round(image.height * bottom))))

gap = 10
height = max(tile.height for tile in tiles)
canvas = Image.new("RGB", (sum(t.width for t in tiles) + gap * (len(tiles) - 1), height + 22), "white")
draw = ImageDraw.Draw(canvas)
x = 0
for index, tile in enumerate(tiles):
    canvas.paste(tile, (x, 22))
    draw.text((x + 4, 4), f"{index + 1}: {args.images[index].split('/')[-1]}", fill="black")
    x += tile.width + gap
canvas.save(args.out)
print(args.out)
