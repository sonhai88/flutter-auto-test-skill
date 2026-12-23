---
name: flutter-auto-test
description: AI auditor cho Flutter — STATIC (code compliance) + RUNTIME (thao tác app trên iOS Simulator/Android Emulator). Static catch hardcode color/architecture/icons; Runtime catch render drift vs Figma, exception lúc chạy, deep link crash, state coverage thật, và API contract drift (field code đọc/ghi mà BE không trả — analyze sạch vẫn lọt). REGRESSION SUITE (v2.0): case audit sinh ra được lưu thành suite YAML + pixel baseline, chạy lại bằng 1 lệnh với ~0 token ảnh — biết ngay hôm nay có regress so với lần trước không. Tự control sim qua xcrun + Maestro. Self-improving qua FP database + pattern lifecycle. Auto-trigger: /flutter-auto-test, "audit screen", "test app trên simulator", "kiểm tra UI runtime", "screenshot app", "xem code khớp Figma", "API gọi đúng chưa", "field BE khớp code chưa", "test API trên app", "chạy lại test màn X", "có regress không", "so với hôm qua", "regression", "test suite mobile", "baseline ảnh", "ghép API", "nối API vào màn", "docs API còn vấn đề gì", "spec lệch server", "test với dữ liệu thật", "dọn dữ liệu test", "viết widget test", "test có canh được bug không", "tap không ăn", "đo pixel so design", "bug nháy màn hình".
---

# Flutter Auto Test Skill

## Mục đích

Skill thay thế 70% workload tester thật cho Flutter project — **STATIC + RUNTIME**:

### STATIC (code-level, không cần app chạy)
- **Design system compliance**: hardcode color, spacing arbitrary, fontsize lệch scale
- **Architecture rules**: Riverpod + Dio + GoRouter pattern đúng
- **Icons compliance**: dùng LmeIcons, cấm Material Icons
- **i18n check**: text tiếng Việt có dấu, không hardcode
- **States coverage** (static): code có handle loading/error/empty không

### RUNTIME (cần iOS Simulator / Android Emulator booted)
- **Deep Visual Audit (v1.4 — 10 rules)**: WCAG contrast, touch target, typography hierarchy, color semantic, UX flow anti-patterns, content preview, time format, state coverage, active state, dark mode coverage
- **Visual Figma drift**: screenshot vs Figma spec — vision-based diff với element matching
- **Runtime exceptions**: parse Flutter log → catch RenderFlex overflow, setState after dispose, PlatformException
- **States coverage (runtime)**: trigger thật loading/error/empty state, verify render đúng
- **Deep link validation**: test URL routing không crash với invalid params
- **Push notification handling**: fake APNs payload, test foreground/background/killed state
- **Edge case status bar**: low-battery, bad-signal scenarios
- **Widget-level tap (v1.3)**: integration_test + Patrol templates cho click button by Key/Text
- **API contract drift (v1.6)**: parse log API runtime → catch field code đọc/ghi mà BE KHÔNG trả (silent null, `analyze` sạch vẫn lọt) + cross-flavor parity dev↔staging
- **Reliable tap (v1.6)**: `tap-element.sh` tap theo bounds THẬT từ hierarchy (text → center, `--right` cho toggle) — hết trượt như `tap.sh --xy`
- **Token-lean runtime (v1.7)**: `screenshot.sh` MẶC ĐỊNH downscale ảnh xuống 600px (vẫn đọc rõ JP text, rẻ ~4x token; `--full` khi cần Figma pixel-diff). `tap.sh --pct X Y` tap theo % màn (scale-independent, khỏi tính px/3) + `--shot` tự chụp ảnh nhỏ sau tap (gộp 1 lệnh). **Flutter thường KHÔNG expose text vào a11y → `tap-element.sh`/`tapOn text` hay miss → đọc screenshot rồi `--pct`.**
- **Regression suite + pixel baseline (v2.0)**: `run-suite.sh` replay case đã sinh (lane `logic` = integration_test, `visual` = pixel diff vs baseline, `flow` = maestro) → bảng PASS/FAIL + trend "🆕 REGRESSION / 💚 fixed" so với lần chạy trước (`memory/per-project/<p>/suite-runs.jsonl`). `image-diff.py` cho verdict bằng SỐ (diff %, bounding box vùng đổi) → chỉ Read ảnh khi DRIFT. `stabilize` chụp tới khi 2 frame trùng → màn đang animate ra `UNSTABLE` thay vì DRIFT giả. Suite ở `suite/<project>/<Screen>.yaml`, baseline ở `baselines/<project>/<Suite>/`.
- **Server thật (v2.2)**: `api-spec-probe.py` dò spec vs server TRƯỚC khi code (5xx, null lồng nhau, sai kiểu, mã lạ, trộn múi giờ); `test-ledger.sh` kiểm server sau mỗi thao tác ghi + ghi sổ + trả dữ liệu dev về như cũ; checklist 12 tình huống chỉ dữ liệu thật mới lộ + bẫy nhập liệu idb/adb (`runtime/checks/16`, `17`).
- **Kỷ luật phiên máy ảo (v2.3)**: `device-guard.sh` chặn chạm nhầm máy/nhầm app/máy phiên khác đang dùng; `tap.sh`/`swipe.sh --verify` exit 4 khi màn không đổi; `temp-hack.sh` ép tạm rồi trả về từng byte. Chi tiết: `runtime/checks/19-device-session.md`.
- **Test có bằng chứng (v2.3)**: `affected-tests.py` chọn đúng test chạm tới diff; `red-green.sh` bỏ fix ra và đòi test phải ĐỎ; `measure-box.py` đo pt thật; `flash-frames.py` bắt lỗi nháy từ video. Công thức widget test: `runtime/checks/18-widget-test-patterns.md`.
- **2-lane architecture (v1.8)**: `probe-capability.sh` (1 lần/session) phát hiện device + flavor đang chạy + a11y-text? → route: **LOGIC → integration_test in-process (assert programmatic, 0 token ảnh, re-run miễn phí)**, **VISUAL → screenshot downscaled (chỉ Figma fidelity)**. `run-integration-test.sh` có watchdog timeout + auto-flavor (hết treo). Capability cache ở `memory/per-project/<project>/capability.yaml`.

