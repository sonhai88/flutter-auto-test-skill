# Rule V02 — Touch Target Size

## Platform minimums

| Platform | Min size | Recommended | Source |
|---|---|---|---|
| iOS | **44×44 pt** | 48×48 pt | Apple HIG |
| Android | **48×48 dp** | 56×56 dp | Material Design |
| Web | **24×24 px** | 44×44 px | WCAG 2.5.8 |

## Detection (vision)

Em xác định element interactive:
- Has tap handler (button, IconButton, GestureDetector, InkWell)
- Visual affordance (button shape, underline, icon-only)
- Position in tap-friendly area (not background decoration)

Đo bounding box:
```
width = right_edge - left_edge
height = bottom_edge - top_edge
→ check both width AND height >= 44pt (iOS) hoặc 48dp (Android)
```

## Anti-FP

- ❌ KHÔNG flag decorative icon (no tap handler)
- ❌ KHÔNG flag text-only links trong long-form content (acceptable smaller)
- ❌ KHÔNG flag list row chunk (whole row may be tap target, even if visual element nhỏ)
- ❌ KHÔNG flag system controls (status bar, home indicator)
- ✅ FLAG: standalone icon button < 44pt
- ✅ FLAG: filter chip / toggle / checkbox visual < 44pt
- ✅ FLAG: 2 buttons sát nhau gap < 8pt (collision risk)

## Severity

| Size | Element type | Severity |
|---|---|---|
| < 32pt | Any interactive | ERROR (high miss-tap rate) |
| 32-43pt | Frequently tapped (nav, submit) | ERROR |
| 32-43pt | Rarely tapped (settings option) | WARN |
| 44-48pt | Frequently tapped | PASSED |
| ≥ 48pt | Any | PASSED |

## Concrete failures (itg-mobile chat list)

- Filter chips すべて/未確認/etc. height ~20pt → ERROR
- "i" info icon trong search bar ~28pt → WARN

## Fix patterns

```dart
// Increase padding to grow tap target without changing visual size
GestureDetector(
  onTap: ...,
  child: Padding(
    padding: EdgeInsets.all(12),  // tap area = visual + 24pt all sides
    child: Icon(LmeIcons.info, size: 20),
  ),
)

// Or use Material InkWell with explicit minimum size
Material(
  child: InkWell(
    onTap: ...,
    child: SizedBox(
      width: 44, height: 44,
      child: Center(child: Icon(LmeIcons.info, size: 20)),
    ),
  ),
)
```

## Workflow integration

```bash
# Run with widget tree
flutter test integration_test/audit_touch_targets.dart
# → enumerate all GestureDetector/InkWell/Button widgets
# → measure renderBox.size
# → compare to platform minimum
```

## Anh-pattern em catch sâu

Detect khi 2 button SÁT NHAU mà gap < 8pt:
```dart
// BAD
Row(children: [
  IconButton(icon: Icon(Icons.edit)),
  IconButton(icon: Icon(Icons.delete)),  // gap 0
])

// FIX
Row(children: [
  IconButton(icon: Icon(LmeIcons.edit)),
  SizedBox(width: 12),  // 12pt gap
  IconButton(icon: Icon(LmeIcons.delete)),
])
```
