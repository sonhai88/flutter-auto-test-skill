<div align="center">

# 🔍 flutter-auto-test-skill

### `flutter analyze` báo sạch. App vẫn hỏng. Skill này tìm ra chỗ hỏng.

Một skill cho Claude Code, test app Flutter theo cách một tester làm:<br>
mở máy ảo, bấm thử, đọc log, đo từng khối so với Figma, rồi chỉ ra dòng code gây lỗi.

[![Version](https://img.shields.io/badge/version-2.3.0-blue.svg)](./CHANGELOG.md)
[![Flutter](https://img.shields.io/badge/Flutter-3.0+-02569B?logo=flutter)](https://flutter.dev)
[![Claude Code](https://img.shields.io/badge/Claude%20Code-skill-D97757?logo=anthropic)](https://docs.anthropic.com/en/docs/claude-code/skills)
[![License](https://img.shields.io/badge/license-MIT-green.svg)](#license)
[![Self-improving](https://img.shields.io/badge/self--improving-yes-success)](#-self-improvement-loop)

🌐 **[Tiếng Việt](./README.md)** · [English](./README.en.md)

</div>

---

## Nó bắt được gì mà `analyze` không thấy

- **Trường API trả về không như code tưởng.** Màn hiện 0đ hoặc trống trơn, không một dòng lỗi.
- **Giao diện lệch thiết kế.** Ô tìm cao 41.7pt thay vì 38: nhìn ảnh thì giống, đo mới ra.
- **Lỗi chỉ có lúc chạy.** Tràn chữ ở máy hẹp, deep link chết khi app đang tắt, màn nháy đen một phần tư giây.
- **Thứ hôm qua còn đúng.** Mỗi lần kiểm được lưu thành suite, lần sau chạy lại bằng một lệnh và báo đúng chỗ vừa gãy.

## Vì sao tin được kết quả

Test xanh chưa chắc là đúng, nên skill tự nghi ngờ chính nó:

- Bỏ bản fix ra, test **phải đỏ**. Vẫn xanh thì test đó không canh được gì.
- Bấm xong mà màn hình không đổi thì tính là **hỏng**, không phải "đã bấm".
- Sai máy ảo hoặc sai app thì **dừng**, trước khi chạm vào bất cứ thứ gì.
- Code còn nằm ở máy, chưa push thì **chưa được báo xong**.

Anh bảo "chỗ này không phải lỗi" một lần, nó ghi lại và lần sau không báo nữa.

**Nó không thay được tester.** Cảm nhận khi dùng, thử lung tung để tìm lỗi lạ, và quyết định có phát hành hay không vẫn là việc của người.

→ [Cài và chạy thử](#-quick-start)

---

## 💡 Tại sao có skill này

Mọi team Flutter sớm muộn cũng gặp QA cliff giống nhau:

```
Sprint 1:  3 màn hình, 1 tester, check tay vẫn ổn
Sprint 8:  40 màn hình, 1 tester, regression mỗi release
Sprint 12: 80 màn hình, thuê thêm 2 tester? hay automate?
```

Skill AI code review hiện có hay fail vì 1 trong 3 lý do:

| 🚫 Vấn đề | Chuyện gì xảy ra |
|---|---|
| **False positive lặp lại** | Session 1 báo `missing-loading`, anh correct: "đã có AsyncValue.when". Session 2 báo lại. Session 3 anh tắt skill. |
| **Không nhớ context project** | itg-mobile cho phép `Color.fromARGB` cho gradient, lsite-mobile cấm. Rule chung = noise = bị ignore. |
| **Không tích lũy pattern** | Tuần 1 anh tìm ra bug X. Tuần 3 dev khác viết lại bug X. Skill không học. |

**Skill này fix cả 3 ngay từ design.**

---

## 📋 Tester làm gì thật sự — 26 việc bóc tách

Trước khi build skill, em bóc tách workload tester mobile thành **26 đầu việc cụ thể**. Mỗi việc đánh giá mức AI thay được + công cụ cần.

> **Ước lượng của tác giả, chưa đo**: AI thay được **~70% workload tổng**, KHÔNG phải 100%. 30% còn lại = exploratory + sign-off + compliance + real device quirks → vẫn cần người.

### 🧠 Knowledge & Documentation (việc 1-4)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 1 | Đọc spec / requirement, hiểu feature | ✅ 100% | LLM |
| 2 | Viết test case từ spec (Excel/TestRail) | ✅ 90% | LLM |
| 3 | Verify UI khớp Figma | ✅ 95% | LLM + Figma MCP |
| 4 | Check spec compliance (feature có làm đủ không) | ✅ 80% | LLM + spec markdown |

### 🏗️ Code Quality & Architecture (việc 5)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 5 | Architecture / code quality review | ✅ 90% | LLM + grep + codegraph |

### 🤖 Functional Testing (việc 6-7)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 6 | Chạy test case trên app build | ⚠️ 70% | Patrol / Maestro |
| 7 | Regression test trước release | ⚠️ 60% | E2E suite + golden |

### 📱 Platform & Device (việc 8)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 8 | Cross-device test (iPhone SE, tablet, Android cũ) | ⚠️ 80% | Firebase Test Lab / BrowserStack |

### 🎨 Visual Regression (việc 9)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 9 | Visual regression (1 button lệch 2px) | ✅ 95% | **Có sẵn từ v2.0** — `image-diff.py` + pixel baseline |

**v2.0 — regression suite**: case audit sinh ra không còn chết theo session. Lưu vào
`suite/<project>/<Screen>.yaml`, chạy lại 1 lệnh:

```bash
runtime/scripts/run-suite.sh itg-mobile            # replay toàn bộ, ~0 token ảnh
runtime/scripts/run-suite.sh itg-mobile --only UI-01 --update-baseline
```

```
✅ LG-01    logic   PASS    Bật 自動確認 → nút Lưu enable
🔴 UI-02    visual  DRIFT   Empty state
      diff 4.312% (allow ≤1.0%)
        ▸ region 600×112 @ (0,384) — 3.9% of frame
        → xem: ~/.flutter-auto-test/artifacts/…-diff.png
**UserInfoTab**: ✅PASS 4  🔴DRIFT 1   🆕 REGRESSION: UI-02
```

Verdict bằng **số + vùng**, không phải cảm giác: model chỉ mở ảnh khi có DRIFT.
Màn còn animate ra `UNSTABLE` thay vì DRIFT giả. Trend so với lần chạy trước lấy từ
`memory/per-project/<p>/suite-runs.jsonl`. Luật baseline: `runtime/checks/15-visual-regression.md`.

### 🔬 Edge Cases & Exploratory (việc 10-11)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 10 | Edge case: mất mạng, logout giữa flow, low memory | ⚠️ 50% | Chaos testing setup |
| 11 | Exploratory test — "thử cái lạ xem app vỡ không" | ❌ 20% | Human creativity |

### 📝 Reporting (việc 12)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 12 | Bug report (Jira/Trello) với reproduce steps | ✅ 95% | LLM + screenshot |

### ✋ Human-Only Responsibility (việc 13)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 13 | Sign-off release (chịu trách nhiệm) | ❌ 0% | Pháp lý / tổ chức |

---

### 🆕 Mở rộng — 13 việc bổ sung mà tester thật phải làm

Bảng cơ bản trên cover workflow chung. Nhưng release-ready mobile app còn cần 13 trục nữa — đa số bị bỏ sót trong audit truyền thống:

### ⚡ Performance (việc 14)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 14 | Performance test (60fps scroll, startup time, memory) | ⚠️ 70% | Flutter DevTools + Firebase Performance + timeline export |

### ♿ Accessibility (việc 15)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 15 | A11y audit (screen reader, contrast 4.5:1, touch target 48dp) | ✅ 80% | Skill [`accessibility-audit`](https://github.com/sonhai88/haiclaudeskill) |

### 🔐 Security (việc 16)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 16 | Security audit (secure storage, cert pinning, PII leak) | ⚠️ 60% | Skill [`vibe-scan`](https://github.com/sonhai88/haiclaudeskill) + static analysis |

### 🌍 Localization (việc 17)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 17 | Localization (RTL, text overflow ngôn ngữ khác, date format per locale) | ⚠️ 70% | LLM + i18n check + multi-locale screenshot |

### 🧭 Navigation & Deep Links (việc 18)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 18 | Deep link + navigation flow testing | ⚠️ 60% | Patrol E2E + Universal Links / App Links config |

### 🔔 Push Notifications (việc 19)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 19 | Push notification testing (foreground/background/killed state) | ❌ 30% | **Cần device thật** + Firebase Cloud Messaging |

### 📡 Network Resilience (việc 20)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 20 | Offline mode + network resilience (mất sóng giữa request) | ⚠️ 50% | Chaos testing + Dio interceptor mock |

### 🔄 Migration & Upgrade (việc 21)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 21 | App update / version migration (v1.0 → v2.0 data migration) | ❌ 30% | **Cần build prev version thật** + manual install upgrade |

### 💳 Payment / IAP (việc 22)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 22 | Payment / In-App Purchase flow (Stripe, Apple Pay, Google Pay) | ❌ 10% | **Sandbox account thủ công** + StoreKit testing |

### ⚖️ Compliance Regulatory (việc 23)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 23 | Compliance (GDPR consent, ATT iOS 14.5+, COPPA child safety) | ❌ 5% | **Luật sư** + risk assessment + DPA review |

### 📊 Analytics Tracking (việc 24)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 24 | Analytics event tracking verification (Mixpanel/Firebase Analytics) | ⚠️ 60% | Event schema check + debug view |

### 💥 Crash & ANR Monitoring (việc 25)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 25 | Crash / ANR monitoring & symbolication | ⚠️ 50% | Crashlytics integration + dSYM upload |

### 👋 Onboarding Flow (việc 26)

| # | Việc | AI thay được? | Cần gì |
|---|---|---|---|
| 26 | Onboarding flow regression (first-time user journey) | ✅ 70% | Patrol E2E + reset app state |

---

### 📊 Tổng kết — Roadmap thay tester

| Phân loại | Số việc | Avg AI thay được | Action plan |
|---|---|---|---|
| 🟢 **Skill này (v1.6) đã cover** | 13/26 | ~85% | Static + Runtime + Visual + Figma fidelity + Widget tap + Device-First gate + API contract drift |
| 🟡 **Skill v1.5+ sẽ cover** | 4/26 | ~70% | i18n full, states coverage automated, performance, analytics |
| 🔵 **Cần tool ngoài** (Patrol full, Firebase, Percy) | 6/26 | ~65% | E2E phức tạp, device matrix thật, visual regression baseline |
| 🔴 **Cần human KHÔNG thay được** | 4/26 | ~10% | Sign-off, GDPR compliance, exploratory, IAP sandbox |

→ **Skill flutter-auto-test = bedrock layer**. Cặp với 1-2 tool ngoài (Firebase Test Lab cho device matrix, Patrol cho long E2E) → automate được ~70% workload. 30% còn lại vẫn cần tester thật (nhưng tập trung vào exploratory + sign-off, không phải chạy test case tay).

---

## 🆕 v2.3.0 — Tin được kết quả

| Câu hỏi | Lệnh |
|---|---|
| Có đang chạm đúng máy, đúng app không? | `runtime/scripts/device-guard.sh --project <app> --app "<tên>"` |
| Cú tap có tác dụng thật không? | `runtime/scripts/tap.sh --pct 50 38.5 --verify` → exit 4 nếu màn không đổi |
| Diff này cần chạy test nào? | `scripts/affected-tests.py --repo <app> --run` |
| Test có thật sự canh được bug không? | `scripts/red-green.sh --test … --src …` → bỏ fix ra phải đỏ |
| Có khớp thiết kế không? | `runtime/scripts/measure-box.py full.png --width 390 --at 195,120 --expect 358x38` |
| "Nó nháy một cái" | `runtime/scripts/flash-frames.py rec.mp4 --band 0,0.06` |
| Cần sửa tạm code để thử? | `scripts/temp-hack.sh begin <file>` … `restore` |

Cần thêm: [`idb`](https://fbidb.io) cho iOS (không có thì tự quay về Maestro), `ffmpeg` cho video.

---

## 🆕 v1.2.0 — Runtime Audit Layer

Skill giờ **thao tác được trên iOS Simulator / Android Emulator** anh đang mở. Không chỉ đọc code — em **launch app, screenshot, tap, đọc log, test deep link, push notification, low-battery edge case**.

### Capabilities

| | Tool | Install? |
|---|---|---|
| 📸 Screenshot | `xcrun simctl` / `adb` | ❌ Built-in |
| 🚀 Launch / kill app | `xcrun simctl` | ❌ |
| 🌳 UI hierarchy | Maestro | ✅ 1 command |
| 👆 Tap / Swipe / Type | Maestro | ✅ |
| 🔗 Deep link test | `xcrun simctl openurl` | ❌ |
| 🔔 Push notification fake | `xcrun simctl push` | ❌ |
| 📋 Stream Flutter logs | `log stream` | ❌ |
| 🪫 Status bar override (low battery, bad signal) | `xcrun simctl status_bar` | ❌ |
| 🎥 Record video | `xcrun simctl io recordVideo` | ❌ |
| 🎭 Visual diff vs Figma | Claude vision + Figma MCP | ❌ |

### Setup

```bash
# 1. Install Maestro (1 lần)
curl -Ls "https://get.maestro.mobile.dev" | bash

# 2. Boot simulator
xcrun simctl boot "iPhone 15 Pro"

# 3. Trigger runtime audit
/flutter-auto-test --runtime LoginPage
```

### Quick demo

```bash
cd ~/.claude/skills/flutter-auto-test/runtime/scripts

./device-list.sh                           # confirm sim booted
./status-bar.sh apple                      # clean 9:41 baseline
./launch-app.sh com.your.app --cold
./screenshot.sh --label initial            # capture state
./stream-logs.sh --seconds 30 --bundle com.your.app &
./deep-link.sh "yourapp://feature/123"     # test routing
./push-notification.sh com.your.app '{"aps":{"alert":"Test"}}'
./status-bar.sh low-battery                # edge case
./screenshot.sh --label low-battery
./status-bar.sh clear
```

### Real bug em đã catch trong demo trên itg-mobile

🔴 **Missing `CFBundleURLTypes` in Info.plist** → app KHÔNG handle deep link URL scheme. Static check không bao giờ catch được vì:
- Code Flutter có thể có deep link handler hoàn chỉnh
- Nhưng iOS native config thiếu → OS error khi user click link
- Marketing campaign / push noti routing silent fail

→ Đây là **value proposition** của runtime layer.

Xem [demo report đầy đủ](./reports/2026-05-28/itg-mobile/_runtime-demo.md).

---

## 🆕 v1.4.0 — Deep Visual Audit (10 design rules)

Em CATCH 19+ design issues thay vì chỉ hardcode color. Áp dụng iOS HIG, Material Design, WCAG 2.2 AA.

### 10 visual rules em check

| Rule | Catch |
|---|---|
| 🌈 **Contrast WCAG 2.2 AA** | Text < 4.5:1 contrast → fail accessibility |
| 👆 **Touch target size** | Button < 44pt iOS / 48dp Android → mis-tap |
| 🎯 **Typography hierarchy** | Cùng weight+size cho khác role → no scan-ability |
| 🎨 **Color semantic mapping** | Random red/green cho non-semantic content |
| 🔄 **UX flow anti-patterns** | Rate dialog too soon, raw error text leaked |
| 🔗 **Content preview** | Raw URL, no file icon, mid-word truncate |
| 🕐 **Time format locale** | MM/DD ambiguous, no "yesterday" relative |
| 📊 **State coverage visual** | Empty/error/loading quality |
| ⚡ **Active state affordance** | Selected item weak signal |
| 🌙 **Dark mode coverage** | Hardcode white bg → chói buổi tối |

### Real bugs em catch trên itg-mobile chat list (19 findings)

🔴 **5 CRITICAL**:
- iOS rate dialog hiện ngay cold launch staging
- 3 WCAG contrast FAIL (yellow/green/blue badge + white text)
- Status badge color không semantic (random red=critical? green=success? cho user-defined)
- Filter chips touch target 20pt (below iOS HIG 44pt)
- URL trong message = raw text truncate mid-word

🟡 **8 SHOULD FIX**: typography hierarchy, time format ambiguous, weak active state, async layout, etc.

✅ **Confirmed**: itg-mobile KHÔNG support dark mode (test xcrun simctl appearance dark → app vẫn white)

📄 Xem [audit report đầy đủ](./reports/2026-06-01/itg-mobile/_deep-visual-audit-chat-list.md)

### So với static audit cũ

| Aspect | Static v1.0 | Visual v1.4 |
|---|---|---|
| Hardcode color | ✅ | ✅ |
| WCAG contrast | ❌ | ✅ |
| Touch target HIG | ❌ | ✅ |
| UX flow (rate dialog timing, error text) | ❌ | ✅ |
| Typography hierarchy | ❌ | ✅ |
| Time format locale | ❌ | ✅ |
| Dark mode | ❌ | ✅ |
| URL preview quality | ❌ | ✅ |
| Per screen findings | ~20 hardcode | **+ 15 design issues** |

---

## 🏆 v1.5.0 — Device-First Gate bắt được API contract drift dev↔staging

> **Case study thật — itg-mobile, 2026-06-04.** Loại bug mà đọc code, đọc spec, `flutter analyze` đều bó tay — chỉ runtime trên **đúng flavor** mới phơi ra.

**Bối cảnh.** Wire xong API cho feature「チャット設定」(task 044 — 6 toggle auto-save: GET load + PATCH từng field). `flutter analyze` **sạch tuyệt đối, 0 issue**. api-doc của BE (bản 2026-06-04) mô tả field rõ ràng. Code map đúng từng field theo doc. Theo mọi tiêu chí "tĩnh" → **DONE**.

**Cái bẫy.** Workflow cũ dừng ở đây và báo xong. Nhưng **STEP 0 — Device-First Gate** thấy iPhone 15 Pro đang booted → ép chạy runtime, cấm kết luận chỉ từ code.

**Runtime bắt được gì** — chạy flavor `dev`, mở màn settings, đọc log thật:

```
[ChatSettings][get] OK data={ hide_auto_reply_default:0,
  auto_confirm_all:0, auto_confirm_keyword:0, ... }      ← BE dev trả tên CŨ
```

Code (theo api-doc mới) lại đọc key `auto_read_all_messages`, `hide_auto_reply_in_chat`… → **không khớp → mọi toggle âm thầm về OFF**, và mỗi lần gạt sẽ PATCH một field mà BE dev không hiểu. **Vì sao static + đọc doc cùng miss:** api-doc mô tả BE **staging** (đã đổi tên field), còn BE **dev** vẫn deploy bản cũ. Hai môi trường lệch contract — *không dòng code nào sai, không dòng doc nào sai.*

**Chuyển flavor `staging` → end-to-end xanh:**

```
[get]    OK data={ auto_read_all_messages:0, hide_auto_reply_in_chat:0, … }   ✅ khớp code
[update] auto_read_all_messages value=true → POST .../update 200 → server=1   ✅ PATCH thật
reopen → [get] OK auto_read_all_messages:1 → toggle render ON                 ✅ persistence
toggle OFF → 200 → server=0                                                   ✅ restore sạch
```

**Value proposition.** Đây là **class bug mới** README chưa từng demo — không phải UI drift, không phải native config thiếu, mà **API contract lệch giữa các environment**. `flutter analyze` xanh, code đúng doc, spec đúng — nhưng app gọi sai backend. Chỉ "bật app thật, gọi API thật, đọc log thật, trên đúng flavor" mới thấy.

| Tầng kiểm | Bắt được drift này? |
|---|---|
| `flutter analyze` / dart analyzer | ❌ code hợp lệ 100% |
| Đọc api-doc / spec review | ❌ doc tả staging, không nói dev stale |
| Static audit (hardcode / arch / icons) | ❌ sai layer |
| **Runtime trên đúng flavor (Device-First Gate)** | ✅ **log thật phơi bày ngay** |

→ Bằng chứng đầy đủ: GET/PATCH log + screenshot từng state lưu ở `~/.flutter-auto-test/artifacts/2026-06-04/`. Một lần nữa: **`analyze` sạch ≠ app đúng.**

---

## 🆕 v1.6.0 — API Contract Drift detection (tự động hoá case v1.5)

v1.5 bắt drift bằng tay (em đọc log, soi field). v1.6 **tự động hoá** thành script — chạy 1 lệnh, ra verdict, exit code gác CI được.

| Script mới (`runtime/scripts/`) | Bắt gì |
|---|---|
| `api-contract-audit.sh <log> --expect f1,f2` | field code **ĐỌC** mà API không trả (silent null) + field **PATCH** mà BE không echo (write no-echo) |
| `flavor-parity.sh <devlog> <stglog>` | data-key lệch giữa **dev↔staging** (cross-env drift) |
| `tap-element.sh "<text>" [--right]` | tap theo **bounds thật** từ hierarchy — hết trượt `tap.sh --xy` |
| `stream-logs.sh --audit` | triage **non-2xx + exception** thay vì grep thô |

**Chạy thật trên 2 log của session task-044** (không phải demo dựng):

```
# DEV (BE cũ) — api-contract-audit --expect <field code mới>
🔴 SILENT NULL — code đọc nhưng API KHÔNG trả:
   auto_read_all_messages, …, hide_auto_reply_in_chat
   → deserialise = default (false), UI sai mà KHÔNG lỗi.

# flavor-parity dev ↔ staging
🔴 DRIFT  /api/mobile/chat/settings
   chỉ ở dev:     auto_confirm_all, …, hide_auto_reply_default
   chỉ ở staging: auto_read_all_messages, …, hide_auto_reply_in_chat
exit=3
```

→ Cái em soi log bằng mắt ở v1.5, giờ 1 lệnh ra. Chi tiết: `runtime/checks/14-api-contract-drift.md`.

---

## ✨ Skill catch được gì

### 📄 STATIC layer (code-level, không cần app chạy)

<table>
<tr>
<td width="50%">

### 🎨 Design System Compliance
- Hardcode color → đề xuất design token
- Spacing tùy ý → đề xuất scale `{4, 8, 12, 16, 24...}`
- Font size lệch type scale
- Border radius drift khỏi system

</td>
<td width="50%">

### 🏗️ Architecture Rules
- Riverpod pattern (autoDispose, không setState)
- Dio interceptor có chưa
- GoRouter type-safe + guards
- Repository pattern + Result type
- Không throw cross-layer

</td>
</tr>
<tr>
<td>

### 🧩 Icons Compliance
- Material Icons → flag để thay bằng DS
- Cupertino Icons → flag
- Import `material.dart` không cần thiết

</td>
<td>

### 🌐 i18n Check
- Hardcode chuỗi tiếng Việt/Nhật
- Thiếu key localization
- Fallback không nhất quán

</td>
</tr>
</table>

### 📱 RUNTIME layer (v1.2+ — cần iOS Simulator / Android Emulator booted)

<table>
<tr>
<td width="50%">

### 🎭 Visual Figma Drift
- Screenshot app vs Figma spec
- Vision-based diff per element
- Catch render drift static check miss

</td>
<td width="50%">

### 💥 Runtime Exceptions
- Stream `log stream` qua xcrun
- Parse `RenderFlex overflow`, `setState after dispose`, `PlatformException`
- Map về source file:line

</td>
</tr>
<tr>
<td>

### 🔗 Deep Link Validation
- Test URL routing không crash với invalid params
- Catch missing `CFBundleURLTypes` / `intent-filter`
- Universal Links / App Links config check

</td>
<td>

### 🔔 Push & Edge Cases
- Fake APNs payload — foreground/background/killed
- Status bar override: low-battery, bad-signal
- Cold launch state capture

</td>
</tr>
<tr>
<td>

### 🎯 Widget-Level Tap (v1.3)
- integration_test + Patrol templates
- Tap by Key/Text/Type — KHÔNG fragile coordinate
- CI-friendly (no native config required)

</td>
<td>

### 🎬 States Coverage Runtime
- Trigger thật loading/error/empty
- Screenshot mỗi state → vision verify
- Catch silent fail (skeleton không hiện, error text leak)

</td>
</tr>
</table>

### 🔬 VISUAL layer (v1.4+ — 10 design rules áp iOS HIG + Material + WCAG 2.2 AA)

<table>
<tr>
<td width="50%">

### 🌈 Contrast WCAG 2.2 AA
- Text < 4.5:1, UI < 3:1 → FAIL
- Auto compute từ screenshot pixel

### 👆 Touch Target Size
- Button < 44pt iOS / 48dp Android → mis-tap
- Filter chip, icon button check

### 🎯 Typography Hierarchy
- Cùng weight+size cho khác role → no scan
- Section title bằng body → flag

### 🎨 Color Semantic Mapping
- Random red/green cho non-semantic
- Status badge color inconsistent

### 🔄 UX Flow Anti-Patterns
- Rate dialog too soon
- Raw error text leak ("ECONNREFUSED")

</td>
<td width="50%">

### 🔗 Content Preview
- Raw URL hiển thị
- No file icon, mid-word truncate

### 🕐 Time Format Locale
- MM/DD ambiguous (vs DD/MM)
- Thiếu relative ("yesterday")

### 📊 State Coverage Visual
- Empty state quality (icon + CTA?)
- Error state actionable không

### ⚡ Active State Affordance
- Selected item weak signal
- Tab/filter active state mờ

### 🌙 Dark Mode Coverage
- Hardcode white bg → chói tối
- Test `xcrun simctl appearance dark`

</td>
</tr>
</table>

---

## 🚀 Quick Start

```bash
# 1. Clone
git clone https://github.com/sonhai88/flutter-auto-test-skill.git
cd flutter-auto-test-skill

# 2. Install (tạo symlink ~/.claude/skills/flutter-auto-test/)
./scripts/install.sh

# 3. Restart Claude Code, sau đó trong bất kỳ project Flutter nào:
```

**Static mode** (chỉ đọc code, không cần sim):
```
/flutter-auto-test lib/features/auth/login_screen.dart
```

**Runtime mode** (boot iOS Simulator / Android Emulator trước):
```
/flutter-auto-test --runtime LoginPage
/flutter-auto-test --full LoginPage   # static + runtime + visual diff
```

Hoặc gõ tự nhiên:
> *"audit cho anh màn hình LoginPage"*
> *"test app trên simulator"* → runtime
> *"screenshot app rồi compare Figma"* → visual diff
> *"xem code khớp Figma chưa, URL: figma.com/design/.../?node-id=63-121"*

---

## 🛡️ Cách skill tránh false positive — 4-gate filter

```
                       Phát hiện issue candidate
                                 │
                                 ▼
            ┌──────────────────────────────────────────┐
            │  GATE 1 ─ False-Positive Database        │
            │  memory/false-positives.yaml             │
            │  Match rule_id + pattern signature?      │
            │  ─────────────────────────────────────── │
            │  ✓ match → SUPPRESS (log "fp-001")       │
            └─────────────────┬────────────────────────┘
                              │ không match
                              ▼
            ┌──────────────────────────────────────────┐
            │  GATE 2 ─ Per-Screen Quirks              │
            │  memory/per-project/<p>/screens/<s>.yaml │
            │  Line trong exception range của screen?  │
            │  ─────────────────────────────────────── │
            │  ✓ match → SUPPRESS (có lý do)           │
            └─────────────────┬────────────────────────┘
                              │ không match
                              ▼
            ┌──────────────────────────────────────────┐
            │  GATE 3 ─ Project Exceptions             │
            │  projects/<project>.yaml                 │
            │  Rule có exception cho project này?      │
            │  ─────────────────────────────────────── │
            │  ✓ match → DOWNGRADE (error → warn)      │
            └─────────────────┬────────────────────────┘
                              │
                              ▼
            ┌──────────────────────────────────────────┐
            │  GATE 4 ─ Confidence Score               │
            │  confidence = AST_match × 0.7            │
            │             + context_match × 0.3        │
            │  ─────────────────────────────────────── │
            │  ≥0.9 → giữ severity                     │
            │  0.6-0.9 → downgrade thành WARN          │
            │  <0.6 → hạ xuống INFO (cần review tay)   │
            └─────────────────┬────────────────────────┘
                              │
                              ▼
                  ✅ FLAG với evidence + fix
```

**Mỗi issue được flag PHẢI có**:
- File + line number
- Code snippet (bằng chứng)
- Đề xuất fix
- Confidence score
- Lý do (vì sao rule này apply)

Không có output kiểu "looks correct overall". Không claim mơ hồ. Chỉ evidence.

---

## 🧠 Self-Improvement Loop

Skill **sắc bén hơn sau mỗi audit**. Ba cơ chế:

### 1. Feedback Parser

Sau mỗi report, anh có thể reply tự nhiên:

```
"FP: tokens-compliance.no-hardcode-color ở SplashPage.dart:175 — SystemUiOverlayStyle config"
"Bug pattern mới: dev hay quên dispose TextEditingController"
"Quirk: HomePage line 558-668 skip tokens.no-hardcode-color vì BottomNav legacy"
"OK fix nhé"
```

Skill parse → propose YAML update → bump version → commit memory change.

### 2. Pattern Lifecycle

Bug pattern KHÔNG được human nhập tay — chúng **mined từ git history** của anh và graduate qua các validation stages:

```
┌──────────┐    detect từ git log --grep="fix:"
│ DETECTED │    hoặc anh report tay
└────┬─────┘
     ▼
┌──────────┐    Auto-save vào memory/new-patterns.yaml
│ PROPOSED │    Chờ anh approve
└────┬─────┘
     ▼
┌──────────┐    Active trong MỘT project (testing window)
│ TESTING  │    Track tỷ lệ true/false positive
└────┬─────┘    Cần: ≥3 TP, ≤10% FP rate, ≥14 ngày
     ▼
┌──────────┐    Promote vào core/checks/
│ VALIDATED│    Apply cross TẤT CẢ projects
└────┬─────┘
     ▼
┌──────────┐    Live trong production rule set
│ ACTIVE   │
└────┬─────┘
     ▼
┌──────────┐    Nếu FP rate tăng vọt hoặc rule lỗi thời
│DEPRECATED│
└──────────┘
```

### 3. Multi-Project Config Layering

Cùng 1 rule, project khác nhau, xử lý khác nhau:

```yaml
# core/rules.yaml ─ universal defaults
tokens-compliance.no-hardcode-color:
  severity: error

                ↓ override per project
                
# projects/itg-mobile.yaml ─ legacy stack
tokens-compliance.no-hardcode-color:
  severity: warn        # downgrade — chưa có design system
  exceptions:
    - pattern: Color.fromARGB
      context: gradient_overlay

                ↓ override per screen
                
# memory/per-project/itg-mobile/screens/HomePage.yaml
quirks:
  - rule_id: tokens-compliance.no-hardcode-color
    line_range: [558, 668]
    reason: BottomNav legacy widget, package-locked colors
```

---

## 📊 Ví dụ thực tế

### Static audit ngày 1 — 4 màn hình của 1 app Flutter 170k dòng

| Màn hình | Lines | Score | Hardcode | print() debug |
|---|---|---|---|---|
| SplashPage | 207 | 88/100 | 3 | 11 |
| LoginPage | 309 | 38/100 | 19 | 3 |
| RegisterPage | 501 | 14/100 | 27 | 4 |
| HomePage | 811 | 11/100 | 28 | 23 |
| **Total** | **1,828** | **37.75 trung bình** | **77** | **41** |

- 77 hardcode colors → đề xuất extract `AppColors` (1 ngày work)
- 41 `print()` debug statements → đề xuất migrate logger
- Cross-screen pattern auto-promoted PROPOSED → TESTING (`pattern-2026-05-27-001`)
- 1 false positive identified và add vào global FP database (`fp-001` SystemUiOverlayStyle exempt)

[Full static reports →](./reports/2026-05-27/itg-mobile/)

### Runtime layer — 1 screen, 19 findings (v1.4)

Static audit chat list = 4-5 hardcode color. Runtime + visual audit cùng screen = **19 design issues**:

🔴 **5 CRITICAL**:
- iOS rate dialog hiện ngay cold launch STAGING build (UX flow anti-pattern)
- 3 WCAG contrast FAIL: yellow+white 1.7:1, green+white 2.1:1, blue+white 2.4:1
- Status badge color KHÔNG semantic (random red/green/yellow/blue cho user-defined status)
- URL preview = raw text `"https://stg.lgram.jp/instagram/form-..."` truncate mid-word
- Filter chips touch target ~20pt (below iOS HIG 44pt minimum)

🟡 **8 SHOULD FIX**: typography hierarchy, time format ambiguous, weak active state, search bar layout asymmetric, etc.

✅ **Dark mode confirmed fail**: `xcrun simctl appearance dark` → app vẫn hardcode white bg

[Full deep visual audit →](./reports/2026-06-01/itg-mobile/_deep-visual-audit-chat-list.md)

### Runtime catch bug static KHÔNG bao giờ catch được

🔴 **Missing `CFBundleURLTypes` in Info.plist** trên itg-mobile:
- Code Flutter có deep link handler hoàn chỉnh
- Nhưng iOS native config thiếu URL scheme → OS reject URL khi user click marketing link
- Static check chỉ đọc Dart code, không bao giờ thấy. Runtime test với `xcrun simctl openurl` → catch ngay turn đầu.

→ Đây là **value proposition** của runtime layer.

---

## 📂 Cấu trúc Project

```
flutter-auto-test-skill/
├── SKILL.md                          # Entry point — Claude đọc trước
├── VERSION                           # Semantic version (1.5.0)
├── CHANGELOG.md
│
├── core/                             ┐
│   ├── rules.yaml                    │  STATIC KNOWLEDGE LAYER
│   ├── severity-matrix.yaml          │
│   ├── confidence-thresholds.yaml    │
│   └── checks/                       │
│       ├── 02-tokens-compliance.md   │
│       ├── 03-architecture.md        │
│       └── 04-icons-compliance.md    ┘
│
├── runtime/                          ┐ 🆕 v1.2+ RUNTIME LAYER
│   ├── scripts/                      │  device-list, screenshot, launch-app,
│   │                                 │  hierarchy, tap, deep-link,
│   │                                 │  push-notification, stream-logs,
│   │                                 │  status-bar, record-video, run-flow
│   ├── maestro-flows/                │  YAML test flows
│   ├── checks/                       │  09-visual-figma-drift,
│   │                                 │  10-runtime-exceptions,
│   │                                 │  11-states-coverage-runtime,
│   │                                 │  12-deep-link-validation,
│   │                                 │  13-deep-visual-audit (v1.4)
│   ├── rules/visual/                 │  10 visual rules (WCAG, HIG, ...)
│   ├── patrol-templates/             │  integration_test scaffolds (v1.3)
│   ├── ci-templates/                 │  GitHub Actions workflow
│   └── prompts/                      │  visual-compare, log-analyzer,
│                                     │  figma-fidelity-engine
│                                     ┘
│
├── projects/                         ┐
│   ├── _template.yaml                │  CONTEXT LAYER
│   ├── itg-mobile.yaml               │  Per-project config
│   └── lsite-mobile.yaml             │
│                                     ┘
├── memory/                           ┐
│   ├── false-positives.yaml          │  LEARNING LAYER
│   ├── new-patterns.yaml             │
│   ├── tuning-history.md             │
│   ├── per-project/<p>/screens/      │
│   └── cross-project-patterns/       ┘
│
├── reports/                          ⚠ gitignored — local only
│   └── YYYY-MM-DD/<project>/<screen>.md
│
├── prompts/                          ┐  STATIC LLM PROMPTS
│   ├── audit-screen.md               │
│   ├── feedback-parser.md            │
│   └── pattern-miner.md              ┘
│
└── scripts/                          ┐  AUTOMATION
    ├── install.sh                    │
    ├── sync-obsidian.sh              │
    ├── audit.sh                      │
    └── mine-git-history.sh           ┘
```

---

## ⚙️ Configuration

### 1. Tạo project config

```bash
cp projects/_template.yaml projects/my-app.yaml
```

### 2. Fill stack của anh

```yaml
project: my-app
root_path: /path/to/your/flutter/project

stack:
  flutter: 3.27.0
  riverpod: 2.5.0
  go_router: 14.0.0
  dio: 5.4.0
  design_system: lme_ui@2.1.0      # hoặc "custom" hoặc "none"

figma:
  file_key: ABC123XYZ              # lấy từ figma.com/design/<file_key>/

rules:
  tokens-compliance.no-hardcode-color:
    severity: error
    exceptions: []                  # add khi anh confirm

metrics:
  release_score_min: 85
  enabled_checks:
    - tokens-compliance
    - architecture
    - icons-compliance
```

### 3. (Optional) Notify Telegram weekly summary

```yaml
notify:
  telegram_chat_id: 123456
```

---

## 🗺️ Roadmap

### v1.0 ─ Foundation *(done)*
- [x] 3 core checks: tokens / architecture / icons
- [x] 4-gate anti-FP filtering
- [x] Multi-project config layering
- [x] FP database + per-screen quirks
- [x] Pattern lifecycle (PROPOSED → TESTING)
- [x] Manual feedback loop

### v1.2 ─ Runtime Layer *(done)*
- [x] iOS Simulator control (xcrun simctl)
- [x] Maestro integration (tap/swipe/UI hierarchy)
- [x] Screenshot + vision analysis
- [x] Deep link validation
- [x] Push notification fake
- [x] Status bar edge cases (low battery, bad signal)
- [x] Log streaming + exception parse
- [x] Visual Figma drift check
- [x] Real-world bug caught: Missing URL scheme in itg-mobile

### v1.3 ─ Widget-Level Test *(done)*
- [x] integration_test + Patrol templates (Mode SAFE + Mode Full)
- [x] Tap by Key/Text/Type — no fragile coordinates
- [x] CI templates: GitHub Actions 3-job workflow
- [x] Verified end-to-end on itg-mobile (41 widgets found)

### v1.4 ─ Deep Visual Audit *(shipped)* 🆕
- [x] 10 visual rules (WCAG contrast, touch target, typography hierarchy,
  color semantic, UX flow, content preview, time format, state coverage,
  active state, dark mode)
- [x] iOS HIG + Material Design + WCAG 2.2 AA enforcement
- [x] Figma fidelity engine (URL → app diff)
- [x] Real demo: 19 design findings on itg-mobile chat list (vs 4-5 static)

### v1.5 ─ Device-First Gate *(shipped)* 🆕
- [x] STEP 0 — Device-First gate: sim booted → runtime BẮT BUỘC, cấm kết luận UI chỉ từ đọc code
- [x] Combined mode = default khi sim booted; cấm bắt user tự chụp/bấm
- [x] Real catch: API contract drift dev↔staging (task 044 itg-mobile) — `analyze` sạch 0 issue vẫn lọt

### v1.5+ ─ Coverage + Automation *(next)*
- [ ] i18n check (hardcode VN/JP, RTL, locale date)
- [ ] States coverage automated (loading/error/empty/success runtime probe)
- [ ] Git history mining cron — auto detect bug patterns
- [ ] CI integration đầy đủ (PR comment with findings)
- [ ] Android emulator parity (hiện tại iOS-first)

### v1.6 ─ API Contract + Spec *(hiện tại)* 🆕
- [x] API contract drift (runtime log): silent-null + write-no-echo + cross-flavor parity
- [x] Reliable `tap-element` (bounds-based) + `stream-logs --audit`
- [ ] Spec compliance (markdown → code trace)
- [ ] State machine validation
- [ ] Cross-file analysis

### v2.0 ─ Web Dashboard *(stretch)*
- [ ] React dashboard cho QA lead
- [ ] Trending qua các release
- [ ] Tích hợp Jira

---

## 🤝 Workflow Integration

```
┌─────────────────────────────────────────────────────────────┐
│ LAYER 1 ─ Dev local (skill này)                              │
│ Dev code → /flutter-auto-test → fix → commit                 │
│ Cost: free (trong Claude Code subscription)                  │
└──────────────────────────┬──────────────────────────────────┘
                           │
┌─────────────────────────────────────────────────────────────┐
│ LAYER 2 ─ Pre-commit hook (planned)                          │
│ git commit → fast tokens/icons check → block nếu có error    │
└──────────────────────────┬──────────────────────────────────┘
                           │
┌─────────────────────────────────────────────────────────────┐
│ LAYER 3 ─ CI merge gate (v1.1)                               │
│ PR open → full audit changed screens → PR comment            │
│ Cost: API tokens per audit (~$0.20/PR)                       │
└──────────────────────────┬──────────────────────────────────┘
                           │
┌─────────────────────────────────────────────────────────────┐
│ LAYER 4 ─ Nightly full scan (v1.1)                           │
│ Cron 3am → all screens → trend vs baseline → Telegram notify │
└─────────────────────────────────────────────────────────────┘
```

---

## ❌ Skill này KHÔNG phải gì

Honest matters:

- **❌ KHÔNG thay thế tester thật** — thay ~70% compliance work. Exploratory testing, UX feel, real-device quirks vẫn cần người.
- **❌ KHÔNG phải linter** — Dart analyzer + linter vẫn cần cho syntax/style. Skill này catch **semantic compliance** (design system, architecture, spec).
- **❌ KHÔNG thay full E2E suite** — runtime layer test screen-by-screen với Maestro + Patrol templates, KHÔNG thay flow E2E phức tạp dài 20+ step. Cặp với chính [`patrol`](https://patrol.leancode.co) cho critical flows.
- **❌ KHÔNG test trên device thật** — chỉ iOS Simulator + Android Emulator. Push noti background/killed state, IAP sandbox, OS-specific quirks vẫn cần device thật → Firebase Test Lab hoặc BrowserStack.
- **❌ KHÔNG perfect** — false positive vẫn xảy ra. Cả ý nghĩa của FP database là làm cho FP xảy ra **chỉ MỘT lần**.

---

## 🧑‍💻 Contributing

Đây là project solo dev tune cho Flutter stack cụ thể (lme_ui + Riverpod + Dio + GoRouter), nhưng PR welcome cho:

- Add project template mới (`projects/<your-stack>.yaml`)
- Đề xuất check mới (`core/checks/NN-<name>.md`)
- Cải thiện detection regex / AST pattern
- Documentation / examples

Fork → branch → PR. Chạy `./scripts/install.sh` local để test.

---

## 📚 Tools liên quan

| Tool | Mục đích | Khi nào dùng |
|---|---|---|
| [patrol](https://patrol.leancode.co) | E2E testing | Critical user flows |
| [golden_toolkit](https://pub.dev/packages/golden_toolkit) | Visual regression | Design system snapshots |
| [mocktail](https://pub.dev/packages/mocktail) | Unit test mocking | Business logic tests |
| [very_good_analysis](https://pub.dev/packages/very_good_analysis) | Linter rules | Syntax + style enforcement |
| **flutter-auto-test-skill** *(skill này)* | **Semantic compliance** | **Design / architecture / spec audit** |

---

## 📄 License

MIT — dùng tự do, adapt cho stack của anh.

---

## 🙏 Credits

Built by [@sonhai88](https://github.com/sonhai88) như một phần của Claude Code skill ecosystem cá nhân ([haiclaudeskill](https://github.com/sonhai88/haiclaudeskill)).

Distilled từ production pattern observe trên:
- 4+ Flutter projects (lme_ui, lsite-mobile, itg-mobile)
- 100+ commits của QA cycle pain
- 13 việc tester làm hàng ngày, bóc tách thành automatable vs human-only

---

<div align="center">

**[🐛 Report issue](https://github.com/sonhai88/flutter-auto-test-skill/issues)** ·
**[📖 Đọc SKILL.md](./SKILL.md)** ·
**[📋 Xem CHANGELOG](./CHANGELOG.md)** ·
**[📊 Xem audit thật](./reports/)**

Made with ❤️ cho các team Flutter chán cycle QA tay.

</div>