**Self-improving**: mỗi lần audit học từ feedback anh → false-positive database + pattern lifecycle.

## Khi nào trigger

### ⚠️ STEP -1 — VERIFY LAYER ROUTER (chạy TRƯỚC mọi thứ khi có diff)

**Vòng "fix 2-3 lần" hầu hết không phải viết code sai — mà là VERIFY NHẦM TẦNG rồi báo xong.**
Có diff trong repo (đang fix bug / vừa code xong) → routing bằng script, đừng tự nhớ:
```bash
~/.claude/skills/flutter-auto-test/scripts/verify-plan.sh          # working tree
~/.claude/skills/flutter-auto-test/scripts/verify-plan.sh --range HEAD~1..HEAD
```
Script map `git diff` → tầng verify tối thiểu + lệnh copy-paste. Những tầng `flutter analyze`
KHÔNG nhìn thấy (mỗi cái là 1 lần đã trả giá thật):

| Diff chạm | analyze thấy? | Verify bắt buộc |
|---|---|---|
| `.kt` `.swift` `.pbxproj` `build.gradle` | ❌ mù hoàn toàn | `./gradlew :app:compileStagingReleaseKotlin` / `xcodebuild -list` |
| `fontWeight` / `pubspec` fonts | ❌ sạch nhưng render snap | `scripts/check-fontweight-bundle.sh` |
| API call trong loop/đệ quy | ❌ | đọc log runtime, đếm request trên data NHIỀU + LỒNG NHAU |
| spacing/màu/Text/`lib/page/`,`lib/widget/` | ❌ | hot reload + 1 screenshot keystate vs số thật từ Figma node |
| logic/state/count | ⚠️ một phần | `flutter test test/<dir>/` hoặc integration_test assert |
| `TODO`/placeholder mới | ❌ | reconcile với design node TRƯỚC khi báo xong |
| gate `Platform.is*` | ❌ | test cả 2 platform, hoặc ghi rõ platform chưa verify |

**Luật:** verify ở tầng THẤP hơn tầng của bug = báo xong dối. "Compile sạch" ≠ "runtime đúng".

### ⚠️ STEP 0 — DEVICE-FIRST GATE (BẮT BUỘC, override mọi mode bên dưới)

**TRƯỚC KHI chọn static hay runtime, LUÔN chạy đầu tiên:**
```bash
./runtime/scripts/device-list.sh --json
```

- **CÓ sim/device booted → RUNTIME LÀ BẮT BUỘC.** Phải `screenshot.sh` màn hiện tại → `Read` ảnh → (có Figma URL thì) diff visual. **CẤM kết luận "khớp / không khớp / có lỗi UI" chỉ từ đọc code.** Static vẫn chạy nhưng PHẢI kèm bằng chứng ảnh thật. Cần điều hướng tới màn khác → `launch-app.sh` + `tap.sh`/Maestro, KHÔNG bắt anh tự bấm.
- **Trước cú chạm đầu tiên (v2.3)**: `./runtime/scripts/device-guard.sh --project <app> --app "<tên app>"`. Exit 3 → DỪNG: nhiều máy thì `export FAT_DEVICE=<id>`, phiên khác đang giữ thì bật máy khác.
- **KHÔNG có device → static-only**, nhưng cuối report PHẢI nói thẳng: *"⚠️ Chưa verify runtime — anh boot simulator (`flutter run --flavor dev`) để em screenshot màn thật + diff Figma."* KHÔNG ngầm coi static = đủ.

