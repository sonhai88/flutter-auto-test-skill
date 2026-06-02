# Rule V05 — UX Flow Anti-Patterns

## Patterns em catch

### 5.1 Rate dialog hiện quá sớm
**Anti-pattern**: ngay sau cold launch hỏi rate.
**Correct timing**:
- ≥ 5 sessions
- ≥ 7 days from install
- Sau positive moment (complete purchase, send 10 messages, achieve goal)
- KHÔNG hiện trong staging/debug build

**Detection**:
```bash
# Cold launch + screenshot 5s later
./runtime/scripts/launch-app.sh com.app --cold
sleep 5
./runtime/scripts/screenshot.sh
# → vision check for system rate dialog
```

**Severity**: ERROR

### 5.2 Modal interrupt giữa task
Anti-pattern: user đang nhập form → push notification → modal hiện che → user mất context.
**Fix**: queue notifications, show as banner non-blocking.

### 5.3 Login wall ngay từ splash
**Anti-pattern**: app KHÔNG cho user explore trước khi login.
**Pattern tốt**: cho phép browse trial, prompt login khi action cần auth.

### 5.4 Confirmation overload
Mỗi action delete/save đều confirm → user bị nag.
**Fix**: undo-toast thay vì confirm dialog cho action revertible.

### 5.5 Loading indicator KHÔNG có content frame
Anti-pattern: full-screen spinner khi load list → user không biết loading gì.
**Fix**: skeleton loading có shape giống content cuối.

### 5.6 Empty state generic "No data"
**Anti-pattern**: chỉ text "No data found".
**Pattern tốt**: 
- Illustration giải thích state
- Message cụ thể: "Chưa có cuộc chat nào. Bắt đầu trò chuyện?"
- CTA action: "Mời bạn bè"

### 5.7 Error state hiển thị raw exception
**Anti-pattern**: `TimeoutException after 0:00:30.000000`.
**Fix**: user-friendly + retry button:
```
😞 Kết nối chậm
Thử lại trong giây lát
[Thử lại]
```

### 5.8 Back button conflict iOS
**Anti-pattern**: custom back button trên iOS nhưng KHÔNG support swipe-back gesture → user confused.

### 5.9 Tab bar disappear khi keyboard show
Anti-pattern phổ biến: bottom tab bar bị keyboard che. Phải explicit `resizeToAvoidBottomInset: true` hoặc reposition.

### 5.10 Search field auto-focus + keyboard show without affordance
Anti-pattern: user mở screen, keyboard auto pop up → if user không định search → annoying.

## Severity matrix

| Pattern | Severity |
|---|---|
| Rate dialog wrong timing | ERROR |
| Modal block emergency action | ERROR |
| Raw error text shown | ERROR |
| Generic "No data" empty state | WARN |
| Confirmation overload | WARN |
| Tab bar covered by keyboard | WARN |
| Back gesture missing | INFO |

## Detection workflow

```bash
# Test cold launch flow
./runtime/scripts/launch-app.sh com.app --cold
sleep 3
./runtime/scripts/screenshot.sh --label cold-1
sleep 5
./runtime/scripts/screenshot.sh --label cold-6

# Em vision compare:
# - cold-1: should show app content, không phải dialog
# - cold-6: nếu dialog xuất hiện → flag

# Test empty state
./runtime/scripts/deep-link.sh "app://search?q=zzznoresult"
sleep 2
./runtime/scripts/screenshot.sh --label empty-state
# Em vision check: có illustration? có CTA? có message cụ thể?
```
