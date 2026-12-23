# flutter-auto-test

**Tiếng Việt** · [English](./README.en.md)

![Màn Tin nhắn của một app Flutter. Ô tìm kiếm cao 42pt trong khi thiết kế ghi 38pt.](./docs/images/hero.png)

Màn hình này có hai lỗi. `flutter analyze` chạy xong bảo: *No issues found!*

Lỗi thứ nhất ở trong ảnh: ô tìm cao hơn thiết kế 4pt. Lỗi thứ hai thì ảnh không cho thấy: bấm **Gửi** nhanh hai lần là gửi hai tin.

Đây là skill cho [Claude Code](https://docs.anthropic.com/en/docs/claude-code/skills) để tìm những lỗi như vậy. Nó mở app trên máy ảo, bấm thử, đọc log, đo màn hình rồi chỉ ra dòng code cần sửa.

## Nó làm gì với hai lỗi trên

Đo ô tìm ngay trên ảnh chụp, không nhìn áng chừng:

```console
$ measure-box.py demo.png --width 390 --at 300,125 --expect 358x38
358.0x42.0pt tại (16.0,111.0) nền #F1F3F6
❌ thiết kế 358x38 → lệch +0.0 x +4.0
```

Sửa nút Gửi, viết test, rồi **bỏ bản sửa ra** xem test có đỏ không. Test mà vẫn xanh thì nó chẳng canh được gì:

```console
$ red-green.sh --test test/send_button_test.dart --src lib/send_button.dart
── có fix: phải XANH
  ✅ xanh
── bỏ fix (HEAD): phải ĐỎ
  bấm Gửi hai lần chỉ gửi một tin [E]
✅ đỏ khi bỏ fix, xanh khi có fix → test canh được bug
```

## Cài

```bash
git clone https://github.com/sonhai88/flutter-auto-test-skill.git ~/.claude/skills/flutter-auto-test
pip3 install pillow numpy pyyaml
```

Mở lại Claude Code trong project Flutter và nói chuyện như với một tester:

| Bạn nói | Nó làm |
|---|---|
| "Kiểm màn đăng nhập giúp mình" | Đọc code; có máy ảo đang bật thì mở màn đó lên bấm thử |
| "Màn này khớp Figma chưa?" kèm link | Chụp màn thật, so từng phần với thiết kế |
| "Ghép API này vào màn danh sách" | Gọi thử server trước, báo chỗ tài liệu nói một đằng server trả một nẻo |
| "Sửa bug bấm hai lần gửi hai tin" | Sửa, viết test, chứng minh test bắt được đúng bug đó |
| "Hôm nay có gì hỏng so với lần trước không?" | Chạy lại các ca đã lưu, chỉ ra ca vừa gãy |

Để bấm trên máy ảo cần thêm [Maestro](https://github.com/mobile-dev-inc/maestro). Có [idb](https://github.com/facebook/idb) thì thao tác trên iOS nhanh hơn nhiều. So với Figma cần Figma MCP.

## Nó khó tính ở chỗ nào

- Bấm xong mà màn hình không đổi là **hỏng**, không phải "đã bấm".
- Đang mở nhầm app, hoặc máy ảo đang có phiên khác dùng, thì **dừng lại** trước khi chạm.
- Phải sửa tạm code để thử thì trả về **đúng từng byte**, quên trả là không cho báo xong.
- Code chưa push thì **chưa xong**, vì người test sẽ nhận bản cũ.
- Bạn bảo "chỗ này không phải lỗi", nó đề xuất ghi lại để lần sau khỏi báo nữa.

## Nó không làm được gì

Nó không biết app dùng có sướng tay không, không nghịch lung tung ra lỗi lạ như người, và không quyết định thay bạn là đã phát hành được chưa. Nó cũng chỉ chạy trên máy ảo: thông báo đẩy khi app đã tắt, thanh toán, micro vẫn phải thử trên máy thật.

Luật kiểm code mặc định viết theo Riverpod, Dio, GoRouter và một design system riêng. App của bạn dùng thứ khác thì chép [`projects/_template.yaml`](./projects/_template.yaml) ra và sửa lại.

## Đọc thêm

- [SKILL.md](./SKILL.md): toàn bộ quy trình Claude làm theo
- [Viết widget test bắt lỗi thật](./runtime/checks/18-widget-test-patterns.md) và [các bẫy khi làm việc với máy ảo](./runtime/checks/19-device-session.md): đọc được cả khi không dùng skill
- [Chi tiết](./docs/CHI-TIET.md): bộ lọc báo nhầm, cấu hình, lộ trình
- [CHANGELOG](./CHANGELOG.md)

[MIT](./LICENSE) · [@sonhai88](https://github.com/sonhai88)