**Lý do (bài học 2026-06-04):** em từng audit cả feature settings + 3 lần sửa UI chỉ bằng đọc code + Figma MCP, để anh tự chụp màn gửi — DÙ iPhone 15 Pro đang booted sẵn. `flutter analyze` sạch ≠ màn thật đúng. **Có device mà không nhìn màn = audit dối.** Bug overflow / wrap / spacing chỉ lộ khi render thật.


### ⚠️ STEP 0.5 — REGRESSION FIRST (BẮT BUỘC khi project đã có suite)

**Trước khi audit tay bất cứ thứ gì**, kiểm tra suite đã lưu:
```bash
ls suite/<project>/ 2>/dev/null && ./runtime/scripts/run-suite.sh <project>
```
- **Có suite → CHẠY TRƯỚC.** Rẻ (~0 token ảnh), deterministic, và trả lời câu quan trọng nhất:
  *cái đang hỏng là cái vừa sửa, hay là cái từng đúng nay gãy?* Case FAIL/DRIFT là ưu tiên #1
  của report — đừng chôn nó dưới findings mới.
- **Không có suite → audit tay như bình thường, NHƯNG bắt buộc persist case ở bước R8.5.**
- **KHÔNG chạy `--update-baseline` ở bước này.** Baseline chỉ đổi khi anh đã xem ảnh diff và
  xác nhận UI mới là đúng — xem `runtime/checks/15-visual-regression.md`.

### Static-only mode
- User gõ `/flutter-auto-test <path>`
- User nói "audit màn hình X", "check compliance file Z"
- Trước khi commit feature mobile

### Runtime mode (cần sim/device booted)
- User gõ `/flutter-auto-test --runtime <screen>`
- User nói "test app trên simulator", "screenshot app", "check app chạy thế nào"
- User nói "xem UI runtime khớp Figma chưa"
- User nói "test deep link / push notification"
- User nói "catch lỗi lúc app chạy"

### Combined mode (DEFAULT khi sim booted — xem STEP 0)
- Sim/device đang booted → MẶC ĐỊNH chạy combined (static + runtime), KHÔNG cần `--full`. STEP 0 đã ép runtime.
- User gõ `/flutter-auto-test --full <screen>` → ép combined kể cả khi phải tự boot sim.

## Tester-Replacement Mode — Logic + UI + Interaction (v1.5)

Mục tiêu: **thay tester thật**, KHÔNG chỉ diff ảnh. 1 màn target có 3 nguồn truth:
- **Figma** = UI đúng (state, element tương tác, layout, edge content dài)
- **Code** (screen + provider/store) = logic: validation, state transition, action làm gì, edge case
- **BR/spec comment** trong code = rule nghiệp vụ (vd `BR-09 並び替え chỉ bật khi ≥2 item`)

### Quy trình (chạy SAU STEP 0 — đã có sim + screenshot màn hiện tại)
1. **Đọc code target** → liệt kê: element tương tác (button/toggle/input/list), mỗi action → kết quả mong đợi, validation, edge case, BR điều kiện.
2. **Sinh test case** — mỗi case = `thao tác → expected UI (Figma) + expected logic (code)`:
   - Happy path qua flow chính
   - Mỗi element: tap / toggle / type → assert UI đổi đúng + state đổi đúng
   - Edge: list rỗng / 1 item / text dài tràn / input invalid / boundary của BR
   - State: loading / error / empty
