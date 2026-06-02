# Rule V03 — Typography Hierarchy

## Vì sao

Bad typography = user không scan được nội dung → bounce. Hierarchy = clear primary/secondary/tertiary info.

## 5 anti-patterns em catch

### 3.1 Same weight + same size cho khác loại thông tin
```dart
// BAD
Text("havi2162 / Vi tét1", style: TextStyle(fontSize: 16, fontWeight: w400))
// → username & display name không phân biệt được

// FIX
Row(children: [
  Text("havi2162", style: TextStyle(fontSize: 16, fontWeight: w600)),
  Text(" · ", style: TextStyle(color: muted)),
  Text("Vi tét1", style: TextStyle(fontSize: 16, fontWeight: w400, color: secondary)),
])
```

### 3.2 Quá nhiều level (> 4 sizes trong 1 screen)
Reading research: human eye scan tối đa 3-4 hierarchy levels effectively.
**Detection**: count distinct fontSize values trong screen → flag nếu > 4.

### 3.3 Heading nhỏ hơn body
Heading PHẢI ≥ body × 1.2 (Major Third scale).
**Detection**: nếu `find.byType(Text)` có heading-role widget size < body size → ERROR.

### 3.4 Line-height (height) too tight
- Single-line tiêu đề: `height: 1.1-1.2`
- Multi-line body: `height: 1.4-1.6`
- < 1.0 cho multi-line → text dính nhau

### 3.5 Letter spacing inconsistent
Trong cùng 1 hierarchy level, letterSpacing PHẢI nhất quán. Trừ khi explicit (e.g., uppercase tracking).

## Severity

| Pattern | Severity |
|---|---|
| Headings và body cùng weight + size | ERROR |
| Heading < body size | ERROR |
| > 5 sizes/screen | WARN |
| Line-height < 1.2 cho multi-line | WARN |
| Inconsistent letterSpacing | INFO |

## Concrete failures (itg-mobile)

- Row item: username + display name cùng size 16pt cùng weight w400 → ERROR
- Filter chips text 12pt nhỏ hơn body 14pt → INFO (chips intentional smaller, OK)

## Tools cho detect

### Static (qua integration_test widget tree)
```dart
test('typography hierarchy', (tester) async {
  app.main();
  await tester.pumpAndSettle();
  
  final headings = find.byKey(Key('heading'));
  final body = find.byType(Text).first;
  
  final headingFontSize = tester.widget<Text>(headings).style?.fontSize ?? 14;
  final bodyFontSize = tester.widget<Text>(body).style?.fontSize ?? 14;
  
  expect(headingFontSize / bodyFontSize, greaterThan(1.15),
    reason: 'Heading should be at least 1.2x body');
});
```

### Runtime (vision-based)
Em sample text regions, OCR text + measure pixel height → infer size scale.
