# Check 14 — API Contract Drift (Runtime Log)

Catch khi **code map field KHÁC với field API thật trả về** — bug mà `flutter analyze` xanh, code đúng spec, nhưng app vẫn đọc/ghi sai backend. Lộ ra từ task-044 itg-mobile (2026-06-04): dev BE trả `auto_confirm_*`, staging trả `auto_read_*`, code map theo staging → trên dev toàn bộ toggle âm thầm về OFF.

## Tại sao static + đọc doc miss

- `dart analyze` chỉ thấy code hợp lệ — không biết JSON runtime có key gì.
- Đọc api-doc: doc tả 1 environment (vd staging đã sửa), môi trường khác (dev) deploy bản cũ → doc đúng mà app vẫn sai.
- Deserialize JSON kiểu `data['x'] ?? false` → field thiếu = default, **không exception, không crash**. Hoàn toàn im lặng.

## 2 class drift

| Class | Triệu chứng | Cách catch |
|---|---|---|
| **SILENT NULL** | Code đọc field X, response không có X → store = default (false/null), UI sai | `--expect` list field code đọc → flag field vắng trong mọi response |
| **WRITE NO-ECHO** | App PATCH `field=X`, X không bao giờ xuất hiện trong response nào | Tự động: so field requested vs union keys returned |
| **CROSS-ENV** | dev vs staging trả field-set khác nhau | `flavor-parity.sh` diff keys 2 log |

## Quy trình

### Bước 1: Capture log API (console `flutter run`, KHÔNG phải syslog)

Field body đầy đủ chỉ in ở console `flutter run` (base_api.dart `print('BODY: ...')`). Cách chắc nhất:

```bash
flutter run --flavor dev -t lib/main.dart > /tmp/dev.log 2>&1 &
# … điều hướng tới màn cần test, thao tác toggle/submit …
```

Hoặc capture syslog (có thể truncate body dài):

```bash
./runtime/scripts/api-contract-audit.sh --capture --bundle com.wssv.itg.dev --seconds 25
```

### Bước 2: Audit 1 environment

```bash
# Field code ĐỌC từ response (lấy từ store/model — vd ChatSettingsStore _applyData)
EXPECT="auto_read_all_messages,hide_auto_reply_in_chat,show_preview_before_send,..."
./runtime/scripts/api-contract-audit.sh /tmp/dev.log --expect "$EXPECT"
```

Đọc output:
- `📡 Endpoints + data keys returned` — field THẬT mỗi endpoint trả.
- `✍️ Fields app tried to WRITE` + `🔴 DRIFT … requested but NEVER returned` — class WRITE NO-ECHO.
- `🔎 --expect` + `🔴 SILENT NULL …` — field code đọc mà API không trả.

Exit code `3` nếu có drift (CI-friendly).

### Bước 3: So 2 environment (nếu nghi deploy lệch)

```bash
# Cùng thao tác trên cả 2 flavor, lưu 2 log
./runtime/scripts/flavor-parity.sh /tmp/dev.log /tmp/stg.log --labels dev,staging
```

`🔴 DRIFT <endpoint>` + danh sách `chỉ ở dev` / `chỉ ở staging` = field-set lệch giữa môi trường. Nguyên nhân thường: BE deploy lệch, hoặc đổi tên field 1 bên chưa sync.

### Bước 4: Lấy danh sách `--expect` từ đâu

Field code ĐỌC = các key store/model parse từ response. Ví dụ Flutter:

```dart
// ChatSettingsStore._applyData
_autoConfirmAll = _asBool(data['auto_read_all_messages']);  // ← key này
```

Grep nhanh: `grep -oE "data\[['\"][a-z_]+['\"]\]" <store.dart>` → danh sách key → nối thành `--expect`.

## Severity

- **CRITICAL** — field core của feature (toggle settings, money, status) drift → feature sai im lặng.
- **WARNING** — field phụ (analytics, optional) drift.
- Luôn kèm: endpoint, field nào, env nào, đề xuất (sync tên field / deploy lại BE / cập nhật map code).

## Anti-false-positive

- Field optional BE cố tình không trả khi null (vd `avatar_url`) → KHÔNG phải drift. Đối chiếu api-doc trước khi kết luận CRITICAL.
- Endpoint chỉ gọi ở 1 flavor (vd debug-only) → parity "only-in" là expected, hạ INFO.
- Capture quá ngắn → endpoint chưa kịp gọi → "không thấy field" ≠ "field thiếu". Đảm bảo đã trigger đúng action trước khi kết luận.

## Giới hạn parser (đọc trước khi tin số 0)

- **Body 1 dòng**: parser match `BODY: {json}` trên MỘT dòng — đúng với log `flutter run` console (input chính). Nếu dùng `--capture` (syslog) mà body dài bị wrap nhiều dòng → call đó bị bỏ qua, hiện "API calls: 0". → Ưu tiên log `flutter run` console, đừng tin số 0 từ syslog wrap.
- **`--capture` process predicate** dùng `${BUNDLE##*.}` (suffix bundle) làm tên process — iOS process thật có thể là `Runner`/product name khác → capture rỗng. Nếu `--capture` ra 0 call, fallback: redirect `flutter run ... > /tmp/x.log` rồi truyền file.