3. **Execute trên sim** (interaction thật):
   - Flow / tap → **THỬ `tap-element.sh "<text>"` 1 lần; nếu báo "no node matching" (rất hay gặp với Flutter — app không expose text vào a11y) → chuyển ngay sang `tap.sh --pct X Y`** (v1.7): đọc screenshot, ước lượng target ở "X% width, Y% height", tap theo % (scale-independent, khỏi tính px/3, hết trượt). Toggle/switch ở mép phải → `--pct 90 <y>`. `--xy` (logical point) chỉ khi cần chính xác tuyệt đối.
   - **Gộp lệnh tiết kiệm token**: `tap.sh --pct X Y --shot` = tap xong tự chụp ảnh downscaled + in path → 1 Bash call thay vì 2.
   - Assert state nội bộ / tap chính xác theo widget → `setup-integration-test.sh` + viết `integration_test` từ template → `run-integration-test.sh`
   - Mỗi bước: `screenshot.sh` (ảnh ĐÃ downscale 600px, đọc rõ JP text, rẻ ~4x; `--full` chỉ khi Figma pixel-diff) → `Read` ảnh → so Figma (UI) + so expected (logic). Toggle/save → `stream-logs.sh --audit` xác nhận hành vi + bắt non-2xx/exception.
   - ⚠️ **TOKEN DISCIPLINE**: KHÔNG Read ảnh full-res mỗi micro-step. Chụp + Read ở **keystate** (sau khi tới màn mới / sau toggle quan trọng), batch nhiều tap giữa 2 keystate. Logic thuần (counter, validation, BR enable/disable) → xác nhận bằng 1 ảnh keystate hoặc integration_test assert, đừng chụp từng tap.
   - ⚠️ **SELF-CORRECT sau tap tới màn mới:** screenshot lại, xác nhận ĐÚNG màn/state trước khi tap tiếp. Nếu `--pct` lệch → chỉnh % theo ảnh (1 vòng là đủ vì % ổn định). KHÔNG tap mù nhiều màn liên tiếp rồi mới chụp.
4. **Report PASS/FAIL từng case** + ảnh + lý do fail + map `file:line`.

### Logic vs UI — test bằng cách nào
| Cần verify | Cách |
|---|---|
| Layout / màu / spacing / typography khớp Figma | screenshot + vision diff |
| Tap button → mở đúng màn / modal | tap + screenshot |
| Toggle → state đổi + auto-save gọi đúng | tap + screenshot + `stream-logs.sh` |
| Form validation (required, format, length) | type invalid → screenshot error state |
| State machine / điều kiện BR (enable/disable) | integration_test assert + screenshot |
| List rỗng / dài / overflow / scroll | seed data → screenshot mọi state |

⚠️ Màn dùng **stub store in-memory** (vd memo/status task 044) → "logic" chỉ test được tới hành vi stub; ghi rõ trong report, KHÔNG giả vờ đã test API thật.

### Widget test (`test/`) vs integration_test (`integration_test/`) — CHỌN ĐÚNG TOOL
Verify 1 component/layout/invariant KHÔNG cần cả app → dùng **widget test headless**, đừng nhét vào `integration_test/`.

| Mục tiêu | Tool | Lệnh |
|---|---|---|
| 1 widget: modal/card/form, invariant layout (vd "chiều cao cố định"), logic mở/đóng/cuộn | **widget test** trong `test/` | `flutter test test/x.dart` — headless, ~vài giây, KHÔNG sim/flavor |
| Full-app flow, điều hướng thật, render trên device, screenshot pixel | integration_test | `flutter test integration_test/x.dart -d <udid> --flavor dev` |

- Pump widget isolated (`pumpWidget(MaterialApp(theme: LmeTheme.light(), home: ...))` + trigger) → assert `getSize`/`find`/`maxScrollExtent`. **Assertion MẠNH hơn screenshot** cho invariant (vd `getSize(ListView).height` few==many ⇒ chiều cao cố định).
- ⚠️ File trong `integration_test/` LUÔN đòi `--flavor` + build/launch app trên device → dễ TREO chờ VM handshake (đã treo 12 phút, 2026-06-04). Test 1 widget mà để nhầm `integration_test/` = tự bắn chân. Verify component → `test/`.
- **Sau khi viết test cho bug → `scripts/red-green.sh --test … --src …` (v2.3)**. Test xanh cả khi bỏ fix là test không canh gì. Chạy lại đúng phạm vi: `scripts/affected-tests.py --run`.
- Stack modal trong 1 test: mở modal-2 khi modal-1 chưa đóng → tap nút bị che (`warnIfMissed`) → đo nhầm modal-1 (pass giả). Đóng modal trước, hoặc mở cái "lành" trước.

## Runtime Workflow

Khi user nói "test trên simulator" / "screenshot app" / "audit runtime":

### ⚙️ RUNTIME STRATEGY — 2 LANES + PROBE (v1.8, ĐỌC TRƯỚC R1)

**Gốc chi phí của runtime test = verify logic bằng MẮT (Read ảnh) thay vì assert programmatic.** Phân tuyến để mỗi việc đi đúng công cụ rẻ nhất:

