#!/usr/bin/env bash
# temp-hack.sh — sửa tạm code để ép một nhánh khó tạo (lỗi API, mất mạng, màn sâu),
# rồi trả về NGUYÊN TRẠNG và chứng minh được.
#
# Vì sao: màn thử đặt làm `home:` từng lọt lên máy thật, do người dùng build từ cùng
# working tree. Sửa tay ngược lại thì sót; `git checkout` thì mất luôn thay đổi chưa commit.
#
#   temp-hack.sh begin lib/app/app.dart lib/core/api.dart   # chụp bản gốc
#   …sửa, hot restart, chụp ảnh…
#   temp-hack.sh restore                                    # trả về + so từng byte
#   temp-hack.sh status                                     # exit 1 nếu còn đang ép tạm
#
# done-gate.sh gọi `status`, nên quên restore là không qua được cổng.
# Bản gốc nằm trong .git/ của repo app: không bao giờ bị commit.
set -euo pipefail

ROOT=$(git rev-parse --show-toplevel)
STORE="$(git rev-parse --absolute-git-dir)/temp-hack"
CMD="${1:-status}"; shift || true

case "$CMD" in
  begin)
    [ $# -gt 0 ] || { echo "Usage: temp-hack.sh begin <file>…" >&2; exit 2; }
    [ ! -e "$STORE" ] || { echo "❌ đang có một lượt ép tạm chưa trả: temp-hack.sh restore trước" >&2; exit 1; }
    PATHS=()
    for f in "$@"; do
      [ -f "$f" ] || { echo "❌ không có file: $f" >&2; exit 1; }
      PATHS+=("$(cd "$(dirname "$f")" && pwd -P)/$(basename "$f")")
    done
    REAL_ROOT=$(cd "$ROOT" && pwd -P)
    for p in "${PATHS[@]}"; do
      rel="${p#"$REAL_ROOT"/}"
      [ "$rel" != "$p" ] || { echo "❌ ngoài repo: $p" >&2; rm -rf "$STORE"; exit 1; }
      mkdir -p "$STORE/files/$(dirname "$rel")"
      cp -p "$p" "$STORE/files/$rel"
      echo "$rel" >> "$STORE/list"
      echo "📌 $rel"
    done ;;
  restore)
    [ -f "$STORE/list" ] || { echo "✅ không có gì đang ép tạm"; exit 0; }
    while IFS= read -r rel; do
      cp -p "$STORE/files/$rel" "$ROOT/$rel"
      cmp -s "$STORE/files/$rel" "$ROOT/$rel" || { echo "❌ $rel chưa về nguyên trạng — bản gốc còn ở $STORE" >&2; exit 1; }
      echo "↩️  $rel — trùng từng byte với bản gốc"
    done < "$STORE/list"
    rm -rf "$STORE"
    echo "✅ đã trả hết. Hot RESTART app để máy ảo cũng về bản thật." ;;
  status)
    [ -f "$STORE/list" ] || { echo "✅ không có gì đang ép tạm"; exit 0; }
    echo "❌ đang ép tạm, chưa trả:"; sed 's/^/     /' "$STORE/list"; exit 1 ;;
  *) echo "unknown: $CMD (begin|restore|status)" >&2; exit 2 ;;
esac
