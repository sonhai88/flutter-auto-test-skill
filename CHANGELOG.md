# Changelog

## [2.0.0] - 2026-09-04

### Added — REGRESSION SUITE: audit hôm nay = test ngày mai 🔁

Lỗ hổng gốc của v1.x: **audit là hành vi dùng-một-lần**. Session sinh ra 10 case, chứng minh xong, đóng terminal → mất sạch. Lần sau muốn biết "màn này có regress không" phải chạy lại toàn bộ bằng mắt: đắt, không deterministic, và không ai trả lời được câu *"cái gãy này là mới hay từng đúng rồi hỏng?"*.

v2.0 thêm tầng **persist + replay**, đóng vòng lặp cho cả 2 lane có sẵn.

**Suite** (`suite/<project>/<Screen>.yaml`) — case ở dạng YAML người và agent cùng đọc, 3 lane:
- `logic` → chạy `integration_test` (assert programmatic, 0 token ảnh)
- `visual` → screenshot vs **pixel baseline**
- `flow` → maestro yaml có sẵn

Từ vựng step **whitelist** (`launch`/`launch_cold`/`deep_link`/`tap_pct`/`tap_text`/`tap_id`/`type`/`wait`/`back`/`swipe`/`status_bar`) — file suite KHÔNG chạy được shell tuỳ ý.

**New scripts** (`runtime/scripts/`):
- `image-diff.py` — pixel diff bằng PIL+numpy (không cần ImageMagick). Trả JSON: `diff_pct`, `changed_pixels`, **bounding box từng vùng đổi** (clustering BFS trên lưới 16px), ảnh diff overlay đỏ. `--tolerance` bỏ nhiễu anti-alias, `--ignore X,Y,W,H` (nhận `%`) + `--ignore-status-bar` mask vùng động. Exit 0 PASS / 3 DRIFT / 2 error.
- `image-diff.sh` — wrapper 1 phát cho diff thủ công.
- `_suite_runner.py` + `run-suite.sh` — replay suite, in bảng PASS/FAIL, ghi run record vào `memory/per-project/<p>/suite-runs.jsonl`, và **so với lần chạy trước** → `🆕 REGRESSION: <ids>` / `💚 fixed since last run`. Cờ: `--only`, `--lane`, `--update-baseline`, `--dry-run`, `--json`. Exit 0 xanh / 3 fail / 4 thiếu baseline.
- `baseline.sh` — `list` / `show` / `accept` / `orphans`. Mỗi baseline kèm `.meta.json` (device, width, ngày, case) — diff giữa 2 device là nhiễu, runner cảnh báo `candidate resized`.

**Chống flaky — `stabilize` (mặc định bật)**: chụp tới khi 2 frame liên tiếp trùng nhau. Màn còn animate/loading ra verdict **`UNSTABLE`** kèm gợi ý tăng `settle:` — thay vì báo DRIFT giả rồi làm hỏng lòng tin vào suite.

**Wired vào workflow** (SKILL.md):
- **STEP 0.5 — REGRESSION FIRST**: có suite thì CHẠY TRƯỚC khi audit tay. Case FAIL/DRIFT là ưu tiên #1 của report.
- **Lane P — PERSIST** trong RUNTIME STRATEGY.
- **Bước R8.5 — PERSIST (bắt buộc)**: audit xong phải ghi case + baseline; report phải nói rõ đã lưu bao nhiêu.
- 3 luật CẤM mới: không kết thúc audit mà không persist; không `--update-baseline` khi chưa xem ảnh diff; không nới threshold cho case xanh.

**Docs**: `runtime/checks/15-visual-regression.md` (quy trình 3 câu hỏi khi DRIFT), `suite/README.md`, `suite/_template.yaml`, `suite/itg-mobile/Smoke.yaml` (chạy được ngay).

### Validated
Chạy thật trên iPhone 17 Pro Max booted: baseline ghi → re-run `diff 0.0% PASS`; mở Settings → `DRIFT 36.8%` + đúng 3 vùng + trend `🆕 REGRESSION`; flow không tồn tại → `ERROR` gọn; step lạ (`rm_rf: /`) → chặn ở validation, cả trong `--dry-run`; unit-test `settle_screen`: frame đổi liên tục → `stable=False`, frame tĩnh → `stable=True`, mất device → không nổ.

