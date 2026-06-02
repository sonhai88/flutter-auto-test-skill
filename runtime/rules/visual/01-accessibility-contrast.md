# Rule V01 — Accessibility Contrast (WCAG 2.2 AA)

## Vì sao

Text khó đọc trên background → user khiếm thị/older mất ability dùng app. Apple App Store reject + Google Play warning + lawsuit risk (US ADA).

## WCAG 2.2 AA thresholds

| Text type | Min contrast ratio |
|---|---|
| Normal text < 18pt | **4.5:1** |
| Large text ≥ 18pt regular hoặc ≥ 14pt bold | **3:1** |
| UI components (icon, border) | **3:1** |
| Decorative / disabled | Exempt |

## Detection (vision)

Em sample color tại 2 điểm:
1. Foreground: text pixel ở center character stroke
2. Background: 5px offset từ text edge, avoid anti-aliasing zone

Compute ratio:
```
L1 = relativeLuminance(foreground)
L2 = relativeLuminance(background)
ratio = (max(L1,L2) + 0.05) / (min(L1,L2) + 0.05)
```

## Anti-FP

- ❌ KHÔNG flag pure decorative text (logo splash, watermark)
- ❌ KHÔNG flag text on gradient → measure ratio ở vị trí TOP TỆ NHẤT của gradient
- ❌ KHÔNG flag system status bar (Apple/Google handle)
- ✅ FLAG khi text overlay image — measure ratio với darkest/lightest underlying pixel

## Severity matrix

| Contrast | Text type | Severity |
|---|---|---|
| < 3:1 | normal | ERROR |
| 3:1 - 4.5:1 | normal | WARN |
| < 3:1 | UI component | ERROR |
| < 3:1 | large text | WARN |
| ≥ threshold | - | PASSED |

## Concrete failures detected (itg-mobile chat list)

- Yellow badge `#F5C518` + white text → ratio ~1.7:1 → ERROR
- Green badge `#5FCB7B` + white text → ratio ~2.1:1 → ERROR
- Blue badge `#2EB6E5` + white text → ratio ~2.4:1 → ERROR

## Fix patterns

```dart
// Fix 1: Dark text on light bg
Badge(bg: Color(0xFFF5C518), text: Color(0xFF1F1F1F))  // ratio 9.2:1 ✓

// Fix 2: Darker bg with white text
Badge(bg: Color(0xFFE6A300), text: Colors.white)  // ratio 4.6:1 ✓

// Fix 3: Add stroke for low-contrast
Badge(
  bg: Color(0xFFF5C518),
  text: Colors.white,
  textStroke: Color(0xFF1F1F1F),  // 1px dark outline
)
```

## Test workflow

```bash
# Screenshot screen
./runtime/scripts/screenshot.sh --label contrast-check
# → Claude vision analyzes each text-on-bg pair
# → Output structured report
```
