#!/usr/bin/env bash
# done-gate.sh — cổng cuối trước khi nói "xong" / đổi Redmine sang Fix done.
#
# Lý do tồn tại: 2 lần báo fixdone khi code
# còn nằm trong working tree → QA build từ REMOTE → test nhằm bản cũ → NG oan.
# Thêm: dấu vết test tạm để lại (entry-point probe ghi vào ios/Flutter/Generated.xcconfig,
# JS diagnostic "TEMP VERIFY", hook format bị tắt) làm build của anh chết sau đó.
#
# Usage:
#   scripts/done-gate.sh                          # check repo hiện tại
#   scripts/done-gate.sh --fix-string "relogin_expiring"   # chuỗi đặc trưng của fix
#   scripts/done-gate.sh --repo /Volumes/hai/itg-mobile

set -uo pipefail
REPO="."; FIX_STRING=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --fix-string) FIX_STRING="$2"; shift 2 ;;
    --repo) REPO="$2"; shift 2 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$REPO" || exit 1
BRANCH=$(git rev-parse --abbrev-ref HEAD)
FAIL=0
ok()   { echo "  ✅ $1"; }
bad()  { echo "  ❌ $1"; FAIL=1; }
warn() { echo "  ⚠️  $1"; }

echo "═══════════════════════════════════════════════════════════"
echo " DONE GATE — branch $BRANCH"
echo "═══════════════════════════════════════════════════════════"

echo; echo "1. Working tree"
DIRTY=$(git status --porcelain | grep -vE '^\?\? (build/|\.dart_tool/)' || true)
if [[ -n "$DIRTY" ]]; then
  bad "còn thay đổi CHƯA commit — QA không bao giờ thấy:"
  echo "$DIRTY" | sed 's/^/       /' | head -10
else ok "sạch"; fi

echo; echo "2. Đã lên remote chưa"
REMOTE_SHA=$(git ls-remote origin "$BRANCH" 2>/dev/null | awk '{print $1}')
if [[ -z "$REMOTE_SHA" ]]; then
  bad "remote chưa có branch $BRANCH — chưa push lần nào"
elif git merge-base --is-ancestor HEAD "$REMOTE_SHA" 2>/dev/null; then
  ok "HEAD ($(git rev-parse --short HEAD)) đã nằm trong origin/$BRANCH"
else
  bad "HEAD chưa push (remote đang ở ${REMOTE_SHA:0:7}) → git push origin $BRANCH"
fi

if [[ -n "$FIX_STRING" ]]; then
  echo; echo "3. Chuỗi đặc trưng của fix có trong ref nào"
  HITS=$(git grep -l -- "$FIX_STRING" $(git for-each-ref --format='%(refname)' refs/remotes 2>/dev/null) 2>/dev/null | awk -F: '{print $1}' | sort -u)
  if [[ -n "$HITS" ]]; then ok "có ở: $(echo "$HITS" | tr '\n' ' ')"
  else bad "KHÔNG ref remote nào chứa \"$FIX_STRING\" → chưa ai build được fix này"; fi
fi

echo; echo "4. Dấu vết test tạm"
TEMP_HITS=$(grep -rn --include='*.dart' -E 'TEMP VERIFY|DEBUG ONLY|TODO REMOVE' lib/ 2>/dev/null | head -5 || true)
[[ -n "$TEMP_HITS" ]] && { bad "diagnostic còn trong lib/:"; echo "$TEMP_HITS" | sed 's/^/       /'; } || ok "không có diagnostic tạm"

"$SELF/temp-hack.sh" status >/dev/null 2>&1 || bad "còn file đang ép tạm → temp-hack.sh restore"

PROBE=$(ls lib/main_*.dart 2>/dev/null | grep -v 'lib/main\.dart' || true)
[[ -n "$PROBE" ]] && warn "entry-point tạm còn: $PROBE (xoá xong nhớ reset Generated.xcconfig)"

for f in ios/Flutter/Generated.xcconfig ios/Flutter/flutter_export_environment.sh; do
  [[ -f "$f" ]] || continue
  TGT=$(grep -oE '(FLUTTER_TARGET=|"FLUTTER_TARGET=)[^"]*' "$f" 2>/dev/null | head -1 | sed 's/.*FLUTTER_TARGET=//')
  if [[ -n "$TGT" && ! -f "$TGT" && ! -f "${TGT#*itg-mobile/}" ]]; then
    bad "$f trỏ FLUTTER_TARGET không tồn tại: $TGT → build iOS sẽ chết (file gitignored, git status không thấy)"
  fi
done

OFFHOOK=$(ls .claude/hooks/*.off 2>/dev/null || true)
[[ -n "$OFFHOOK" ]] && bad "hook đang tắt: $OFFHOOK → mv về tên gốc" || true

echo; echo "5. Bản QA build được chưa (mobile không có CI)"
LAST_COMMIT_TS=$(git log -1 --format=%ct)
NEWEST_APK=$(ls -t build/app/outputs/flutter-apk/*.apk build/ios/ipa/*.ipa 2>/dev/null | head -1)
if [[ -z "$NEWEST_APK" ]]; then
  warn "chưa thấy APK/IPA nào — QA cần artifact mới, không chỉ push"
else
  APK_TS=$(stat -f %m "$NEWEST_APK" 2>/dev/null || stat -c %Y "$NEWEST_APK")
  if [[ "$APK_TS" -lt "$LAST_COMMIT_TS" ]]; then
    warn "$(basename "$NEWEST_APK") build TRƯỚC commit cuối ($(date -r "$APK_TS" '+%d/%m %H:%M') < $(date -r "$LAST_COMMIT_TS" '+%d/%m %H:%M')) → build lại rồi mới fixdone"
  else ok "$(basename "$NEWEST_APK") mới hơn commit cuối"; fi
fi

echo; echo "───────────────────────────────────────────────────────────"
if [[ $FAIL -eq 0 ]]; then echo "✅ QUA GATE — được phép báo xong / fixdone."
else echo "❌ CHƯA QUA — sửa mục ❌ ở trên trước khi báo xong."; fi
exit $FAIL
