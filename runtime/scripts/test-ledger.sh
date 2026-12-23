#!/bin/bash
# TEST DATA LEDGER (v2.2.0) — sổ ghi mọi thao tác GHI lên dữ liệu thật trong
# lúc test, kèm lệnh trả lại. Hết phiên chạy `revert` → dữ liệu dev về như cũ,
# và báo cáo liệt kê chính xác cái gì KHÔNG trả lại được.
#
# Vì sao: test runtime trên server dev/staging là thao tác thật — mở hội thoại
# là `mark-as-read`, vuốt là bookmark/ẩn, gửi tin là tin thật. Không ghi sổ thì
# cuối phiên không ai nhớ đã đổi gì, dữ liệu thử bẩn dần, người test sau thấy
# trạng thái lạ và tưởng bug. (lsite-mobile 2026-09-29: 9 thao tác ghi, 7 trả
# lại được, 2 không vì `delete-message` 500 — báo cáo phải nói rõ 2 cái đó.)
#
# Usage:
#   test-ledger.sh init <tên-phiên>                 # mở sổ mới (in đường dẫn)
#   test-ledger.sh add "<đã đổi gì>" "<lệnh trả lại>"
#   test-ledger.sh add "<đã đổi gì>" --irreversible "<vì sao không trả được>"
#   test-ledger.sh verify "<mô tả>" "<lệnh kiểm>" "<chuỗi phải có trong output>"
#   test-ledger.sh list
#   test-ledger.sh revert                           # chạy lệnh trả lại, ngược thứ tự
#   test-ledger.sh report                           # markdown cho báo cáo cuối
#
# Sổ hiện hành: $LEDGER hoặc ~/.flutter-auto-test/ledger/current.tsv
# Lệnh trả lại là lệnh shell bất kỳ (thường là curl gọi API ngược lại).

source "$(dirname "$0")/_common.sh"

LEDGER_DIR="$HOME/.flutter-auto-test/ledger"
mkdir -p "$LEDGER_DIR"
LEDGER="${LEDGER:-$LEDGER_DIR/current.tsv}"

# Cột: trạng thái <TAB> giờ <TAB> đã đổi gì <TAB> lệnh trả lại / lý do
#   pending | reverted | failed | irreversible | verified | verify-failed
row() { printf '%s\t%s\t%s\t%s\n' "$1" "$(date +%H:%M:%S)" "$2" "$3" >> "$LEDGER"; }

case "$1" in
  init)
    name="${2:-session}"
    file="$LEDGER_DIR/$(date +%Y%m%d-%H%M)-$name.tsv"
    : > "$file"
    ln -sf "$file" "$LEDGER_DIR/current.tsv"
    echo "$file"
    ;;
  add)
    what="$2"
    if [ "$3" = "--irreversible" ]; then
      row irreversible "$what" "${4:-không rõ lý do}"
      log "⚠️  ghi sổ (không trả lại được): $what"
    else
      [ -n "$3" ] || { echo "Thiếu lệnh trả lại — hoặc dùng --irreversible" >&2; exit 1; }
      row pending "$what" "$3"
      log "📝 ghi sổ: $what"
    fi
    ;;
  verify)
    # Kiểm SERVER sau thao tác UI — màn hình báo "đã lưu" chưa chứng minh gì.
    desc="$2"; cmd="$3"; expect="$4"
    out=$(bash -c "$cmd" 2>&1)
    if printf '%s' "$out" | grep -qF -- "$expect"; then
      row verified "$desc" "$cmd"
      echo "✅ server khớp: $desc"
    else
      row verify-failed "$desc" "$cmd → không thấy '$expect'"
      echo "❌ server KHÔNG khớp: $desc"
      printf '%s\n' "$out" | head -c 400; echo
      exit 1
    fi
    ;;
  list)
    column -t -s $'\t' "$LEDGER" 2>/dev/null || cat "$LEDGER"
    ;;
  revert)
    tmp="$LEDGER.tmp"; : > "$tmp"
    # Trả lại ngược thứ tự: thao tác sau có thể phụ thuộc thao tác trước.
    tail -r "$LEDGER" 2>/dev/null > "$tmp.rev" || tac "$LEDGER" > "$tmp.rev"
    while IFS=$'\t' read -r state at what cmd; do
      if [ "$state" = "pending" ]; then
        if out=$(bash -c "$cmd" 2>&1); then
          state=reverted; log "↩️  $what"
        else
          state=failed; log "❌ trả lại hỏng: $what — ${out:0:200}"
        fi
      fi
      printf '%s\t%s\t%s\t%s\n' "$state" "$at" "$what" "$cmd" >> "$tmp"
    done < "$tmp.rev"
    tail -r "$tmp" 2>/dev/null > "$LEDGER" || tac "$tmp" > "$LEDGER"
    rm -f "$tmp" "$tmp.rev"
    "$0" report
    ;;
  report)
    echo "### Dữ liệu thử"
    awk -F'\t' '
      $1=="verified"      {v++}
      $1=="verify-failed" {vf++; bad=bad "- ❌ server không khớp: " $3 "\n"}
      $1=="reverted"      {r++}
      $1=="pending"       {p++; left=left "- ⏳ chưa trả lại: " $3 "\n"}
      $1=="failed"        {f++; left=left "- ❌ trả lại hỏng: " $3 "\n"}
      $1=="irreversible"  {i++; left=left "- ⚠️ không trả lại được: " $3 " (" $4 ")\n"}
      END {
        printf "- Kiểm server sau thao tác: %d khớp, %d lệch\n", v, vf
        printf "- Thao tác ghi đã trả lại: %d · còn lại: %d\n", r, p+f+i
        printf "%s%s", bad, left
      }' "$LEDGER"
    ;;
  *)
    sed -n '2,22p' "$0"; exit 1 ;;
esac
