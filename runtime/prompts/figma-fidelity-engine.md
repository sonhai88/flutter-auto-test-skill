# Prompt: Figma Fidelity Engine

End-to-end workflow khi user cung cấp Figma URL → compare với app state.

## Input

```
figma_url: figma.com/design/<file_key>/...?node-id=<node_id>
screen_bundle: com.wssv.itg.stg
screen_path: lib/page/auth/login/login_page.dart (optional, cho mapping)
device: iPhone 15 Pro (auto-detect)
```

## Bước 1: Parse Figma URL

```
file_key = extract từ /design/<key>/
node_id = extract từ ?node-id=<id>
  → convert "63-121" → "63:121" (Figma API format)
```

## Bước 2: Fetch Figma spec

Em call MCP tool `mcp__plugin_figma_figma__get_design_context(file_key, node_id)`.

Output:
- React/Tailwind code = SPEC chính xác
- Screenshot Figma render (reference image)
- Variables (color, fontSize)

## Bước 3: Capture app state

```bash
./runtime/scripts/launch-app.sh <bundle> --cold
sleep 5
# Navigate to target screen (manual hoặc Maestro flow)
./runtime/scripts/status-bar.sh apple
./runtime/scripts/screenshot.sh --label "fidelity-app"
```

## Bước 4: Extract per-element spec from Figma

Parse Tailwind classes:
```
text-[14px] leading-[18px] text-[#1F1F1F] font-bold tracking-[0.5px]
→ {
    fontSize: 14,
    height: 18/14 = 1.286,
    color: '#1F1F1F',
    fontWeight: 700,
    letterSpacing: 0.5,
  }

w-[375px] py-[16px] px-[20px] rounded-[12px] bg-[#F4F0FD]
→ {
    width: 375,
    paddingVertical: 16,
    paddingHorizontal: 20,
    borderRadius: 12,
    background: '#F4F0FD',
  }
```

## Bước 5: Vision-analyze app screenshot

For each visible element in app screenshot:
- OCR text content
- Sample dominant color (5 pixel average)
- Measure pixel dimensions (account for device pixel ratio 3x)
- Detect alignment, weight (bold vs regular)

## Bước 6: Match Figma ↔ App elements

Strategy:
1. **By text content** (exact match preferred — 90% confidence)
2. **By position** (relative coordinates — 70% confidence)
3. **By role** (header, button, list-item — 60% confidence)
4. **Manual hint** (user provides mapping)

## Bước 7: Diff per attribute

```yaml
element: "ログイン button"
figma:
  fontSize: 16
  fontWeight: 600
  color: "#FFFFFF"
  background: "#7B56E0"
  padding: { vertical: 16, horizontal: 32 }
  radius: 12

actual:
  fontSize: 18      # 🚨 +2
  fontWeight: 700   # 🚨 +100
  color: "#FFFFFF"  # ✓
  background: "#7B56E0"  # ✓
  padding: { vertical: 14, horizontal: 28 }  # 🚨 -2v, -4h
  radius: 8         # 🚨 -4

drifts:
  - attr: fontSize
    delta: +2
    severity: warn
    confidence: 0.85
  - attr: fontWeight
    delta: +100
    severity: warn
    confidence: 0.70
  - attr: padding.vertical
    delta: -2
    severity: info
    confidence: 0.65
  - attr: padding.horizontal
    delta: -4
    severity: warn
    confidence: 0.75
  - attr: radius
    delta: -4
    severity: warn
    confidence: 0.80
```

## Bước 8: Map drift → code line

If `screen_path` provided:
- Read screen file
- Grep for likely culprit (e.g., `borderRadius` for radius drift)
- Suggest line + fix

```dart
// lib/page/auth/login/login_page.dart:195
// Found:
borderRadius: BorderRadius.circular(8)
// Should be:
borderRadius: BorderRadius.circular(12)  // match Figma
```

## Bước 9: Anti-FP gates

Apply 4-gate filter (FP db, screen quirks, project exception, confidence).

Common FPs để SUPPRESS:
- Status bar 47px vs Figma 0px → system UI exempt
- Safe area inset bottom 34px → system UI exempt
- Antialiasing edge variation < 2px → render artifact
- Font fallback nếu device thiếu font Figma designed

## Bước 10: Output structured report

```markdown
# Figma Fidelity Audit: LoginScreen

**Figma node**: 63:121
**Device**: iPhone 15 Pro iOS 17.5
**Audited**: 2026-06-01

## Score: 78/100

## Drifts: 2 critical, 5 minor

### 🔴 Button "ログイン" padding lệch
- Figma: `padding: 16 32`
- Actual: `padding: 14 28`
- Delta: vertical -2px, horizontal -4px
- Suspect: lib/page/auth/login/login_page.dart:190
- Confidence: 0.80

### 🔴 Button border radius lệch
- Figma: `radius: 12`
- Actual: `radius: 8`
- Delta: -4px
- Suspect: lib/page/auth/login/login_page.dart:195
- Confidence: 0.85

### 🟡 (5 minor drifts...)

## Matches: 12 elements OK

## Suppressed: 3 (system UI exempts)
```

## Quy tắc CẤM

- ❌ KHÔNG flag drift < 2px (noise)
- ❌ KHÔNG kết luận "matches Figma" mà không list từng element
- ❌ KHÔNG mix logical points vs device pixels
- ❌ KHÔNG so sánh stroke/edge pixel — chỉ semantic (color hex, size, spacing)
- ❌ KHÔNG flag pure-render artifact (font smoothing, anti-aliasing)

## Workflow integration

```bash
# Em propose new command syntax
/flutter-auto-test --figma <figma_url> <screen_file>

# Internally em call:
1. Parse URL
2. mcp__plugin_figma_figma__get_design_context
3. screenshot.sh
4. vision diff
5. output report
```
