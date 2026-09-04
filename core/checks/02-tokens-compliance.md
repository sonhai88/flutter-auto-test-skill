# Check 02 — Tokens Compliance

Verify code dùng design system tokens (LmeColors, LmeTypography, LmeSpacing) thay vì hardcode value.

## Mục tiêu

Catch các trường hợp:
- Hardcode color: `Color(0xFF...)`, `Colors.blue`
- Spacing arbitrary: `EdgeInsets.all(13)`, `SizedBox(width: 17)`
- Font size arbitrary: `TextStyle(fontSize: 15)`
- Border radius arbitrary: `BorderRadius.circular(7)`

## Quy trình check

### Bước 1: Pre-flight
- Load `projects/<project>.yaml` → đọc `rules.tokens-compliance.*` overrides
- Load `memory/per-project/<p>/screens/<s>.yaml` → đọc quirks
- Load `memory/false-positives.yaml` → đọc FP signatures

### Bước 2: Detection

#### 2.1 Hardcode color
```regex
Pattern A: Color\(0x[0-9A-Fa-f]{8}\)
Pattern B: Colors\.(?!transparent\b)[a-z][a-zA-Z]+
```

**Exemptions mặc định** (luôn skip):
- File path matches: `**/*.g.dart`, `**/*.freezed.dart`
- File path matches: `**/theme/**`, `**/foundations/**` (chính là nơi định nghĩa token)
- `Colors.transparent` (const, ok)

#### 2.2 Spacing arbitrary
```regex
EdgeInsets\.(all|symmetric|only|fromLTRB)\([^)]*\)
SizedBox\(\s*(width|height):\s*\d+
```
Parse số → check thuộc scale `{4, 8, 12, 16, 20, 24, 32, 40, 48, 64}` không. Lệch → flag.

#### 2.3 Font size arbitrary
```regex
TextStyle\([^)]*fontSize:\s*\d+
fontSize:\s*\d+
```
Scale: `{10, 12, 14, 16, 18, 20, 24, 28, 32, 40, 48}`

#### 2.4 Border radius arbitrary
```regex
BorderRadius\.circular\(\s*\d+
BorderRadius\.all\(Radius\.circular\(\s*\d+
```
Scale: `{4, 8, 12, 16, 24}` hoặc `BorderRadius.full` (cho avatar/chip).

#### 2.5 Font weight bundle mismatch (render drift — STATIC bắt được)

**Bài học 2026-06-10 (itg-mobile):** empty text dùng token `bodyMd`/`bodySm` = `w400`.
`flutter analyze` SẠCH, weight đúng scale → static cũ coi là compliant. NHƯNG font
bundle `HiraginoKakuGothicPro` ở `pubspec.yaml` chỉ khai báo **w300 + w600**. Flutter
KHÔNG synthesize weight thiếu → request `w400` snap về asset gần nhất (`w300`, mảnh hơn).
Một chỗ khác lại set `fontFamily: 'Hiragino Sans'` (font hệ thống, có w400 thật) →
2 màn cùng "w400" trong code render **2 độ đậm khác nhau**. Đây là render drift mà
CHỈ static-cross-pubspec hoặc pixel-diff empty-state mới thấy.

**Detection (cross-reference pubspec ↔ code):**
1. Parse `pubspec.yaml` block `fonts:` → map `{family → set(weight)}`.
   - `weight: 300` → w300, `weight: 600` → w600, …
2. Tìm `fontFamily` mặc định của app: grep `fontFamily:` trong `theme:`/`ThemeData(` (vd `lib/App.dart`).
3. Với mỗi `TextStyle(... fontWeight: FontWeight.wNNN ...)` hoặc `.copyWith(fontWeight: …)`:
   - Family hiệu lực = `fontFamily` set ngay tại style đó; KHÔNG có → family mặc định theme.
   - Nếu family đó là **font bundle** (có trong pubspec) VÀ `wNNN ∉ bundled_weights[family]`
     → **FLAG**: "render snap về weight gần nhất, KHÁC w khai báo".
4. Token typography (`bodyMd=w400`, `label=w500`, …) cũng tính — vì chúng resolve qua
   family mặc định. Liệt kê token-weight nào không có asset tương ứng.

