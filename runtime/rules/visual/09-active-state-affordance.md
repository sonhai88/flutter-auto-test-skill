# Rule V09 — Active State Affordance

Selected/active item PHẢI clearly differ inactive. User scan trong < 100ms phải biết "tôi đang ở đâu".

## Affordance combinations cần có ≥ 2 trong 3:

1. **Color** (different bg or text)
2. **Weight** (font bold or icon filled)
3. **Indicator** (underline, dot, border)

## Anti-patterns

### 9.1 Chỉ thay đổi 1 attribute → weak signal
**BAD**: chỉ đổi text color light gray → light purple
**GOOD**: color + bold + underline

### 9.2 Active state cùng tone với hover/pressed
User confused "đang chọn" vs "đang nhấn".

### 9.3 Tab bar active = chỉ icon outline → filled (subtle)
**BAD**: subtle outline → filled difference (icon library inconsistent)
**GOOD**: filled icon + brand color + bold label + top indicator line

### 9.4 Selected list item KHÔNG có visual hint
**BAD**: row tap → navigate → quay lại → KHÔNG biết row nào vừa tap
**GOOD**: subtle bg color persist sau tap (user history)

### 9.5 Form field focused KHÔNG có border/glow
**BAD**: focused field giống unfocused (chỉ caret blink)
**GOOD**: border color + light glow ring (focus indicator) — also accessibility requirement

## Severity

| Pattern | Severity |
|---|---|
| Tab bar active không phân biệt | ERROR |
| Filter chip active không phân biệt | WARN |
| Selected list row no persist hint | INFO |
| Form field focus no border | ERROR (a11y) |
| Button pressed = same as default | WARN |

## Concrete (itg-mobile)

- Bottom tab bar `1:1チャット` active vs inactive: 
  - Icon: filled vs outline ✓
  - Label: cùng size cùng weight ❌
  - Bg: không có background highlight ❌
  - Top indicator line: không có ❌
  → Chỉ 1/3 signals → WEAK ACTIVE STATE

- Filter chip `すべて` active vs inactive:
  - Bg: purple vs gray ✓
  - Text color: white vs muted ✓
  - Weight: cùng ❌
  → 2/3 signals → OK but could be stronger

## Fix pattern

```dart
// Tab bar with strong active state
BottomNavigationBarItem(
  icon: Icon(LmeIcons.chat),
  activeIcon: Icon(LmeIcons.chatFilled, color: AppColors.brand),
  label: '1:1チャット',
)

BottomNavigationBar(
  selectedLabelStyle: TextStyle(fontWeight: FontWeight.w600),  // bold active
  unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w400),
  selectedItemColor: AppColors.brand,
  unselectedItemColor: AppColors.iconMuted,
  type: BottomNavigationBarType.fixed,
)

// Plus top-indicator line for extra affordance
```