### Bài học cốt lõi
> Bằng chứng phải RẺ để lặp lại, nếu không nó chỉ tồn tại đúng 1 session. Verdict bằng **số** (pixel %) + **vùng** thay cho phán đoán bằng mắt: model chỉ nhìn ảnh khi đã có lý do nhìn.


## [1.9.0] - 2026-06-10

### Added — STATIC check: font-weight ↔ bundle mismatch (render drift) 🅰️

Bài học itg-mobile 2026-06-10: empty text (`回答情報がありません`, `送信予約はありません`…) khai báo token `bodyMd`/`bodySm` = **w400**. `flutter analyze` SẠCH, weight đúng scale → static cũ pass. NHƯNG font bundle `HiraginoKakuGothicPro` (pubspec) chỉ có **w300/w600** → Flutter snap w400 → **w300 (mảnh hơn)**. Một màn khác pin `fontFamily: 'Hiragino Sans'` (system, có w400 thật) → 2 chỗ cùng "w400" render **2 độ đậm khác nhau**. Drift này analyze không thấy, và runtime cũ bỏ qua vì **empty-state không được trigger**.

**Tại sao skill cũ không bắt:**
1. Static chỉ check weight ∈ scale, KHÔNG cross-check weight có asset trong font bundle.
2. Runtime visual audit không exercise **empty/no-data state** → không có ảnh để pixel-diff.

**Vá:**
- Rule mới `tokens-compliance.fontweight-bundle-mismatch` (severity: warn) trong `core/rules.yaml`.
- Check 2.5 trong `core/checks/02-tokens-compliance.md` — methodology cross-reference pubspec↔code.
- `scripts/check-fontweight-bundle.sh` — parse `fonts:{family→weights}` + theme default `fontFamily`, flag mọi `FontWeight.wNNN` không có asset cho family hiệu lực (bỏ qua style đã pin system font). Chạy trên itg-mobile → bắt đúng toàn bộ w400/w500 snap (cả app chỉ bundle w300/w600).

### Bài học cốt lõi
> "weight đúng scale" ≠ "weight render đúng". Font bundle thiếu asset → Flutter snap weight gần nhất, im lặng. Luôn cross-check `pubspec fonts` với mọi `fontWeight`. Và: **empty-state PHẢI nằm trong state coverage runtime** — bug placeholder chỉ lộ khi không có data.

## [1.8.0] - 2026-06-09

### Redesigned — Runtime testing as 2 LANES + capability probe 🛣️

Tiếp v1.7 (vá token ảnh + tap). v1.8 sửa GỐC: không còn mặc định "tap-toạ-độ + Read ảnh để verify logic" — vì với Flutter a11y-blind đó là đường vừa đắt vừa fragile vừa không assert được.

**Probe-then-route**:
- `probe-capability.sh` (Lane 0, mới) — 1 lần/session in ra: device, **flavor ĐANG CHẠY** (parse `launchctl list` UIKitApplication, không đoán), và **a11y-text? (đếm text node không phải status-bar)**. Ra khuyến nghị lane. Cache vào `memory/per-project/<project>/capability.yaml`.
- SKILL.md "RUNTIME STRATEGY — 2 LANES": **Lane 1 LOGIC = integration_test (in-process, find.text/byKey + expect → 0 token ảnh, deterministic, re-run miễn phí)** là ưu tiên khi a11y blind; **Lane 2 VISUAL = screenshot downscaled chỉ cho Figma fidelity**; quick tap = `tap.sh --pct`.

**De-risk integration_test backbone**:
- `run-integration-test.sh` HARDENED — watchdog timeout (default 360s, hết treo 12 phút như 2026-06-04) + **auto-flavor** từ app đang chạy (khỏi rebuild lệch flavor).
- `patrol-templates/` (trước TRỐNG) — thêm `integration-test-plain.dart.template` (find/tap/expect parametric) + `test_driver.dart.template` (extended driver cho keystate screenshot). setup-integration-test.sh giờ có template thật để copy.

**Capability memory**: `memory/per-project/itg-mobile/capability.yaml` — a11y=blind, flavor=staging-was-running, point=logical(393x852), harness=integration_test+patrol. Session sau khỏi dò lại.

### Bài học cốt lõi
> A11y-blind Flutter: verify LOGIC bằng integration_test (assert programmatic), KHÔNG bằng mắt (Read ảnh). Vision chỉ để đo pixel vs Figma. Mỗi test lưu thành file = regression 0 token.

