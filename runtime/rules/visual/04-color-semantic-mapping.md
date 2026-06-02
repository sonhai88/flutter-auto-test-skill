# Rule V04 — Color Semantic Mapping

## Vì sao

User có expectation học từ system: red = danger, green = success, yellow = warn. Vi phạm = confused user.

## Universal semantic colors (95% apps)

| Color | Semantic | Examples |
|---|---|---|
| 🔴 Red | Error, destructive, critical, urgent | Delete button, error message, critical badge |
| 🟢 Green | Success, confirmed, online, healthy | Success toast, online status, completed |
| 🟡 Yellow/Amber | Warning, pending, attention | Warning banner, pending review |
| 🔵 Blue | Info, link, primary action | Info tooltip, hyperlink, brand primary |
| ⚪ Gray | Disabled, inactive, archived | Disabled button, archived item |
| 🟣 Purple | Brand-specific (no semantic) | Brand color (varies) |

## Anti-pattern

```dart
// BAD: User-defined status dùng semantic colors
Map<String, Color> statusColors = {
  'カスタム1': Colors.red,     // red = danger, but it's just custom?
  'カスタム2': Colors.green,   // green = success, but...?
  'カスタム3': Colors.blue,
};

// FIX 1: Neutral palette (shades of brand)
Map<String, Color> statusColors = {
  'カスタム1': brandPurple.shade100,
  'カスタム2': brandPurple.shade300,
  'カスタム3': brandPurple.shade500,
};

// FIX 2: User-pick color (save to schema)
class CustomStatus {
  final String name;
  final Color userPickedColor;  // user explicitly chose
}

// FIX 3: Strict semantic enforcement
class StatusColor {
  static const error = Color(0xFFDC2626);   // ONLY for actual errors
  static const success = Color(0xFF16A34A); // ONLY for actual success
  static const warn = Color(0xFFD97706);    // ONLY for warnings
  
  // For user-defined: enforce neutral
  static Color forCustom(int index) => neutralShades[index % neutralShades.length];
}
```

## Detection

Static: grep `Color(0xFF...)` được dùng cho status/badge widget → check semantic context match.

Runtime (vision):
1. Identify badge/status element
2. Sample dominant color
3. Read text content
4. Cross-reference: red+text="custom status name 1" = semantic violation

## Severity

| Pattern | Severity |
|---|---|
| Semantic color used for non-semantic meaning | WARN |
| 5+ random semantic colors trong 1 list | WARN (no system) |
| Critical color (red) overused → numbing | INFO |
| Brand color clash với system semantic | INFO |

## Concrete (itg-mobile)

`ステータス名 1-8` dùng red/blue/green/yellow/gray random:
- Nếu là **user-defined custom status** (không phải severity) → ERROR semantic violation
- Nếu là **system-defined urgency level** → check label đúng meaning
- Nếu chỉ là **visual distinguisher** → dùng neutral palette