```
Lane 0 — PROBE (1 lần/session): ./runtime/scripts/probe-capability.sh
   → device + flavor ĐANG CHẠY (không đoán) + a11y-text? → khoá chiến lược tap.
   Cache vào memory/per-project/<project>/capability.yaml → session sau khỏi dò lại.

Lane 1 — LOGIC  ●ƯU TIÊN● (integration_test, in-process Dart):
   nav · tap widget · counter · validation · BR enable/disable · empty/loading/error
   find.text/find.byKey + expect() → PASS/FAIL text · 0 token ảnh · deterministic · RE-RUN miễn phí
   ⚠️ Khi a11y BLIND (probe báo) → đây là CÁCH DUY NHẤT tap tin cậy. ĐỪNG đốt token
   tap-toạ-độ + Read ảnh để verify logic.

Lane 2 — VISUAL (screenshot, tối thiểu):
   chỉ pixel/Figma fidelity. screenshot.sh downscale mặc định; --full khi đo pixel.
   Chụp ở KEYSTATE (sau khi tới màn mới / sau toggle quan trọng), KHÔNG mỗi micro-step.

Lane P — PERSIST (v2.0, đóng vòng): case vừa chứng minh được → ghi vào
   suite/<project>/<Screen>.yaml (+ baseline ảnh nếu là visual).
   Lần sau: run-suite.sh chạy lại toàn bộ ~0 token, có verdict bằng số, có trend.
   KHÔNG persist = phiên sau trả tiền lại từ đầu cho đúng việc vừa làm.
```

**Định tuyến nhanh**: "logic/tương tác/state đúng không?" → **Lane 1**. "Trông có khớp Figma không?" → **Lane 2**. A11y rich (hiếm với Flutter) → maestro text rẻ, bỏ qua Lane 1 cho việc nhỏ.

### Bước R-API: Spec vs server thật — TRƯỚC khi viết model/parser (v2.2)
Task có chữ "ghép API" / "docs API còn vấn đề gì" / viết `fromJson` mới → chạy
probe TRƯỚC khi gõ code. Nó gọi thật mọi GET của nhóm và so với spec:
```bash
./runtime/scripts/api-spec-probe.py --spec '<url spec json>' --base <host> --tag "<tag>" \
  --token-env API_TOKEN --param <id có dữ liệu phong phú>=... --out /tmp/probe.md
```
Kết quả gồm: 🔴 5xx (kèm file:line), `NULL-NEST` (key null ở nhánh lồng nhau),
`DRIFT` (sai kiểu, mã ngoài danh sách mô tả), `TIME` (trộn múi giờ), HTML thô,
`UNDOC`. Mỗi dòng đổi thành một quyết định trong code — xem
`runtime/checks/16-api-spec-reality.md`. Chọn id **có** quan hệ lồng nhau / media
/ template, id rỗng thì probe xanh giả. Tham số tổ hợp (`direction`, mảng) thì
gọi tay thêm bằng curl.

### Bước R0: Capability probe (1 lần/session)
```bash
./runtime/scripts/probe-capability.sh    # device + flavor + a11y → chọn lane
```
Kết quả `a11y BLIND` (Flutter điển hình) ⇒ logic đi Lane 1, tap quick đi `tap.sh --pct`.

### Bước R1: Detect device
```bash
./runtime/scripts/device-list.sh --json
```
Nếu không có sim/device → báo "anh boot simulator trước"

### Bước R2: Pre-flight
```bash
./runtime/scripts/status-bar.sh apple    # clean status bar
```

### Bước R3: Capture state hiện tại
```bash
SS=$(./runtime/scripts/screenshot.sh --label initial)   # đã downscale 600px (rẻ ~4x)
```
Em Read screenshot → vision analyze UI. `--full` CHỈ khi cần Figma pixel-diff. KHÔNG cần `hierarchy.sh` nếu a11y BLIND (probe đã biết — nó rỗng).

### Bước R4: Compare với Figma (nếu có URL)
- Call `mcp__plugin_figma_figma__get_design_context`
- Em diff per element → output drift report (Read ảnh `--full` ở keystate)
- Kích thước thì ĐO, đừng nhìn áng chừng: `measure-box.py <ảnh --full> --width <pt> --at X,Y --expect RxC` (v2.3)

### Bước R5: Interact (test flow) — THEO LANE
- **LOGIC (Lane 1, ưu tiên khi a11y blind)**: viết `integration_test` từ template → chạy qua runner có timeout:
  ```bash
  ./runtime/scripts/setup-integration-test.sh <project>            # 1 lần
  cp patrol-templates/integration-test-plain.dart.template <project>/integration_test/audit_<screen>_test.dart
  # điền {{PROJECT_PACKAGE}}/{{SCREEN_NAME}}/... → find.text/byKey + expect
  ./runtime/scripts/run-integration-test.sh <project> integration_test/audit_<screen>_test.dart  # auto-flavor + timeout 360s
  ```
  → đọc PASS/FAIL text, KHÔNG Read ảnh cho logic. Tái chạy = regression 0 token.
