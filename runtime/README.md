# Runtime Audit Layer

Skill thao tác **trực tiếp** trên iOS Simulator / Android Emulator anh đang mở. 3 mode tap widget:

| Mode | Tap by | Setup | Native dialog? |
|---|---|---|---|
| 🥉 **Coordinate** (Maestro % position) | x,y % | 1 install | ❌ |
| 🥈 **Widget** (integration_test plain) | Widget key/text/type | Add pubspec dep | ❌ |
| 🥇 **Native + Widget** (Patrol full) | Widget + native | Native iOS/Android config | ✅ |

## Capabilities

| Capability | Tool | Install? |
|---|---|---|
| Screenshot | `xcrun simctl` / `adb` | ❌ Built-in |
| Launch / terminate app | `xcrun simctl launch` | ❌ |
| Deep link test | `xcrun simctl openurl` | ❌ |
| Push notification fake | `xcrun simctl push` | ❌ |
| Stream logs / exceptions | `log stream` / `logcat` | ❌ |
| Status bar override | `xcrun simctl status_bar` | ❌ |
| Record video | `xcrun simctl io recordVideo` | ❌ |
| **Tap by coordinate** | **Maestro** | ✅ 1 command |
| **UI hierarchy dump** | **Maestro** | ✅ |
| **Tap by widget key/text** | **integration_test** | ✅ pubspec dep |
| **Tap native dialogs** | **Patrol** | ✅ native config |
| **Visual compare với Figma** | Vision + Figma MCP | ❌ |

## Install

```bash
# Maestro (1 lần — coordinate tap)
curl -Ls "https://get.maestro.mobile.dev" | bash
source ~/.zshrc

# patrol_cli (1 lần — widget tap qua Patrol)
dart pub global activate patrol_cli
export PATH="$PATH:$HOME/.pub-cache/bin"

# integration_test cần add vào pubspec.yaml CỦA PROJECT TARGET (KHÔNG global)
```

iOS Simulator dùng `xcrun simctl` (đã có trong Xcode). Android dùng `adb` (có trong Android SDK).

## Scripts (all in `scripts/`)

| Script | Purpose |
|---|---|
| `device-list.sh` | List booted devices (iOS + Android) |
| `screenshot.sh` | Capture screen state |
| `launch-app.sh <bundle>` | Cold/warm launch app |
| `hierarchy.sh` | Dump UI accessibility tree |
| `tap.sh <text\|--id\|--xy>` | Tap element via Maestro |
| `type-text.sh <text>` | Type into focused field |
| `deep-link.sh <url>` | Open URL scheme |
| `push-notification.sh <bundle> <payload>` | Fake APNs payload |
| `stream-logs.sh --seconds N` | Capture Flutter logs |
| `status-bar.sh apple\|low-battery\|bad-signal\|clear` | Override status bar |
| `record-video.sh --seconds N` | Record screen |
| `run-flow.sh <flow.yaml>` | Run Maestro flow + screenshot |
| `setup-integration-test.sh <project>` | Setup integration_test in target project |
| `run-integration-test.sh <project> <test> --flavor <f>` | Run widget-level test on sim |

## Templates (`patrol-templates/`)

| Template | Use case |
|---|---|
| `integration-test-plain.dart.template` | Widget tap, SAFE (no native config) |
| `audit-screen.dart.template` | Patrol full (native + widget) |
| `test_driver.dart.template` | Driver entrypoint cho integration_test |

Xem [`patrol-templates/README.md`](patrol-templates/README.md) cho hướng dẫn chi tiết.

## Maestro Flows (`maestro-flows/`)

Template + ready-to-use:
- `_template.yaml` — pattern chuẩn
- `states-coverage-check.yaml` — navigate qua loading/error/empty/success
- `visual-regression-baseline.yaml` — screenshot mọi screen for baseline
- `deep-link-validation.yaml` — test URL routing edge cases

## Runtime Checks (`checks/`)

Khác static checks: chạy trên app THẬT, không đọc code.

