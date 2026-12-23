#!/usr/bin/env bash
# verify-plan.sh — ROUTER: diff đang có → tầng verify TỐI THIỂU bắt buộc.
#
# Lý do tồn tại: lỗi "fix 2-3 vòng" của agent hầu hết không phải viết code sai,
# mà là VERIFY NHẦM TẦNG rồi báo xong. `flutter analyze` sạch không thấy:
#   • Kotlin/Swift conflicting overload sau merge   (2026-08-24, build fail 16')
#   • font weight snap w400→w300 do bundle thiếu    (2026-06-10)
#   • 40 API request lúc mở màn do fetch đệ quy     (2026-06-02)
#   • placeholder "audit sau" render sai design     (2026-06-03)
# Script đọc diff, in ra ĐÚNG những lệnh phải chạy trước khi được nói "xong".
#
# Usage:
#   scripts/verify-plan.sh                 # working tree + staged (mặc định)
#   scripts/verify-plan.sh --range A..B    # theo range commit
#   scripts/verify-plan.sh --repo /path    # repo khác thư mục hiện tại

set -uo pipefail

REPO="."
RANGE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --range) RANGE="$2"; shift 2 ;;
    --repo)  REPO="$2";  shift 2 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
cd "$REPO" || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "❌ không phải git repo: $REPO" >&2; exit 1; }

if [[ -n "$RANGE" ]]; then
  FILES=$(git diff --name-only "$RANGE")
  DIFF=$(git diff "$RANGE")
else
  FILES=$(git status --porcelain | awk '{print $NF}')
  DIFF=$(git diff HEAD)
fi

[[ -z "$FILES" ]] && { echo "✅ Không có thay đổi nào — không cần verify."; exit 0; }

has_file() { echo "$FILES" | grep -qE "$1"; }
has_diff() { echo "$DIFF" | grep -qE "^\+.*$1"; }
LAYERS=0
say() { echo "$1"; LAYERS=$((LAYERS+1)); }

echo "═══════════════════════════════════════════════════════════"
echo " VERIFY PLAN — tầng bắt buộc cho diff hiện tại"
echo " files: $(echo "$FILES" | wc -l | tr -d ' ')"
echo "═══════════════════════════════════════════════════════════"
echo

# ── L0. NATIVE — analyze/test hoàn toàn mù ────────────────────────────────
if has_file '\.(kt|java|swift|m|h)$|\.pbxproj|build\.gradle|Podfile|AndroidManifest\.xml|Info\.plist'; then
  say "🔴 NATIVE — flutter analyze/test KHÔNG đọc file này. Phải compile native:
   android:  (cd android && ./gradlew :app:compileStagingReleaseKotlin)   # ~7' rẻ hơn full build 16'
   ios:      xcodebuild -list -project ios/Runner.xcodeproj               # giây, bắt pbxproj hỏng
   ⚠️  Nếu diff đến từ MERGE: grep hàm trùng tên bị nối 2 khối
       grep -n 'override fun configureFlutterEngine' android/app/src/main/kotlin/**/*.kt"
  echo
fi

# ── L1. FONT / RENDER DRIFT ───────────────────────────────────────────────
if has_diff 'fontWeight|FontWeight\.' || has_file 'pubspec\.yaml'; then
  say "🟠 FONT WEIGHT — bundle có thể thiếu weight → render snap, analyze SẠCH:
   ~/.claude/skills/flutter-auto-test/scripts/check-fontweight-bundle.sh ."
  echo
fi

# ── L2. NETWORK COST ──────────────────────────────────────────────────────
if has_diff 'Future\.wait|await .*(get|post|fetch|load).*\(' && has_diff 'for |\.map\(|forEach'; then
  say "🔴 NETWORK trong vòng lặp/đệ quy — đếm request với DATA THẬT trước khi ship:
   • Tự hỏi: data production (25 folder × sub) bắn bao nhiêu call? O(N) cho 1 màn list = SAI → lazy + cache.
   • Verify bằng LOG, không bằng analyze:  tail -f /tmp/itg_run.log | grep -iE 'GET|POST'
   • Test trên record NHIỀU + LỒNG NHAU, bot rỗng pass ≠ đúng."
  echo
fi