- **VISUAL / quick tap (Lane 2, a11y blind)**: `tap.sh --pct X Y --verify --shot` (tap theo % đọc từ ảnh + tự chụp downscaled), Read ảnh ở keystate.
- **A11y rich**: `run-flow.sh` maestro YAML (tapOn text + assertVisible) — rẻ, bỏ qua integration_test cho việc nhỏ.

### Bước R5.5: Mỗi thao tác GHI → kiểm server + ghi sổ (v2.2, BẮT BUỘC khi app nối API thật)
UI báo "đã lưu" chưa chứng minh gì. Có lần server đã lưu mà app vẫn báo
`未送信` — nhìn một phía là kết luận sai.
```bash
./runtime/scripts/test-ledger.sh init <project>-<feature>          # đầu phiên
# sau mỗi thao tác ghi trên UI:
./runtime/scripts/test-ledger.sh verify "<mô tả>" "<curl đọc lại>" "<chuỗi phải có>"
./runtime/scripts/test-ledger.sh add "<đã đổi gì>" "<curl trả lại>"   # hoặc --irreversible "<lý do>"
```
Mở màn chi tiết thường cũng là thao tác ghi (`mark-as-read`) — ghi sổ luôn.
Thao tác không trả lại được (gửi cho khách thật, xoá) → dùng bản ghi demo hoặc hỏi
trước. So trước/sau: `./runtime/scripts/pair-shots.py out.png before.png after.png`
(1 ảnh ghép thay vì 2 lần đọc).

### Bước R6: Test edge cases
- **Dữ liệu thật (v2.2)**: đi hết checklist 12 dòng ở `runtime/checks/17-real-data-edges.md` —
  quan hệ lồng nhau, vượt trang, nhảy tới bản ghi chưa tải, số đếm toàn cục vs đang lọc,
  5xx hiện lên UI, HTML thô, đổi dữ liệu từ nơi khác trong lúc màn mở, cả iOS lẫn Android.
  Nhập liệu trên thiết bị có bẫy (idb/adb/maestro không gõ được CJK, bàn phím Android
  không đóng, popup stylus) — bảng D cùng file.
- Deep link invalid: `./runtime/scripts/deep-link.sh "itg://invalid"`
- Push notification: `./runtime/scripts/push-notification.sh <bundle> <payload>`
- Low battery: `./runtime/scripts/status-bar.sh low-battery`

### Bước R7: Capture exceptions
```bash
./runtime/scripts/stream-logs.sh --seconds 30 --bundle <bundle> --audit   # --audit: triage non-2xx + exception
```
Em parse log → map về source file:line.

### Bước R7.5: API contract audit (v1.6)
Nếu màn gọi REST (load / submit / toggle) → verify field code KHỚP field API thật trả:
```bash
# 1 environment: --expect = field code ĐỌC (lấy từ store/model, vd grep data['...'])
./runtime/scripts/api-contract-audit.sh /tmp/<flavor>.log --expect "f1,f2,..."
# Nghi deploy lệch dev↔staging: cùng thao tác, 2 log, diff field-set
./runtime/scripts/flavor-parity.sh /tmp/dev.log /tmp/stg.log --labels dev,staging
```
Bắt class bug `flutter analyze` sạch vẫn lọt: **silent null** (field code đọc mà BE không trả → default im lặng) + **cross-env drift**. Chi tiết: `runtime/checks/14-api-contract-drift.md`.

### Bước R8: Report combined
Aggregate static + runtime findings → markdown report với screenshots inline.

### Bước R8.5: PERSIST — biến audit thành suite (v2.0, BẮT BUỘC)
Mọi case vừa chạy tay ở R5 mà **có kết luận rõ ràng** → ghi thành case trong
`suite/<project>/<Screen>.yaml` (copy `suite/_template.yaml`):
```bash
# lần đầu: ghi baseline cho case visual (SAU KHI đã xem ảnh và thấy UI đúng)
./runtime/scripts/run-suite.sh <project>/<Screen> --update-baseline
# lần sau (mỗi khi sửa code màn này): 1 lệnh, ~0 token ảnh
./runtime/scripts/run-suite.sh <project>/<Screen>
```
Quy tắc chọn lane khi persist: logic/validation/BR → `logic` (assert, rẻ nhất);
fidelity Figma / layout / empty-error state → `visual`; smoke nav & deep link → `flow`.
Report cuối PHẢI ghi rõ: *đã lưu N case vào suite, M baseline mới* — hoặc lý do không lưu được.

