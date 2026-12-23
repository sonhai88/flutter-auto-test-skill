# Check 16 — API Spec vs Reality (chạy TRƯỚC khi code)

Check 14 soi log của app **sau** khi code. Check này đi trước: gọi thật mọi GET
của nhóm API sắp ghép, so với spec, để model/parser được viết theo **server
thật** ngay từ đầu.

Nguồn: phiên ghép chat lsite-mobile 2026-09-29. Tài liệu Swagger "đầy đủ" nhưng
server thật lệch 9 chỗ. Có 1 chỗ (`reply_message.created_at: null`) làm **hỏng cả
trang tin** của mọi hội thoại có tin trả lời. Nó chỉ lộ ra khi gửi tin trả lời
trên máy thật. Probe bây giờ bắt được lỗi đó trong 15 giây.

## Khi nào chạy

- Được giao "ghép API X", "xem docs API còn vấn đề gì", "nối màn Y với backend".
- Nâng version backend / đổi môi trường (dev → staging).
- Trước khi viết `fromJson` cho bất kỳ model nào.

## Lệnh

```bash
# token: đăng nhập bằng tài khoản thử rồi export — KHÔNG ghi token vào repo
export API_TOKEN=...
./runtime/scripts/api-spec-probe.py \
  --spec 'https://<host>/docs?api-docs.json' --base https://<host> \
  --tag "App - Chat" --token-env API_TOKEN \
  --param room_id=<id> --param message_id=<id> --param keyword=test \
  --out /tmp/probe.md
```

`--param` cho giá trị của tham số bắt buộc. Chọn id có **dữ liệu phong phú**
(hội thoại có tin trả lời, media, template…). Id rỗng thì probe "xanh" giả.
Thiếu giá trị thì endpoint bị SKIP và báo rõ thiếu gì. Script chỉ gọi GET, không
bao giờ ghi.

## Đọc kết quả

| Nhãn | Nghĩa | Làm gì trong code |
|---|---|---|
| 🔴 `5xx` | Endpoint hỏng phía server (kèm file:line PHP/Laravel) | Báo đội API. Code có đường lui (vd dựng header từ dữ liệu màn trước) và lỗi 5xx KHÔNG được in nguyên văn lên UI |
| `NULL-NEST` | Cùng tên key: chỗ này có giá trị, chỗ lồng nhau lại null | Field đó trong model phải nullable, KHÔNG `as String` |
| `DRIFT` kiểu | Spec khai `string`, thật trả `object` | Đọc bằng `is`, không ép kiểu |
| `DRIFT` giá trị | Mã ngoài danh sách mô tả (`type` 16, 18) | Có nhánh "không biết" — bỏ qua hoặc hiện an toàn, không bong bóng rỗng |
| `TIME` / ⏰ | Trộn `…Z` / `+09:00` / không múi giờ | Một hàm parse duy nhất. Chuỗi không múi giờ ⇒ hỏi rõ múi của server |
| `WARN` HTML | Nội dung còn `&ocirc;` / `<p>` | Báo đội API. Quyết định app có decode không |
| `MISSING` | Spec khai, server không trả | Default an toàn + ghi vào known-quirks |
| `UNDOC` | Server trả, spec không khai | Thường là thứ app CẦN (`is_memo`, `reply_message`…) — đọc phòng thủ |

## Không thay được gì

- **Thao tác ghi** (POST): probe không gọi. Test qua app, và mỗi lần ghi phải
  kiểm server + ghi sổ (check 17).
- **Tham số tổ hợp** (`status_ids[]` + `bookmarked_only`, `direction=after`):
  gọi tay bằng curl sau probe. Hôm nay nhờ gọi tay mới biết `after` trả cũ→mới
  còn `before` trả mới→cũ.

## Output bắt buộc vào báo cáo

Bảng "Tài liệu nói / Server thật trả" cho mọi dòng 🔴/NULL-NEST/DRIFT/TIME, và
danh sách **gửi đội API**. Đồng thời ghi vào
`memory/per-project/<project>/known-quirks.yaml`.