```bash
# Recipe nhanh:
scripts/check-fontweight-bundle.sh <project_root>
```

**Severity: warn** (không crash, nhưng sai design intent — đặc biệt empty/placeholder text).

**Fix gợi ý (chọn 1, nhất quán toàn project):**
- (a) Bổ sung asset weight thiếu vào `pubspec.yaml` (vd thêm w400 cho family bundle).
- (b) Pin `fontFamily: 'Hiragino Sans'` (font hệ thống có đủ weight) cho text dùng weight thiếu.
- ❌ ĐỪNG để mỗi màn tự chọn cách khác nhau → lại drift.

### Bước 3: Apply 4-gate filter

For each candidate issue:

```
Gate 1 — FP Database:
  signature = "tokens-compliance.no-hardcode-color:" + normalize_code_snippet
  if signature in memory/false-positives.yaml → SUPPRESS

Gate 2 — Screen Quirks:
  if (rule_id, line) matches quirks[].rule_id + line_range → SUPPRESS

Gate 3 — Project Exceptions:
  if pattern matches projects[<p>].rules[<rule>].exceptions[].pattern
     AND context_match → DOWNGRADE severity

Gate 4 — Confidence:
  confidence = compute_ast_match_score(detection) * 0.7
             + compute_context_match_score(file_role) * 0.3
  apply core/confidence-thresholds.yaml mapping
```

### Bước 4: Output candidate

Per issue, output JSON-ish:
```yaml
- rule_id: tokens-compliance.no-hardcode-color
  file: lib/features/auth/login_screen.dart
  line: 120
  column: 12
  code_snippet: |
    Container(
      color: Color(0xFF1F1F1F),
      ...
  proposed_fix: |
    Container(
      color: LmeColors.onSurface,
      ...
  severity: error
  confidence: 0.95
  evidence: |
    Found `Color(0xFF1F1F1F)` which matches Pattern A.
    Not in any FP signature.
    Not in screen quirks.
    Not in project exceptions.
    AST match: exact (1.0). Context match: feature file (0.9).
```

## Ví dụ Concrete

### TP (true positive — đúng phải flag)
```dart
// lib/features/auth/login_screen.dart:120
Container(
  color: Color(0xFF1F1F1F),  // ← FLAG: hardcode
)
```
→ Confidence 0.95, severity ERROR.

### FP đã biết (cần SUPPRESS)
```dart
// File trong lib/theme/
class LmeColors {
  static const Color onSurface = Color(0xFF1F1F1F);  // ← OK, đây là định nghĩa token
}
```
→ Suppressed by exemption: `**/theme/**` path.

### Edge case — Color.fromARGB cho overlay (project itg-mobile)
```dart
// lib/features/home/home_screen.dart:45
gradient: LinearGradient(
  colors: [Color.fromARGB(120, 0, 0, 0), Colors.transparent],  // overlay
)
```
→ Project itg-mobile có exception:
```yaml
tokens-compliance.no-hardcode-color:
  exceptions:
    - pattern: Color.fromARGB
      context: gradient_overlay
      reason: Design chưa có gradient token
```
→ DOWNGRADE từ ERROR → INFO, hoặc SUPPRESS hoàn toàn tùy config.

## Anti-pattern em phải tránh

- ❌ KHÔNG flag `Colors.transparent` (đã exempt)
- ❌ KHÔNG flag file trong `**/theme/**`
- ❌ KHÔNG flag generated `.g.dart`, `.freezed.dart`
- ❌ KHÔNG flag `EdgeInsets.zero` (zero = ok)
- ❌ KHÔNG kết luận chung chung "all tokens look fine" — phải list cụ thể đã check gì

## Output sample

```markdown
## tokens-compliance — 2 issues

### [ERROR] no-hardcode-color (1)
- `login_screen.dart:120` Color(0xFF1F1F1F) → LmeColors.onSurface (conf 0.95)

### [WARN] spacing-arbitrary (1)
- `login_screen.dart:34` EdgeInsets.all(17) — không thuộc scale {4,8,12,16,20,24,32} → đề xuất 16 hoặc 20 (conf 0.85)
```