### Bước R9: Dọn dữ liệu thật (v2.2, BẮT BUỘC nếu có sổ)
```bash
./runtime/scripts/test-ledger.sh revert     # trả lại ngược thứ tự + in khối báo cáo
```
Dán khối đó vào report. Dòng `không trả lại được` / `trả lại hỏng` phải nói với
anh bằng lời, không để chìm trong bảng.

---

## Quy trình audit (7 bước STATIC)

```
STEP 1: BOOTSTRAP
  • Detect project: walk up tới root, tìm .flutter-audit.yaml hoặc pubspec.yaml
  • Load projects/<project>.yaml (override defaults)
  • Load core/rules.yaml (universal rules)
  • Load memory/per-project/<project>/screens/<screen>.yaml (quirks per-screen)
  • Load memory/false-positives.yaml (FP database)

STEP 2: PRE-FLIGHT
  • Read file đích + widget con (related files)
  • Detect notifier/repository/service liên quan
  • Nếu có Figma URL → call mcp__plugin_figma_figma__get_design_context

STEP 3: CHECK EXECUTION (parallel khi có thể)
  Active checks (priority order):
    1. core/checks/02-tokens-compliance.md
    2. core/checks/03-architecture.md
    3. core/checks/04-icons-compliance.md
    4. core/checks/01-figma-fidelity.md (nếu có Figma URL)
    5. core/checks/05-i18n-check.md
    6. core/checks/06-states-coverage.md

STEP 4: ANTI-FP FILTERING (4 gates — BẮT BUỘC chạy hết)
  Mỗi issue candidate PHẢI qua 4 gates:
  
  Gate 1 — FP Database:
    Query memory/false-positives.yaml
    Match rule_id + pattern_signature → SUPPRESS, log "suppressed-by-fp-db"
  
  Gate 2 — Screen Quirks:
    Query memory/per-project/<p>/screens/<s>.yaml → quirks[]
    Match rule_id + line trong line_range → SUPPRESS
  
  Gate 3 — Project Exceptions:
    Query projects/<project>.yaml → rules[rule_id].exceptions
    Match → DOWNGRADE severity (ERROR → INFO)
  
  Gate 4 — Confidence Score:
    Compute confidence = ast_match_score * 0.7 + context_match_score * 0.3
    ≥0.9 → keep severity
    0.6-0.9 → WARN
    <0.6 → INFO (need human review)

STEP 5: GENERATE REPORT
  Format: reports/<YYYY-MM-DD>/<project>/<screen>.md
  Sections: MUST FIX / SHOULD FIX / PASSED / SUPPRESSED / TREND / WATCH LIST
  Compute score: 100 - (ERROR*10 + WARN*3 + INFO*1)

STEP 6: UPDATE MEMORY
  • Append audit entry to memory/per-project/<p>/screens/<s>.yaml > history[]
  • Compare with previous score → log bugs_fixed / regressions
  • Update memory/per-project/<p>/screens/_index.yaml

STEP 7: PROMPT FOR FEEDBACK
  Hiển thị report + dòng cuối:
  "Anh có feedback nào không? Reply để skill học:
   - 'FP: <rule_id> ở <file>:<line> — <reason>'
   - 'Bug pattern mới: <description>'
   - 'Quirk: <screen> skip <rule_id> vì <reason>'"
  
  Nếu anh reply → parse qua prompts/feedback-parser.md → update memory → propose commit
```

## Anti-False-Positive — RULE CỨNG

**TRƯỚC KHI flag bất kỳ issue nào**:

1. ĐỌC memory/false-positives.yaml — nếu match pattern → SUPPRESS, KHÔNG flag
2. ĐỌC screen quirks — nếu line trong range exception → SUPPRESS
3. ĐỌC project config — nếu rule có exception cho project này → DOWNGRADE
4. TÍNH confidence — nếu <0.6 → INFO, không ERROR

**Mọi flag phải có evidence**:
- File + line cụ thể
- Code snippet trích từ file
- Proposed fix
- Confidence score [0.0-1.0]

KHÔNG được output kết luận chung chung kiểu "looks good overall". CHỈ assertion + evidence.

## Multi-Project Context — RULE CỨNG

KHÔNG apply rule mặc định cứng nhắc. PHẢI:

1. Detect project trước
2. Load `projects/<project>.yaml`
3. Apply override rules per project
4. Nếu chưa có config project → tạo từ `projects/_template.yaml` và CONFIRM với anh

## Self-Learning — RULE CỨNG