## [1.7.0] - 2026-06-09

### Optimized — Token-lean runtime + reliable Flutter tap 🪶

Từ session test task 042/044 itg-mobile: cách cũ (tap-element bounds + Read ảnh full-res mỗi micro-step) **tốn token + trượt liên tục** vì Flutter app KHÔNG expose widget text vào iOS a11y tree (hierarchy chỉ thấy status bar) → `tap-element.sh`/`tapOn text` miss → đoán toạ độ point → trượt → chụp lại → lặp.

**Upgraded scripts** (`runtime/scripts/`):
- `screenshot.sh` — MẶC ĐỊNH downscale ảnh xuống `--width` (default 600px) bằng `sips`. Retina iOS shot 1179×2556 (~3M px) → 600px-wide vẫn đọc rõ JP text, rẻ ~4x token. Thêm `--full` (giữ full-res cho Figma pixel-diff) + `--width N`.
- `tap.sh` — thêm `--pct X Y` (tap theo % màn, scale-independent, khỏi tính px/3, hết trượt — maestro `point: X%,Y%`) + `--shot` (tự chụp ảnh downscaled sau tap, gộp tap+screenshot vào 1 Bash call). Xác nhận empirically: maestro bare `point: "350,434"` = **logical points** (393×852 @iPhone15Pro), KHÔNG phải pixels.

**Wired**: SKILL.md — capability v1.7 + bước R3/execute (THỬ tap-element 1 lần → fallback `--pct`; TOKEN DISCIPLINE: Read ảnh ở keystate, batch tap, đừng chụp mỗi micro-step).

### Bài học (cho lần sau)
- Flutter + iOS sim: a11y text thường rỗng → **tap theo `--pct` đọc từ screenshot** là đường đáng tin, không phải text/bounds.
- Ảnh runtime: downscale mặc định. Full-res CHỈ khi cần đo pixel vs Figma.
- App đang chạy có thể là flavor khác đang nghĩ (session này sim chạy **staging** `com.wssv.itg.stg`, process `Runner`) → check `xcrun simctl spawn <udid> launchctl list | grep UIKitApplication` trước khi lọc log/đoán data.

## [1.6.0] - 2026-06-04

### Added — API Contract Drift detection + reliable tap 🔌

Graduate cái session task-044 itg-mobile bắt TAY (code map `auto_read_*` nhưng dev BE trả `auto_confirm_*`) thành check TỰ ĐỘNG.

**New scripts** (`runtime/scripts/`):
- `_api.sh` — shared: parse log API runtime (url/status/body), `data_keys`, `cfg_endpoints` (flavor→endpoint từ config.dart), `bundle_flavor`.
- `api-contract-audit.sh` — bắt 2 class drift: **SILENT NULL** (`--expect` field code đọc mà response không trả → default im lặng) + **WRITE NO-ECHO** (PATCH `field=X` mà X không bao giờ trong response). Exit 3 nếu drift.
- `flavor-parity.sh` — diff data-key 2 log (dev vs staging) → cross-env drift.
- `tap-element.sh` — tap theo bounds THẬT từ hierarchy (text → center, `--right` cho toggle, `--index`, `--dry`). Hết trượt như `tap.sh --xy`.

**Upgraded**:
- `stream-logs.sh --audit` — triage non-2xx + exception classes thay vì grep thô.

**New check**: `runtime/checks/14-api-contract-drift.md`.

**Wired**: SKILL.md (bước R7.5 + capability + trigger keywords), README (showcase v1.6).

### Fixed
- `_api.sh` regex default qua `${VAR:-...}` bị `}` đóng parameter-expansion sớm → corrupt pattern. Đổi sang single-quote + `[ -z ]` guard.

### Validated
Smoke-test trên 2 log THẬT của session: dev → 🔴 SILENT NULL 6 field; staging → ✅ clean; parity → 🔴 DRIFT `auto_confirm_*` vs `auto_read_*` (exit 3).

## [1.5.0] - 2026-06-04

### Fixed — DEVICE-FIRST gate (skill bị né runtime) 🖥️

**Vấn đề thật:** cả 1 session audit feature settings + 3 lần sửa UI, agent chỉ chạy STATIC (đọc code + Figma MCP), để user tự chụp màn gửi — DÙ iPhone 15 Pro đang booted sẵn. Skill có đủ runtime capability nhưng workflow để static làm default → agent né màn thật. `analyze` sạch ≠ render đúng.

