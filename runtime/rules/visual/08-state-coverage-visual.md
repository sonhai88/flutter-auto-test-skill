# Rule V08 — State Coverage Visual Quality

Mỗi screen PHẢI có 5 state visually distinct:
1. **Loading** (initial / refresh)
2. **Empty** (no data)
3. **Error** (network/server fail)
4. **Success** (data shown)
5. **Partial loading** (data + appending more)

## Patterns

### 8.1 Loading state — KHÔNG có / chỉ spinner

**BAD**:
```dart
if (isLoading) return CircularProgressIndicator();
```
**Issues**:
- Full-screen white + center spinner
- User không biết loading gì
- Cảm giác chậm hơn thật

**GOOD — Skeleton matching content shape**:
```dart
if (isLoading) return Skeleton(
  child: Column(children: List.generate(5, (i) => ChatRowSkeleton())),
);

class ChatRowSkeleton extends StatelessWidget {
  Widget build(_) => Row(children: [
    SkeletonAvatar(size: 56),
    Column(children: [
      SkeletonText(width: 120, height: 16),  // name
      SkeletonText(width: 200, height: 14),  // message
    ]),
  ]);
}
```

### 8.2 Empty state — generic message
**BAD**: `Text("No data")` center screen

**GOOD**:
```dart
Column(children: [
  SvgIllustration('empty_chat.svg'),  // friendly illustration
  Text("Chưa có cuộc chat nào", style: heading),
  Text("Mời bạn bè để bắt đầu trò chuyện", style: body),
  ElevatedButton(child: Text("Mời bạn bè"), onPressed: ...),
])
```

### 8.3 Error state — raw exception text
**BAD**:
```dart
if (error != null) return Text(error.toString());
// hiển thị: "DioException [DioExceptionType.connectionTimeout]: ..."
```

**GOOD**:
```dart
ErrorView(
  illustration: 'connection_lost.svg',
  title: 'Mất kết nối',
  message: 'Kiểm tra mạng và thử lại',
  retryButton: ElevatedButton(child: Text('Thử lại'), onPressed: refetch),
  fallbackButton: TextButton(child: Text('Báo lỗi'), onPressed: openSupport),
)
```

### 8.4 Success — flash hiển thị quá nhanh
Anti-pattern: navigation completes trong 100ms → user thấy success animation 1 frame rồi mất.
Fix: animation duration ≥ 300ms để feel intentional.

### 8.5 Partial loading — không show
Khi pagination load thêm, infinite scroll → cần show hint "loading more...".

```dart
ListView.builder(
  itemCount: items.length + (hasMore ? 1 : 0),
  itemBuilder: (_, i) {
    if (i == items.length) return LoadingMoreIndicator();
    return ItemRow(items[i]);
  },
)
```

## Detection workflow

```bash
# 1. Loading state — screenshot ngay sau cold launch
./runtime/scripts/launch-app.sh com.app --cold
sleep 0.5
./runtime/scripts/screenshot.sh --label state-loading

# 2. Empty state — navigate to empty data
./runtime/scripts/deep-link.sh "app://search?q=zzzznomatch"
sleep 1
./runtime/scripts/screenshot.sh --label state-empty

# 3. Error state — kill backend or trigger 500
# (cần test fixture hoặc proxy)
./runtime/scripts/screenshot.sh --label state-error

# 4. Success — happy path
./runtime/scripts/screenshot.sh --label state-success

# Em vision audit từng state:
# - Loading có illustration không? Có message specific không?
# - Empty có CTA action không?
# - Error có retry button + user-friendly message không?
# - Success có animation feedback không?
```

## Severity

| State missing/bad | Severity |
|---|---|
| Loading state: full white + spinner only | WARN |
| Empty state: text-only "No data" | WARN |
| Error state: raw exception text | ERROR (security info leak risk) |
| Error state: no retry button | ERROR |
| Loading state: > 3s without skeleton/progress | WARN |
| Partial loading: not shown | INFO |
