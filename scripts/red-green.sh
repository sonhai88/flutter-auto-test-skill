#!/usr/bin/env bash
# red-green.sh — chứng minh test CÓ canh được bug: bỏ fix ra thì phải ĐỎ, có fix thì XANH.
#
# Test viết sau khi đã fix mà chỉ thấy xanh thì chưa chứng minh gì: có khi nó xanh cả
# khi bug còn nguyên (finder khớp nhầm widget, assert trúng giá trị mặc định).
#
#   red-green.sh --test test/a_test.dart --src lib/a.dart [--src …] [--base HEAD]
#     --base  bản CHƯA có fix (mặc định HEAD: fix còn ở working tree; đã commit → HEAD~1)
#
# Chạy trong git worktree tạm, KHÔNG đụng working tree. Exit 0 = đỏ rồi xanh đúng kiểu ·
# 1 = test không canh được gì hoặc fix chưa đạt · 2 = không kết luận được (lỗi biên dịch).
set -uo pipefail

BASE=HEAD; TEST=""; SRC=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --test) TEST="$2"; shift 2 ;;
    --src) SRC+=("$2"); shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
[ -n "$TEST" ] && [ ${#SRC[@]} -gt 0 ] || { sed -n '2,14p' "$0"; exit 2; }
cd "$(git rev-parse --show-toplevel)" || exit 2
for f in "$TEST" "${SRC[@]}"; do [ -f "$f" ] || { echo "❌ không có $f" >&2; exit 2; }; done

# Kiểm --base trước, đừng để chạy xong nửa phút mới biết sai
for f in "${SRC[@]}"; do
  git cat-file -e "$BASE:$f" 2>/dev/null || { echo "❌ $BASE không có $f (file mới thì không lùi được)"; exit 2; }
  git show "$BASE:$f" | cmp -s - "$f" && { echo "❌ $f ở $BASE giống hệt bây giờ → sai --base hoặc sai --src"; exit 2; }
done

ROOT=$PWD
TMP=$(mktemp -d)
WT="$TMP/wt"
trap 'cd "$ROOT"; git -C "$ROOT" worktree remove --force "$WT" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
git worktree add -q --detach "$WT" HEAD || exit 2

# Chép thay đổi chưa commit sang để hai bên giống hệt nhau
git diff HEAD --binary > "$TMP/wip.patch"
[ -s "$TMP/wip.patch" ] && { git -C "$WT" apply "$TMP/wip.patch" || exit 2; }
git ls-files -o --exclude-standard -- lib test | while IFS= read -r f; do
  mkdir -p "$WT/$(dirname "$f")"; cp "$f" "$WT/$f"
done

cd "$WT" || exit 2
flutter pub get --offline > "$TMP/pub.log" 2>&1 || { tail -5 "$TMP/pub.log"; echo "❌ pub get --offline hỏng"; exit 2; }

echo "── có fix: phải XANH"
if flutter test "$TEST" > "$TMP/green.log" 2>&1; then echo "  ✅ xanh"; else
  tail -15 "$TMP/green.log"; echo "❌ có fix mà vẫn đỏ"; exit 1; fi

for f in "${SRC[@]}"; do git show "$BASE:$f" > "$f"; done
echo "── bỏ fix ($BASE): phải ĐỎ"
if flutter test "$TEST" > "$TMP/red.log" 2>&1; then
  echo "❌ bỏ fix mà test vẫn xanh → test này KHÔNG canh được bug"; exit 1
fi
if grep -qE 'Compilation failed|Failed to load .*_test\.dart' "$TMP/red.log"; then
  grep -m3 -E 'Error:' "$TMP/red.log"
  echo "⚠️  đỏ vì KHÔNG BIÊN DỊCH được (test gọi thứ chỉ có trong fix), không phải vì bắt được bug."
  echo "   Đảo tay đúng dòng fix rồi chạy lại, hoặc assert qua giao diện thay vì qua class mới."
  exit 2
fi
grep -E '\[E\]' "$TMP/red.log" | sed -E 's/^[0-9:]+ //' | sort -u | head -5
echo "✅ đỏ khi bỏ fix, xanh khi có fix → test canh được bug"