**Root cause:** `SKILL.md` § "Khi nào trigger" để **Static-only mode đứng đầu**, trigger ngay với "/flutter-auto-test" / "audit màn X". Runtime là "mode" phải gõ `--runtime`. Không có gate ép nhìn màn khi có device.

**Fix:**
- Thêm **STEP 0 — DEVICE-FIRST GATE** (override mọi mode): luôn `device-list.sh` đầu tiên. Có device booted → runtime BẮT BUỘC (screenshot + Read ảnh + diff Figma), cấm kết luận UI chỉ từ code. Không device → static + cảnh báo "chưa verify runtime".
- Combined mode = DEFAULT khi sim booted (không cần `--full`).
- Thêm 2 luật CẤM: (1) không kết luận Figma-fidelity khi chưa screenshot lúc có device; (2) không bắt user tự chụp/bấm khi sim booted.

## [1.4.0] - 2026-06-01

### Added — Deep Visual Audit (10 design rules) 🎨

Em giờ catch 19+ design issues thay vì chỉ hardcode color. Áp dụng iOS HIG, Material Design, WCAG 2.2 AA standards.

**Visual rules library** (`runtime/rules/visual/`):
- `01-accessibility-contrast.md` — WCAG 4.5:1 / 3:1 thresholds
- `02-touch-target-size.md` — iOS 44pt / Material 48dp
- `03-typography-hierarchy.md` — Same weight + size anti-pattern
- `04-color-semantic-mapping.md` — Random red/green for non-semantic
- `05-ux-flow-anti-patterns.md` — Rate dialog too soon, raw error text
- `06-content-preview.md` — Raw URL, no file icon, mid-word truncate
- `07-time-format-locale.md` — MM/DD ambiguous, no relative time
- `08-state-coverage-visual.md` — Empty/error/loading state quality
- `09-active-state-affordance.md` — Selected item weak signal
- `10-dark-mode-coverage.md` — Hardcode white bg detection

**New check orchestrator**:
- `runtime/checks/13-deep-visual-audit.md` — apply 10 rules on screenshot

**New prompt**:
- `runtime/prompts/figma-fidelity-engine.md` — end-to-end Figma URL → app diff

### Real demo on itg-mobile chat list

Em audit 1 screen catch **19 design issues** (vs 4-5 static audit cũ chỉ catch hardcode):

🔴 CRITICAL (5):
1. iOS rate dialog hiện cold launch trên STAGING build
2. Status badge color KHÔNG semantic (random red/green/yellow/blue)
3. WCAG contrast FAIL (yellow+white 1.7:1, green+white 2.1:1, blue+white 2.4:1)
4. URL preview = raw text "https://stg.lgram.jp/instagram/form-..."
5. Filter chips touch target ~20pt (below iOS 44pt minimum)

🟡 SHOULD FIX (8): typography hierarchy, time format ambiguous,
   active state weak, search bar layout asymmetric, etc.

💡 NICE TO HAVE (6): online status, skeleton loading, empty/error state

✅ DARK MODE CONFIRMED FAIL: iOS đã ở dark mode, app vẫn hardcode white bg

### Report
`reports/2026-06-01/itg-mobile/_deep-visual-audit-chat-list.md`

## [1.3.0] - 2026-06-01

### Added — Widget-level Test (integration_test + Patrol templates) 🎯

Em giờ tap được Flutter widget by KEY/TEXT/TYPE — KHÔNG cần coordinate fragile.

**New templates** (`runtime/patrol-templates/`):
- `integration-test-plain.dart.template` — Mode 🥈 SAFE (no native config)
- `audit-screen.dart.template` — Mode 🥇 Patrol full (native + widget)
- `test_driver.dart.template` — Driver entrypoint
- `README.md` — full setup guide

**New scripts** (`runtime/scripts/`):
- `setup-integration-test.sh` — bootstrap integration_test in target project
- `run-integration-test.sh` — run widget test on simulator

**New CI templates** (`runtime/ci-templates/`):
- `github-actions-audit.yml.template` — 3-job workflow:
  - Static audit (every PR, fast)
  - Runtime audit iOS Simulator (post-static)
  - Firebase Test Lab Android device matrix (PR only)

### Verified end-to-end on itg-mobile