Sau MỖI audit:
1. Parse anh's feedback (nếu có)
2. Update memory/false-positives.yaml hoặc memory/new-patterns.yaml
3. Show diff propose commit
4. Sau khi anh OK → commit + bump CHANGELOG

Pattern lifecycle: DETECTED → PROPOSED → TESTING (14 ngày) → VALIDATED → ACTIVE → DEPRECATED.
**Manual approve** từ anh tại mọi state transition. KHÔNG auto-promote.

## Output Format

Report markdown — xem `prompts/audit-screen.md` cho format chuẩn.

## Files cần đọc khi audit

1. `core/rules.yaml` — universal rules
2. `core/severity-matrix.yaml` — severity per rule_id
3. `core/confidence-thresholds.yaml` — FP avoidance settings
4. `projects/<project>.yaml` — project override
5. `memory/false-positives.yaml` — FP database
6. `memory/per-project/<project>/screens/<screen>.yaml` — per-screen context
7. `core/checks/*.md` — actual check logic
8. `suite/<project>/<screen>.yaml` — regression case đã lưu (chạy TRƯỚC khi audit tay)
9. `runtime/checks/15-visual-regression.md` — luật baseline/threshold/DRIFT
10. `runtime/checks/16-api-spec-reality.md` — probe spec vs server (task ghép API)
11. `runtime/checks/17-real-data-edges.md` — checklist dữ liệu thật + kiểm server + sổ + bẫy nhập liệu
12. `runtime/checks/18-widget-test-patterns.md` — kỹ thuật + bẫy widget test (đọc trước khi viết test)
13. `runtime/checks/19-device-session.md` — kỷ luật máy ảo, deep link 4 ca, giới hạn simulator (đọc trước khi chạm máy)

## STEP CUỐI — DONE GATE (trước khi nói "xong" / đổi Redmine Fix done)

```bash
~/.claude/skills/flutter-auto-test/scripts/done-gate.sh --fix-string "<chuỗi đặc trưng của fix>"
```
Check 5 thứ, exit≠0 = CHƯA được báo xong:
1. Working tree sạch (code còn local = QA không bao giờ thấy).
2. HEAD đã nằm trong `origin/<branch>` (QA build từ REMOTE).
3. Chuỗi đặc trưng của fix có trong ref remote nào đó.
4. Không còn dấu vết test tạm: `TEMP VERIFY` trong lib/, entry-point probe, `Generated.xcconfig`
   trỏ file đã xoá (gitignored → `git status` sạch mà build vẫn chết), hook `.off` chưa restore,
   `temp-hack.sh` chưa restore.
5. Mobile không có CI → APK/IPA phải build SAU commit cuối, không thì QA test bản cũ.

**Đã sai 2 lần vì bỏ qua gate này**: status đổi Fix done trong khi
code còn ở working tree → QA test bản cũ → NG oan → mất thêm 1 vòng.

## CẤM

- KHÔNG output "looks correct" / "all good" / "no issues found" without listing what was checked
- KHÔNG flag issue mà không qua 4 gates anti-FP
- KHÔNG modify file của project user — chỉ READ và report
- KHÔNG auto-promote pattern khi anh chưa approve
- KHÔNG ignore memory — phải đọc TRƯỚC khi audit
- KHÔNG kết luận Figma-fidelity / lỗi UI khi có device booted mà CHƯA screenshot màn thật (vi phạm STEP 0)
- KHÔNG bắt user tự chụp màn / tự bấm khi sim đang booted — tự `screenshot.sh` / `tap.sh`
- KHÔNG kết thúc audit runtime mà không persist case vào `suite/` (R8.5) — audit không lặp lại được là audit dùng 1 lần
- KHÔNG chạy `--update-baseline` khi chưa Read ảnh diff và xác nhận UI mới đúng — update mù = xoá bằng chứng regression
- KHÔNG nới `threshold` để cho case xanh — vùng động thì `ignore:`, layout gãy thì sửa app
- KHÔNG báo "xong"/"fixdone" khi `scripts/done-gate.sh` chưa exit 0
- KHÔNG chạm vào máy ảo khi `device-guard.sh` exit 3; KHÔNG kill tiến trình hay tắt máy của phiên khác
- KHÔNG sửa tạm code app ngoài `temp-hack.sh begin/restore` — người dùng build từ cùng working tree
- KHÔNG gọi test là "canh được bug" khi chưa thấy nó đỏ
- KHÔNG code luật nghiệp vụ chỉ có trong expect của tool sinh test mà không có trong spec/thiết kế — hỏi trước
- KHÔNG coi `flutter analyze` sạch là bằng chứng cho tầng mà nó không nhìn thấy (native / render / network / design)
