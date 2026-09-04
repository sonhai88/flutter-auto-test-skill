#!/usr/bin/env bash
# check-fontweight-bundle.sh — STATIC detector cho render drift do font bundle
# thiếu weight. Bài học itg-mobile 2026-06-10: empty text khai báo w400 nhưng
# font bundle (HiraginoKakuGothicPro) chỉ có w300/w600 → Flutter snap w400 → w300.
# `flutter analyze` SẠCH, nhưng render đậm/mảnh khác design. Một chỗ pin
# 'Hiragino Sans' (system, có w400 thật) → 2 màn cùng "w400" render khác nhau.
#
# Usage: scripts/check-fontweight-bundle.sh <project_root>
# Output: bảng {family→weights bundled}, default theme family, và list TextStyle
#         fontWeight có nguy cơ snap (weight không có asset trong family hiệu lực).
#
# Pragmatic: bash không parse Dart AST chuẩn → script flag CANDIDATE để người/agent
# review, không phải verdict tuyệt đối. Style có fontFamily override riêng dòng kế
# được coi là "đã pin" và bỏ qua nếu family đó là system font.

set -euo pipefail

ROOT="${1:-.}"
PUBSPEC="$ROOT/pubspec.yaml"

if [[ ! -f "$PUBSPEC" ]]; then
  echo "❌ Không thấy $PUBSPEC" >&2
  exit 1
fi

echo "═══════════════════════════════════════════════════════════════"
echo " FONT WEIGHT ↔ BUNDLE MISMATCH CHECK"
echo " root: $ROOT"
echo "═══════════════════════════════════════════════════════════════"

# ── 1. Parse pubspec fonts: {family → weights} ────────────────────────────────
# Block 'fonts:' dưới flutter:. Dòng '- family: X', sau đó các 'weight: N'.
echo ""
echo "▼ Bundled fonts (pubspec.yaml):"
awk '
  /^[[:space:]]*fonts:[[:space:]]*$/ { infonts=1; next }
  infonts && /^[[:space:]]*-[[:space:]]*family:[[:space:]]*/ {
    fam=$0; sub(/.*family:[[:space:]]*/,"",fam); gsub(/[[:space:]]+$/,"",fam);
    families[fam]=""; cur=fam; next
  }
  infonts && /weight:[[:space:]]*[0-9]+/ {
    w=$0; sub(/.*weight:[[:space:]]*/,"",w); sub(/[^0-9].*/,"",w);
    if (cur!="") families[cur]=families[cur] " w" w;
  }
  # Thoát block fonts khi gặp key top-level khác (cột 0..2, không phải list item)
  infonts && /^[a-zA-Z]/ { infonts=0 }
  END {
    n=0
    for (f in families) { printf "   • %s →%s\n", f, families[f]; n++ }
    if (n==0) print "   (không có font bundle — app dùng system font, ít rủi ro snap)"
  }
' "$PUBSPEC"

# Tập weight bundled của TẤT CẢ family (để so nhanh). Lưu ra file tạm.
BUNDLED_WEIGHTS=$(awk '
  /^[[:space:]]*fonts:[[:space:]]*$/ { infonts=1; next }
  infonts && /weight:[[:space:]]*[0-9]+/ {
    w=$0; sub(/.*weight:[[:space:]]*/,"",w); sub(/[^0-9].*/,"",w); print "w" w
  }
  infonts && /^[a-zA-Z]/ { infonts=0 }
' "$PUBSPEC" | sort -u | tr '\n' ' ')

echo ""
echo "▼ Tập weight bundled (mọi family): ${BUNDLED_WEIGHTS:-<none>}"

# ── 2. Default theme fontFamily ───────────────────────────────────────────────
echo ""
echo "▼ Default theme fontFamily:"
grep -rn "fontFamily:" "$ROOT/lib" 2>/dev/null \
  | grep -iE "theme|ThemeData|App\.dart" \
  | sed 's/^/   /' || echo "   (không tìm thấy — kiểm tra thủ công App.dart/main.dart)"

# ── 3. Quét fontWeight usages, flag weight không bundled ──────────────────────
echo ""
echo "▼ Candidate render-drift (fontWeight không có asset trong bundle):"
echo "   (bỏ qua dòng/khối có fontFamily system override như 'Hiragino Sans')"
echo ""

# Tất cả fontWeight.wNNN trong lib (trừ generated + theme/foundations).
MATCHES=$(grep -rn "FontWeight\.w[0-9]\{3\}" "$ROOT/lib" 2>/dev/null \
  | grep -vE "\.g\.dart|\.freezed\.dart|/theme/|/foundations/" || true)

FLAG_COUNT=0
while IFS= read -r line; do
  [[ -z "$line" ]] && continue
  w=$(echo "$line" | grep -oE "FontWeight\.w[0-9]{3}" | head -1 | sed 's/FontWeight\.//')
  [[ -z "$w" ]] && continue
  # Nếu weight này CÓ trong bundle → ok, skip.
  if [[ " $BUNDLED_WEIGHTS " == *" $w "* ]]; then continue; fi
  # weight KHÔNG bundled → candidate. Kiểm tra có fontFamily system pin cùng dòng?
  file=$(echo "$line" | cut -d: -f1)
  lno=$(echo "$line" | cut -d: -f2)
  ctx=$(sed -n "$((lno>2?lno-2:1)),$((lno+2))p" "$file" 2>/dev/null)
  if echo "$ctx" | grep -qE "fontFamily:[[:space:]]*'[^']*Sans|fontFamily:[[:space:]]*\"[^\"]*Sans"; then
    continue  # đã pin system font có đủ weight → coi như chủ ý, bỏ qua
  fi
  echo "   ⚠️  $file:$lno  → $w (không có asset; render snap về weight gần nhất)"
  FLAG_COUNT=$((FLAG_COUNT+1))
done <<< "$MATCHES"

echo ""
if [[ $FLAG_COUNT -eq 0 ]]; then
  echo "✅ Không phát hiện fontWeight snap (hoặc app không bundle font)."
else
  echo "⚠️  $FLAG_COUNT candidate. Fix: thêm asset weight vào pubspec, HOẶC pin"
  echo "    fontFamily system ('Hiragino Sans'…) — nhất quán toàn project."
fi
echo ""
echo "Lưu ý: token typography (bodyMd=w400, label=w500…) resolve qua family mặc"
echo "định → nếu family bundle thiếu các weight đó, MỌI text dùng token cũng snap."
echo "═══════════════════════════════════════════════════════════════"
