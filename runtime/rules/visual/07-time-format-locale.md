# Rule V07 — Time Format & Locale

## Common bugs

### 7.1 Ambiguous date format MM/DD vs DD/MM
**BAD**: `05/14` — May 14 (US) hay 5 Tháng 14? (impossible) hay 14 Tháng 5 (VN)?
**FIX**: Use `intl` package locale-aware:
```dart
DateFormat.MMMd(locale.toString()).format(date)
// → "May 14" (en), "5月14日" (ja), "14 thg 5" (vi)
```

### 7.2 No relative time ("hôm qua", "tuần trước")
**BAD**: hiện toàn HH:mm hoặc YYYY-MM-DD
**FIX**: relative threshold:
- < 1 hour: "5 phút trước"
- Today: "12:30"
- Yesterday: "Hôm qua"
- This week: "Thứ Năm"
- This year: "14 thg 5"
- Older: "14/05/2024"

### 7.3 Year missing cho dates > 1 năm cũ
**BAD**: `05/14` cho message từ 2023 → user nghĩ năm nay
**FIX**: thêm year nếu `!isThisYear(date)`

### 7.4 Timezone không hiển thị / không adjust
Nếu app multi-timezone (lịch họp): show timezone hint.

### 7.5 24h vs 12h format không match user preference
iOS có setting `Settings > General > Date & Time > 24-Hour Time`. App nên honor.

```dart
final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
final format = use24h ? DateFormat.Hm() : DateFormat.jm();
```

### 7.6 Date comparison off-by-one (timezone bug)
`DateTime.now().day == messageDate.day` → fail near midnight UTC.
**FIX**: dùng local date `isSameDay()` helper.

## Severity

| Pattern | Severity |
|---|---|
| Ambiguous MM/DD without locale | ERROR |
| Year missing > 1 year old | WARN |
| No relative time | WARN |
| 24h not honoring system | WARN |
| Timezone bug | ERROR |

## Concrete (itg-mobile)

- `05/26` `05/21` `05/14` → ambiguous format
- Latest `12:30` (today) OK
- KHÔNG có "Hôm qua" / "yesterday" label
- Year hidden → nếu user có chat từ 2023, hiện `05/14` looks like recent

→ Severity WARN, fix with `intl + relative_date_format`.

## Tools

```dart
// Recommended package
dependencies:
  intl: ^0.20.0
  timeago: ^3.7.0  // for relative time

// Usage
import 'package:timeago/timeago.dart' as timeago;
timeago.setLocaleMessages('vi', timeago.ViMessages());

String formatChatTime(DateTime t, BuildContext ctx) {
  final locale = Localizations.localeOf(ctx).toString();
  final now = DateTime.now();
  
  if (now.difference(t).inHours < 1) {
    return timeago.format(t, locale: locale);  // "5 phút trước"
  }
  if (isToday(t)) {
    return DateFormat.Hm(locale).format(t);
  }
  if (isYesterday(t)) {
    return AppL10n.of(ctx)!.yesterday;
  }
  if (isThisWeek(t)) {
    return DateFormat.E(locale).format(t);  // "Thứ Năm"
  }
  if (isThisYear(t)) {
    return DateFormat.MMMd(locale).format(t);  // "14 thg 5"
  }
  return DateFormat.yMd(locale).format(t);
}
```
