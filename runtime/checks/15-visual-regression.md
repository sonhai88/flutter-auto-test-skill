# Check 15 — Visual Regression (pixel baseline)

**Lane**: visual · **Script**: `runtime/scripts/image-diff.py` (qua `run-suite.sh`)
**Câu hỏi trả lời**: *"Màn này hôm nay còn giống hôm qua không — và nếu khác thì khác CHỖ NÀO, bao nhiêu?"*

## Vì sao cần (v2.0)

Trước đây mọi kết luận visual đều đi qua mắt model: Read ảnh → so Figma → phán. Ba hệ quả:
1. **Đắt** — mỗi lần kiểm lại là trả tiền ảnh lại từ đầu.
2. **Không deterministic** — cùng 1 ảnh, 2 session có thể phán khác nhau.
3. **Không có trí nhớ** — không ai biết hôm nay có regress so với lần audit trước.

Pixel diff trả lời 3 cái đó bằng **số**: `diff_pct` + danh sách vùng đổi (bounding box).
Model chỉ Read ảnh khi verdict = DRIFT, và Read đúng vùng đã được chỉ ra.

## Chạy

```bash
runtime/scripts/run-suite.sh <project>/<Suite>                 # kiểm tra
runtime/scripts/run-suite.sh <project>/<Suite> --update-baseline  # ghi/chấp nhận
runtime/scripts/image-diff.sh base.png cand.png --ignore-status-bar  # 1 phát, thủ công
```

## Đọc kết quả

| Verdict | Nghĩa | Làm gì |
|---|---|---|
| `PASS` | diff ≤ threshold | Không Read ảnh. Đi tiếp. |
| `DRIFT` | vượt threshold | **Read ảnh diff** (đỏ = pixel đổi) → phân loại bug hay intended |
| `UNSTABLE` | 2 frame liên tiếp đã tự khác nhau | Màn còn animate/loading → tăng `settle:`, hoặc `ignore:` vùng động |
| `NO_BASELINE` | chưa có ảnh chuẩn | `--update-baseline` để ghi lần đầu |
| `ERROR` | step sai / không chụp được | Sửa suite, không phải sửa app |

## DRIFT rồi sao — quy trình 3 câu hỏi

1. **Vùng đổi có nằm trong phần mình vừa sửa không?** Không → nghi regression thật, truy `git diff` từ commit của baseline (ghi trong `.meta.json` + `suite-runs.jsonl`).
2. **Đổi này có trong Figma không?** Có Figma URL trong suite → đối chiếu. Khớp Figma mới = intended → `--update-baseline`.
3. **Đổi có phải nội dung động không?** (thời gian tương đối, avatar, badge) → đó là lỗi của suite, không phải app: thêm `ignore:` chứ ĐỪNG nới threshold.

## Luật cứng

- **Không `--update-baseline` khi chưa xem ảnh diff.** Update mù = xoá bằng chứng regression, biến suite thành trang trí.
- **Threshold > 3% là đang che.** Vùng động thì mask; layout thật đổi thì sửa app.
- **Baseline gắn device + width** (`.meta.json`). Chạy trên device khác → runner cảnh báo `candidate resized` → kết quả chỉ để tham khảo, không kết luận.
- **Empty / error / loading phải có case riêng.** Bug font-weight bundle (v1.9) lọt lưới đúng vì empty-state không bao giờ được trigger — pixel baseline chỉ bảo vệ được state nào có case.
- **Case visual chỉ dành cho cái phải nhìn mới biết.** Logic (enable/disable, đếm, validation) → lane `logic`, rẻ hơn và assert mạnh hơn.
