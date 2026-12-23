# Check 17 — Real-Data Edges, Server Verify & Test-Data Ledger

`flutter test` với fake repository và dữ liệu mẫu 6 hàng đều xanh. Nhưng chỉ
riêng phiên lsite 2026-09-29 đã có **4 lỗi của app** chỉ lộ ra khi chạy với dữ
liệu thật. Check này là checklist + quy trình để lần sau tự đi tìm chúng, thay vì
tình cờ đụng phải.

## A. Checklist — thứ chỉ dữ liệu thật mới lộ

Chọn dữ liệu thử CỐ Ý để chạm từng dòng:

| # | Tình huống | Lỗi thật đã gặp |
|---|---|---|
| 1 | Bản ghi có **quan hệ lồng nhau** (trả lời, trích dẫn, template con) | `reply_message.created_at: null` → parse hỏng cả trang |
| 2 | Danh sách **vượt 1 trang** — cuộn tới đáy, đếm request `page=2` | (đạt) — nhưng phải thấy request thật trong log |
| 3 | Tìm/nhảy tới bản ghi **nằm ngoài trang đã tải** | Nhảy "áng chừng" theo `maxScrollExtent` rơi trượt với list dựng lười + item cao thấp khác nhau |
| 4 | Số đếm **toàn cục** vs **đang lọc** (badge tab, tổng chưa đọc) | Badge tab dùng số đã lọc → biến mất khi bật filter |
| 5 | **Lỗi 5xx** từ server hiện lên UI | Toast in nguyên `Undefined variable $userId` |
| 6 | Nội dung có **HTML entity / thẻ**, emoji, chữ rất dài | `Kh&ocirc;ng` hiện thô |
| 7 | **Ảnh nặng** (avatar gốc 190KB cho ô 40px) | Danh sách trống avatar vài giây — ghi cho API |
| 8 | Thời gian **2 định dạng** / **máy khác múi giờ** (emulator để UTC+7) | Giờ lệch nếu parse naive |
| 9 | Thao tác làm hàng **rời khỏi bộ lọc hiện tại** (bỏ bookmark khi đang lọc bookmark) | Phải tải lại, không chỉ sửa tại chỗ |
| 10 | Dữ liệu **đổi từ nơi khác** trong lúc màn đang mở (gửi bằng curl) | Kiểm polling / realtime có kéo về không |
| 11 | Quay lại màn trước sau khi thao tác ở màn sau | Danh sách phải phản ánh (đã đọc, trạng thái mới) |
| 12 | Chạy **cả iOS lẫn Android** | Không lỗi riêng lần này — nhưng phải chạy mới được nói vậy |

## B. Server verify — màn báo "đã lưu" chưa chứng minh gì

Sau MỖI thao tác ghi trên UI, gọi API đọc lại và so:

```bash
./runtime/scripts/test-ledger.sh verify "bookmark <id>" \
  "curl -s -H 'Authorization: Bearer $API_TOKEN' '$BASE/api/rooms?per_page=3'" \
  '"id":<id>,"bookmarked":true'   # chuỗi phải có trong output
```

Đã bắt được lỗi ngược chiều: server **đã lưu** tin trả lời, nhưng app
hiện `未送信`. Nếu chỉ nhìn UI sẽ kết luận "gửi hỏng". Nếu chỉ nhìn server sẽ kết
luận "gửi được". Phải xem cả hai mới ra đúng lỗi: app parse hỏng response.

⚠️ Đừng bấm `再送する` khi server đã có tin — sẽ ra tin trùng.

## C. Test-data ledger — dọn dữ liệu thật

Test trên dev/staging là **ghi thật**: mở hội thoại là `mark-as-read`, vuốt là
bookmark hoặc ẩn. Mọi thao tác ghi đều phải vào sổ NGAY lúc làm:

```bash
./runtime/scripts/test-ledger.sh init myapp-chat
./runtime/scripts/test-ledger.sh add "mở phòng <id> (đánh dấu đã đọc)" \
  "curl -s -X POST -H 'Authorization: Bearer $API_TOKEN' -H 'Content-Type: application/json' \
   -d '{\"room_id\":<id>,\"is_read\":false}' $BASE/api/mark-as-read"
./runtime/scripts/test-ledger.sh add "gửi 5 tin test vào phòng demo" --irreversible "API xoá đang lỗi"
# … cuối phiên
./runtime/scripts/test-ledger.sh revert      # in luôn khối báo cáo
```

Quy tắc chọn dữ liệu: ưu tiên bản ghi demo / bản ghi của tài khoản thử. Thao tác
**không trả lại được** (gửi tin cho khách thật, xoá) → hỏi trước, hoặc chỉ làm
trên bản ghi demo.

## D. Nhập liệu trên thiết bị — bẫy đã gặp

| Công cụ | Bẫy | Cách làm |
|---|---|---|
| iOS `idb ui text` | Chuỗi dài rơi ký tự; **không gõ được chữ Nhật** (`No keycode found for か`) | `type-text.sh` đã tự chia đoạn 4 ký tự và báo lỗi khi có chữ ngoài ASCII |
| iOS sim | Không hiện bàn phím phần mềm → toạ độ nút đáy KHÔNG đổi | Tốt hơn Android cho luồng có nhập liệu |
| Android `adb input text` | Rơi/nhân ký tự; dấu cách phải là `%s` | Gõ từng đoạn ngắn, nghỉ 0.4s; soi mật khẩu bằng nút mắt trước khi submit |
| Android bàn phím | `keyevent 111` **không đóng** bàn phím trên emulator → nút đáy bị đẩy lên, chạm toạ độ cũ gõ nhầm phím | Chụp lại rồi mới chạm; hoặc `keyevent 4` (cẩn thận: có thể back khỏi màn) |
| Android 14+ | Popup "Try out your stylus" nuốt chữ | Cancel popup; `settings put secure stylus_handwriting_enabled 0` |
| Cả hai | `maestro inputText` (type-text.sh) cũng không gõ được CJK | Như trên |
| Toạ độ | Ảnh đã thu nhỏ ≠ toạ độ thiết bị | iOS: đọc trên `<out>_pt.png` (đơn vị điểm). Android: nhân hệ số (1080 / bề ngang ảnh) |

Nhấn giữ: iOS `idb ui tap --duration 1.0`, Android `adb shell input swipe X Y X Y 900`.

## Output bắt buộc vào báo cáo

1. Checklist A: dòng nào đã chạm, dòng nào không có dữ liệu để chạm.
2. Số thao tác ghi đã kiểm server (B).
3. Khối `test-ledger.sh report` (C) — nhất là các dòng **không trả lại được**.