| Check | Purpose |
|---|---|
| `09-visual-figma-drift.md` | Screenshot vs Figma diff (vision-based) |
| `10-runtime-exceptions.md` | Parse log → catch RenderFlex overflow, setState after dispose, PlatformException |
| `11-states-coverage-runtime.md` | Trigger thật loading/error/empty state, verify render |
| `12-deep-link-validation.md` | Test URL routing không crash |

## Prompts (`prompts/`)

LLM behavior cho runtime tasks:
- `visual-compare.md` — compare screenshot vs Figma spec
- `log-analyzer.md` — parse Flutter log → map về source line
- `maestro-flow-generator.md` — generate YAML từ goal description

## CI Templates (`ci-templates/`)

- `github-actions-audit.yml.template` — GitHub Actions workflow with 3 jobs:
  - Static audit (every PR)
  - Runtime audit iOS Simulator (post-static)
  - Firebase Test Lab real device matrix (PR only)

## Artifacts

Run output (gitignored, local only):
```
~/.flutter-auto-test/artifacts/<YYYY-MM-DD>/
├── screenshot-XXXXXX.png
├── hierarchy-XXXXXX.json
├── logs-XXXXXX.txt
├── flow-states-coverage-XXXXXX/
│   ├── 01-cold-launch-loading.png
│   ├── 02-loaded-state.png
│   └── ...
└── video-XXXXXX.mp4
```

## Workflow End-to-End

### Mode 🥉 — Coordinate (Maestro only, no project change)

```bash
# 1. Pre-flight
./runtime/scripts/device-list.sh

# 2. Clean baseline
./runtime/scripts/status-bar.sh apple

# 3. Cold launch
./runtime/scripts/launch-app.sh com.wssv.itg.dev --cold
sleep 3

# 4. Capture initial state
SS=$(./runtime/scripts/screenshot.sh --label "initial")

# 5. Em vision analyze → compute coordinate
# 6. Tap by %
./runtime/scripts/tap.sh --xy 16 18    # x=16%, y=18% (Maestro internal)

# 7. Verify
./runtime/scripts/screenshot.sh --label "after-tap"
```

### Mode 🥈 — Widget tap (integration_test plain)

```bash
# 1. Setup project (1 lần per project)
./runtime/scripts/setup-integration-test.sh /Volumes/hai/itg-mobile

# 2. Write test file (copy from template)
cp runtime/patrol-templates/integration-test-plain.dart.template \
   /Volumes/hai/itg-mobile/integration_test/audit_login_test.dart
# → Edit placeholders: {{PROJECT_PACKAGE}}, {{SCREEN_NAME}}

# 3. Run
./runtime/scripts/run-integration-test.sh \
   /Volumes/hai/itg-mobile \
   integration_test/audit_login_test.dart \
   --flavor staging
```

### Mode 🥇 — Patrol full (native + widget)

```bash
# 1. Add Patrol native config (xem patrol-templates/README.md)
# 2. patrol test --target integration_test/audit_login_test.dart
```

## Em (Claude) flow

Khi anh gõ `/flutter-auto-test --runtime <screen>`:
1. Em chạy `device-list.sh` → confirm có sim booted
2. Em chạy `screenshot.sh` → có ảnh state hiện tại
3. Em đọc ảnh bằng vision → phân tích UI
4. Nếu có Figma URL → call MCP get_design_context → diff
5. Em quyết định mode:
   - Quick check → Mode 🥉 coordinate
   - Deep audit → Mode 🥈 integration_test
   - Native testing (permission) → Mode 🥇 Patrol
6. Em generate test file/Maestro flow → save
7. Em chạy → capture states
8. Em parse logs → tìm exception
9. Em aggregate report markdown với screenshots inline

## Limitations

- ❌ Network simulation (slow/offline) cần Network Link Conditioner setup tay
- ❌ Real device cần USB connection + Developer Mode
- ❌ Android push notification cần Firebase CLI (không có simctl tương đương)
- ❌ Em ước lượng pixel ~5% error (vision-based, not exact)
- ❌ Animation state khó capture đúng moment
- ❌ Maestro KHÔNG đọc Flutter widget tree (Flutter Skia bypass iOS a11y) — phải dùng coordinate or integration_test