# ── L3. VISUAL ────────────────────────────────────────────────────────────
if has_file 'lib/(page|widget)/.*\.dart$' \
   || has_diff 'EdgeInsets|SizedBox|padding|Color\(|colors\.|height:|width:|TextStyle|Icon\(|LmeIcons|Text\(|TextSpan|show[A-Z]|visible'; then
  say "🟡 VISUAL — log không bắt drift. Hot reload + 1 screenshot ở keystate, đối chiếu số THẬT từ Figma node:
   kill -USR1 \$(cat /tmp/itg_run.pid)   # structural change (const→Stateful, field mới, provider mới) → USR2!
   ~/.claude/skills/flutter-auto-test/runtime/scripts/screenshot.sh --label after"
  echo
fi

# ── L3.5 TEXT TIẾNG NHẬT ──────────────────────────────────────────────────
if echo "$DIFF" | grep -qE '^\+.*[ぁ-んァ-ヶ一-龥]'; then
  say "🟡 TEXT TIẾNG NHẬT mới/đổi — copy 1:1 từ Figma node, KHÔNG tự dịch, KHÔNG rụng ký tự cuối (emoji/。):
   • So TỪNG ký tự với text trong Figma (đã 2 lần wrap sai chỉ vì thiếu emoji cuối).
   • Wrap khác design → cây chẩn đoán theo thứ tự: content → line-height → width → letterSpacing.
     ĐỪNG đoán letterSpacing trước (sai 2 lần liên tiếp vì đoán ngược thứ tự)."
  echo
fi

# ── L4. LOGIC ─────────────────────────────────────────────────────────────
if has_file '/(provider|service|models?|utils?)/.*\.dart$' || has_diff 'if \(|switch \(|\.length|return .*\?'; then
  say "🟡 LOGIC — assert programmatic, KHÔNG verify bằng mắt:
   ~/.claude/skills/flutter-auto-test/scripts/affected-tests.py --run     # đúng test chạm tới diff, có giới hạn giờ
   ~/.claude/skills/flutter-auto-test/scripts/red-green.sh --test … --src …   # bỏ fix ra test có ĐỎ không
   hoặc integration_test + find.byKey/expect (a11y Flutter mù → đây là cách tap tin cậy duy nhất)"
  echo
fi

# ── L5. PLACEHOLDER / NỢ NGẦM ─────────────────────────────────────────────
if echo "$DIFF" | grep -qE '^\+.*(TODO|FIXME|audit|tạm|placeholder|behavior cũ)'; then
  say "🟠 PLACEHOLDER MỚI trong diff — compile sạch nhưng là bug UI ngầm. Reconcile với design NGAY:
$(echo "$DIFF" | grep -nE '^\+.*(TODO|FIXME|audit|tạm|placeholder|behavior cũ)' | head -5 | sed 's/^/     /')"
  echo
fi

# ── L6. GATE PLATFORM ─────────────────────────────────────────────────────
if has_diff 'isAndroid|Platform\.is|kIsWeb'; then
  say "🟠 GATE THEO PLATFORM — 'platform kia đang đúng' là GIẢ ĐỊNH cho tới khi test được (một bug từng mất 2 vòng vì vậy).
   Test cả 2, hoặc ghi rõ trong report là chưa verify platform nào."
  echo
fi

# ── L7. CHURN FORMAT ──────────────────────────────────────────────────────
if [[ -f .claude/hooks/post-edit-dart-format.sh ]]; then
  CHURN=$(git diff --numstat -- '*.dart' 2>/dev/null | awk '$1+$2>200 {print "     " $3 " (+" $1 "/-" $2 ")"}')
  if [[ -n "$CHURN" ]]; then
    say "🟠 DIFF PHÌNH (>200 dòng/file) — nghi hook dart format reformat file legacy:
$CHURN
   → git checkout HEAD -- <file>, mv .claude/hooks/post-edit-dart-format.sh{,.off}, apply lại, mv về."
    echo
  fi
fi

echo "───────────────────────────────────────────────────────────"
if [[ $LAYERS -eq 0 ]]; then
  echo "✅ Diff không chạm tầng nào có bẫy đã biết — analyze + đọc code là đủ."
else
  echo "⚠️  $LAYERS tầng phải verify. Chưa chạy hết = CHƯA được nói 'xong'."
  echo "   Xong hết → scripts/done-gate.sh trước khi báo fixdone."
fi
