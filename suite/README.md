# Regression Suite — audit hôm nay = test ngày mai

## Vì sao có thư mục này

Trước v2.0 mỗi lần audit là làm lại từ đầu: sinh case → tap → Read ảnh → kết luận →
**mất sạch khi đóng session**. Không ai trả lời được câu "màn này hôm nay có regress
so với hôm qua không?" nếu không chạy lại toàn bộ bằng mắt (đắt + không deterministic).

Suite là nơi audit đọng lại. Case đã chứng minh một lần → chạy lại bằng
`run-suite.sh` với chi phí gần 0 token: lane **logic** assert trong Dart, lane
**visual** so pixel bằng `image-diff.py`. Agent chỉ tốn token nhìn ảnh khi verdict là DRIFT.

## Layout

```
suite/<project>/<Screen>.yaml          # test case (người + agent cùng đọc được)
baselines/<project>/<Suite>/<x>.png    # ảnh chuẩn + <x>.png.meta.json (device, width, ngày)
memory/per-project/<project>/suite-runs.jsonl   # lịch sử mỗi lần chạy → trend/regression
```

## Dùng

```bash
S=runtime/scripts
$S/run-suite.sh itg-mobile                     # chạy hết suite của project
$S/run-suite.sh itg-mobile/UserInfoTab         # 1 suite
$S/run-suite.sh itg-mobile --only UI-01        # 1 case
$S/run-suite.sh itg-mobile --lane logic        # chỉ lane rẻ (không cần ảnh)
$S/run-suite.sh itg-mobile --dry-run           # xem kế hoạch, không đụng máy
$S/run-suite.sh itg-mobile --update-baseline   # ghi baseline lần đầu / chấp nhận thay đổi
```

Exit code: `0` xanh hết · `3` có case FAIL/DRIFT · `4` thiếu baseline · `2` input sai.

## Ba lane — chọn đúng thì rẻ

| Lane | Dùng cho | Bằng chứng | Token ảnh |
|---|---|---|---|
| `logic` | nav, tap, validation, BR enable/disable, state | `expect()` trong integration_test | 0 |
| `visual` | fidelity Figma, layout, màu, empty/error state | % pixel khác baseline + bounding box | chỉ khi DRIFT |
| `flow` | smoke nav, deep link | maestro exit code | 0 |

**Mặc định nghiêng về `logic`.** Chỉ đưa vào `visual` cái thật sự phải nhìn mới biết.

## Baseline — luật

1. **Baseline gắn với device.** `.meta.json` ghi device + width. Chạy trên máy khác →
   ảnh bị resize → diff nhiễu. Runner cảnh báo `candidate resized`; đừng bỏ qua.
2. **Vùng động phải mask.** Đồng hồ/pin đã mask sẵn (`ignore_status_bar`). Thời gian
   tương đối ("3 phút trước"), avatar random, số badge → thêm `ignore: ["x,y,w,h"]`
   (hỗ trợ `%`). Không mask = suite flaky = suite chết.
3. **Đổi baseline là quyết định, không phải thao tác.** `--update-baseline` chỉ chạy khi
   anh đã xem ảnh diff và xác nhận UI mới là ĐÚNG. Chạy bừa = xoá bằng chứng regression.
4. **Threshold**: 1.0% cho màn tĩnh, 1.5–2% cho màn có ảnh/animation nhẹ. Cao hơn 3% là
   đang che giấu vấn đề — mask vùng động thay vì nới ngưỡng.

## Viết case tốt

- **1 case = 1 assertion đọc được.** `desc` phải nói rõ cái gì đúng thì mới PASS.
- **Steps ngắn nhất tới state.** Deep link > 5 lần tap: ít bước thì ít flaky.
- **Empty/error/loading có case riêng.** Bug font render drift 1.9 lọt đúng vì
  empty-state không bao giờ được trigger.
- **Case logic ưu tiên `find.byKey`** hơn `find.text` — text đổi theo i18n, key thì không.
