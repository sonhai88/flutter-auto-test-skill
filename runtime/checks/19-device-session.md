# Check 19 — Kỷ luật phiên máy ảo

Phần lớn thời gian mất trên máy ảo không phải vì bug của app. Nó mất vì nhìn nhầm app,
chạm nhầm máy, chạy bản build cũ, hoặc để sót code thử.

## A. Trước khi chạm

```bash
export FAT_DEVICE=<udid|serial>          # ghim máy; mọi script và maestro đều theo
runtime/scripts/device-guard.sh --project <app> --app "<tên app | application id>"
```

Exit 3 thì dừng. Phiên khác đang giữ máy → **bật máy khác**, đừng kill phiên kia. App lạ
nhảy lên giữa chừng thì chạy lại guard trước loạt tap kế tiếp.

## B. Chạm có kiểm chứng

```bash
runtime/scripts/tap.sh --pct 50 38.5 --verify --shot
runtime/scripts/swipe.sh 50 80 50 30 --verify
```

`--verify` lấy mốc khi màn đã đứng yên, so lại sau thao tác, và **exit 4 nếu màn không đổi**.
Lệnh tap chạy xong không có nghĩa là app đã nhận: tap lúc màn đang cuộn hay chuyển cảnh
bị nuốt mất mà không báo. Màn có hoạt ảnh chạy mãi thì `--verify` kém tin cậy (script tự
cảnh báo). Vuốt tới cuối danh sách ra 4 là bình thường.

Maestro mất 8–9 giây mỗi lần tap theo chữ. Màn có đếm giờ thì tap theo `--pct` (đi qua idb).

## C. Ảnh không như mong đợi → loại trừ theo thứ tự này

1. **Đúng app chưa?** Chạy guard.
2. **Đúng bản build chưa?** Hot reload hỏng mà không ai báo. Đếm số dòng `Reloaded` /
   `Restarted` trong log trước và sau; `grep` suông sẽ khớp dòng của lần trước. Nghi ngờ
   thì chèn tạm một khối đỏ vào đúng chỗ: không thấy đỏ tức là đang nhìn bản cũ.
3. **Log có `Error:` mà `flutter analyze` sạch?** Compiler tăng dần bị lệch sau khi chạy
   lâu. Chạy lại `flutter run`, đừng đi sửa code.
4. Thêm asset, đổi native, đổi plugin → phải `flutter run` lại.
5. Đổi `home:` hoặc màn đang nằm sâu → hot **restart**; hot reload giữ nguyên ngăn xếp.
6. Hai ảnh liên tiếp trùng nhau → thao tác không có tác dụng, chưa phải app đúng.

**Cold start sau hot restart chạy code CŨ.** `terminate` rồi mở lại là chạy bản đã cài,
không có thay đổi vừa nạp nóng. Cài lại rồi mới test cold.

## D. Ép một nhánh khó tạo

```bash
scripts/temp-hack.sh begin lib/core/network/api_client.dart lib/app/app.dart
# …sửa, hot restart, chụp…
scripts/temp-hack.sh restore        # trả về, so từng byte
```

`done-gate.sh` chặn nếu còn quên trả. Đừng `git checkout`: mất luôn phần chưa commit.

**Giả mất mạng trên simulator**: nó dùng chung mạng với máy Mac, tắt Wi-Fi là đứt luôn
phiên agent. Ép tạm hai chỗ, cùng đọc một file cờ (app trên simulator đọc được `/tmp`):
nguồn trạng thái mạng trả `!File('/tmp/app_offline').existsSync()` mỗi giây, và interceptor
của HTTP client từ chối bằng lỗi kết nối khi có file đó. `touch` là mất mạng, `rm` là có
lại, thử được cả luồng tự tải lại. Android thì có sẵn
`adb shell cmd connectivity airplane-mode enable`.

## E. Deep link: đủ 4 ca

iOS và Android × app đang tắt (cold) và đang mở (warm). Mỗi ca hỏng vì một lý do riêng:

- iOS có `SceneDelegate` tự viết → universal link vào scene, plugin nghe ở `AppDelegate`
  không nhận. Phải chuyển tiếp ở cả `willConnectTo` lẫn `scene(_:continue:)`.
- Android: `flutter_deeplinking_enabled` phải nằm trong `<activity>`; đặt ở `<application>`
  bị bỏ qua và Flutter tự push thêm một route nữa.
- Link ra trình duyệt → so domain khai trong app với domain đang host AASA/assetlinks, và
  hỏi người test đang cầm flavor nào, trước khi đọc code.
- iOS mở Safari kèm banner "Open" → AASA đã khớp, iOS chỉ đang nhớ lựa chọn cũ.

## F. Lỗi chỉ thấy khi chuyển động

"Nháy một cái" thì ảnh chụp không bắt được. Quay video rồi đo:

```bash
runtime/scripts/flash-frames.py rec.mp4 --band 0,0.06 --strip strip.png
```

Ra thời điểm và độ dài từng cú nháy, để đối chiếu với lời mô tả của người báo.

## G. Đo, đừng nhìn áng chừng

```bash
runtime/scripts/screenshot.sh /tmp/full.png --full
runtime/scripts/measure-box.py /tmp/full.png --width 390 --at 195,120 --expect 358x38
```

Ảnh thu nhỏ giấu mất 3–5pt. Báo "khớp thiết kế" thì phải kèm số đo.

## H. Giới hạn của máy ảo — đừng đuổi theo như bug

| Hiện tượng | Thực tế |
|---|---|
| Nhận giọng nói luôn báo lỗi trên iOS simulator | Không có đầu vào âm thanh. Chỉ kiểm được hộp thoại quyền và locale |
| Tap vào WebView không ăn trên iOS simulator | Maestro và tap toạ độ không tới platform view. Dùng Android, hoặc nhờ người bấm |
| App "văng" về Home khi gõ chữ, không có crash log | Phím Cmd bị kẹt sau khi gửi phím tắt bằng AppleScript. Nhả phím bằng `idb ui key 227` |
| Hai emulator Android cùng lúc, mạng rụng, ANR | Chỉ bật một |
| Android debug giật | Lớp kiểm Vulkan. Đo hiệu năng bằng `--profile` |
| CAPTCHA bật bài chọn ảnh | Không tự giải. Nhờ người, và chạy hết luồng cần đăng nhập trước khi thử đăng xuất |

## I. Expect của bug phải có nguồn

Expect do công cụ sinh test tự suy ra **không phải spec**. Luật nghiệp vụ (giới hạn số lần,
khoá, huỷ phiên) không có trong thiết kế hay spec → hỏi người phụ trách rồi mới code.
Từng có luật "sai 5 lần thì huỷ phiên" lên tới store trong khi khách chốt không giới hạn.

Báo backend thiếu gì thì ghi rõ **endpoint nào, môi trường nào, kiểm ngày nào**.

## J. Kết thúc phiên

Trả code ép tạm · trả dữ liệu (`test-ledger.sh revert`) · tắt máy ảo **do mình bật** ·
trả app của người khác lên trên nếu đã đẩy nó xuống.