- ✅ patrol_cli 3.8.0 installed globally
- ✅ Added `integration_test` + `patrol: ^3.13.0` to pubspec
- ✅ Created `integration_test/audit_demo_test.dart`
- ✅ Test PASSED: found 41 Text widgets in real production app
- ✅ KHÔNG modify native iOS/Android config — production-safe

### Findings from runtime test
- 🔴 Sensitive info trong `print()`: JWT token + Bearer plain text → propose new rule `code-quality.no-print-with-token`
- 🟡 Bearer token với exp=4932764239 (~2126) — không expire, security concern
- 📡 Multi-API parallel pattern observed

### Demo report
- `reports/2026-06-01/itg-mobile/_integration-test-demo.md`

## [1.2.0] - 2026-05-28

### Added — Runtime Audit Layer 🚀

New `runtime/` folder with full simulator/emulator control:

**Scripts** (`runtime/scripts/`):
- `device-list.sh` — list booted iOS + Android devices
- `screenshot.sh` — capture state with auto-labeled artifacts
- `launch-app.sh` — cold/warm launch
- `hierarchy.sh` — UI tree dump via Maestro
- `tap.sh`, `type-text.sh` — interaction via Maestro
- `deep-link.sh` — URL scheme test
- `push-notification.sh` — fake APNs payload
- `stream-logs.sh` — capture Flutter exceptions (macOS timeout fix)
- `status-bar.sh` — Apple marketing / low-battery / bad-signal / clear
- `record-video.sh` — screen recording
- `run-flow.sh` — execute Maestro YAML with screenshots

**Maestro flows** (`runtime/maestro-flows/`):
- `_template.yaml`
- `states-coverage-check.yaml`
- `visual-regression-baseline.yaml`
- `deep-link-validation.yaml`

**Runtime checks** (`runtime/checks/`):
- `09-visual-figma-drift.md` — screenshot vs Figma diff
- `10-runtime-exceptions.md` — log parse + source map
- `11-states-coverage-runtime.md` — verify loading/error/empty actually render
- `12-deep-link-validation.md` — URL routing crash test

**Prompts** (`runtime/prompts/`):
- `visual-compare.md` — LLM diff screenshot vs Figma
- `log-analyzer.md` — categorize + source-map exceptions
- `maestro-flow-generator.md` — generate YAML from goal

### Real-world findings (demo on itg-mobile)
- 🔴 **Missing CFBundleURLTypes in Info.plist** — runtime-only finding, static checks would NEVER catch
- 🟡 Mix language UI labels detected (VN field in JP UI)
- 🟢 No low-battery UI adaptation

### Dependencies
- Maestro 2.6.0 (install via curl script)
- xcrun simctl (built-in with Xcode)
- adb (Android SDK, optional)

### SKILL.md updates
- Mode flags: `--runtime`, `--full`
- New trigger phrases: "test trên simulator", "screenshot app", "deep link test"
- 8-step runtime workflow added

## [1.0.1] - 2026-05-27

### Added (memory data)
- 4 screen audits (itg-mobile): LoginPage, SplashPage, HomePage, RegisterPage
- FP database first entry: `fp-001` (SystemUiOverlayStyle exempt)
- Screen quirk first entry: HomePage BottomNav L558-668 exempt
- Pattern PROMOTED PROPOSED → TESTING: `pattern-2026-05-27-001` (print debug)
- 2 new patterns still PROPOSED: responsive magic numbers, nested setState chain

### Stats
- 4/4 screens audited contain print() pattern (100% hit rate, 41 instances)
- Avg score itg-mobile: 37.75/100 (baseline, no design system)
- Project itg-mobile config tuned cho legacy stack (Provider + http + Navigator)

## [1.0.0] - 2026-05-27

### Added
- Skeleton repo structure
- SKILL.md với 7-step audit workflow
- 3 core checks: tokens-compliance, architecture, icons-compliance
- Multi-project config layered (core → project → screen)
- 4-gate anti-FP filtering pipeline
- FP database schema (memory/false-positives.yaml)
- Pattern lifecycle (PROPOSED → TESTING → ACTIVE → DEPRECATED)
- Feedback parser prompt
- Install script + Obsidian sync script
- Project template (`projects/_template.yaml`)

### Planned (1.1.0)
- Figma fidelity check (cần test Figma MCP)
- i18n check
- States coverage check
- Git history mining cron
- GitHub Action CI integration

### Planned (1.2.0)
- Spec compliance check (cần spec format chuẩn)
- API contract check (cần OpenAPI spec)
