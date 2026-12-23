# Check 18 — Widget test: bắt lỗi thật mà không cần máy ảo

Widget test chạy vài giây, không cần simulator, không tốn token ảnh. Phần lớn bug QA về
trạng thái, giới hạn nhập, toast, quyền và tràn chữ đều canh được ở đây. Máy ảo để dành
cho thứ chỉ máy ảo mới có: native, bàn phím, WebView, hiệu ứng, quyền hệ thống.

Code mẫu chạy được: `patrol-templates/widget-test-recipes.dart.template`.

## A. Quy trình cho một bug

```bash
scripts/affected-tests.py --repo <app> --run        # đúng test chạm tới diff, có giới hạn giờ
scripts/red-green.sh --test test/x_test.dart --src lib/x.dart   # bỏ fix ra có ĐỎ không?
```

**Test chỉ thấy xanh thì chưa chứng minh gì.** Viết sau khi đã fix, nó có thể xanh cả khi
bug còn nguyên. `red-green.sh` dựng worktree tạm, bỏ fix ra và đòi test phải đỏ. Đỏ vì lỗi
biên dịch không được tính (exit 2).

`affected-tests.py` còn in các file vừa đổi mà **không test nào chạm tới**: đó là chỗ cần
viết thêm, hoặc phải nhìn tận mắt trên máy ảo.

## B. Kỹ thuật theo loại lỗi

| Lỗi cần canh | Cách viết |
|---|---|
| Tràn chữ, gãy hàng | Chạy cùng một test ở 320/390/430pt × cỡ chữ 1.0/1.3, rồi `expect(tester.takeException(), isNull)` |
| Đụng tai thỏ, thanh dán bật sai phía | Bọc `MediaQuery` với `padding`/`viewPadding` top 59, `platform: TargetPlatform.iOS`, so `getRect` của hai widget |
| Kích thước, màu, chữ theo thiết kế | `getSize` + đọc `decoration`/`style` của đúng widget. Chặt hơn ảnh chụp và không lệch theo máy |
| Ảnh chết | `flutter_test` chặn mạng nên mọi `NetworkImage` đều hỏng sẵn; cần `runAsync(delay 50ms)` rồi `pump` để lỗi kịp về |
| Bấm hai lần, lệnh chồng nhau | Repository giả trả `Completer.future`, giữ lệnh đầu lơ lửng rồi bấm tiếp, đếm số lần gọi |
| Sự kiện realtime tới trước response | Vẫn `Completer`: phát sự kiện socket khi lệnh gửi chưa xong, rồi đòi đúng MỘT bản ghi |
| Lỗi 5xx khác mất mạng khác hết quyền | Repository giả ném từng loại; mỗi loại một test, kiểm cả thứ KHÔNG được hiện |
| Clipboard, mở link, rung | Giả `SystemChannels.platform` / channel của plugin, gỡ trong `addTearDown` |
| Giới hạn ký tự | Thử đúng N và N+1; thêm emoji, xuống dòng thừa, thẻ HTML dán vào |
| Chữ dựng sẵn của Flutter ra tiếng Anh | Pump app thật, kiểm `locale` và nhãn thanh dán/chọn |
| Chữ Nhật/Trung/Hàn | `enterText` nhận mọi chữ. Máy ảo thì idb, adb, maestro đều không gõ được |

## C. Bẫy làm test đỏ oan hoặc xanh giả

1. **`find.widgetWithText(FilledButton, …)` ra 0 với nút `.icon`**: constructor đó dựng
   subclass nội bộ. Tìm bằng `find.text` rồi tap.
2. **Đếm đôi sau khi push route**: màn cũ vẫn nằm trong cây. Khoanh lại bằng
   `find.descendant(of: find.byType(ManMoi), matching: …)`.
3. **`pumpAndSettle` treo** ở màn có `Timer.periodic`, vòng xoay, skeleton. Dùng
   `pumpUntil` trong file mẫu.
4. **"A Timer is still pending"** ở cuối test: toast còn hẹn giờ tắt. `pump` thêm đúng
   thời lượng của toast.
5. **`ListView` chỉ dựng phần đang thấy**: phần dưới chưa có trong cây. Tăng
   `tester.view.physicalSize` cho cao hẳn (800×2400) hoặc kéo tới.
6. **Khung test mặc định là 800×600**, rộng hơn điện thoại: bug tràn không lộ. Màn hẹp
   phải tự đặt, và `addTearDown(tester.view.reset)`.
7. **Con của `Stack` toàn `Positioned`** có thể co về 0: `find` vẫn thấy mà người dùng
   thì không. Kiểm thêm `getSize`, hoặc tap thật và coi cảnh báo `warnIfMissed` là lỗi.
8. **Ngày thật**: test đóng đinh "hôm nay" xanh hôm nay, đỏ tuần sau. Truyền ngày vào.
9. **Golden** không nạp phông thật và lệch theo máy; `Stopwatch` không theo đồng hồ giả.
   Ưu tiên assert số đo; golden thì gắn tag và để ngoài suite chính.
10. **Một test cũ treo cả suite**: đừng bỏ hẳn việc chạy test. `affected-tests.py --run` có
    giới hạn giờ và dọn luôn tiến trình `flutter_tester` con.

## D. Widget test KHÔNG chứng minh được

Plugin native, hộp thoại xin quyền, thứ tự callback của hệ điều hành, WebView, deep link,
bàn phím che nút, hiệu năng. Những thứ này sang Check 19.
