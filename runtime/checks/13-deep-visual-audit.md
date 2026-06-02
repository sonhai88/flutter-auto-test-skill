# Check 13 — Deep Visual Audit (Orchestrator)

Chạy 10 visual rules trên screenshot + report aggregated findings — catch HẾT design issues mà static audit miss.

## 10 rules em apply

| # | Rule | Catch |
|---|---|---|
| V01 | accessibility-contrast | WCAG 2.2 AA contrast fail (4.5:1 normal, 3:1 large) |
| V02 | touch-target-size | iOS HIG 44pt / Material 48dp |
| V03 | typography-hierarchy | Cùng weight/size khác role, > 5 sizes/screen |
| V04 | color-semantic-mapping | Random red/green/yellow cho non-semantic content |
| V05 | ux-flow-anti-patterns | Rate dialog too soon, raw error text, etc. |
| V06 | content-preview | Raw URL, no file icon, mid-word truncate |
| V07 | time-format-locale | MM/DD ambiguous, no relative time |
| V08 | state-coverage-visual | Empty/error/loading state quality |
| V09 | active-state-affordance | Selected item weak signal |
| V10 | dark-mode-coverage | Hardcode white bg, no dark variant |

## Workflow

### Bước 1: Setup baseline
```bash
./runtime/scripts/status-bar.sh apple   # clean 9:41
./runtime/scripts/launch-app.sh <bundle> --cold
sleep 5
```

### Bước 2: Capture states
```bash
# Light mode
./runtime/scripts/screenshot.sh --label "v13-light"

# Dark mode
xcrun simctl ui $UDID appearance dark
./runtime/scripts/launch-app.sh <bundle> --cold
sleep 5
./runtime/scripts/screenshot.sh --label "v13-dark"

# Reset
xcrun simctl ui $UDID appearance light
```

### Bước 3: Em vision-analyze theo 10 rules

For each rule:
1. Identify candidate elements
2. Measure attributes (color, size, position)
3. Apply rule criteria
4. Output finding với evidence

### Bước 4: Aggregate report

Output markdown structured:
```markdown
# Deep Visual Audit: <screen>

## Score: <0-100>

## 🔴 CRITICAL (n)
<findings with rule_id, evidence, fix>

## 🟡 SHOULD FIX (n)
...

## 💡 NICE TO HAVE (n)
...

## Per-rule summary
| Rule | Violations |
|---|---|
| V01 contrast | 3 |
| V02 touch target | 2 |
| ...
```

### Bước 5: Anti-FP filtering

Apply standard 4-gate (FP db, screen quirks, project exceptions, confidence).

## Concrete example (itg-mobile chat list)

Em đã chạy: `reports/2026-06-01/itg-mobile/_deep-visual-audit-chat-list.md`

Findings:
- 🔴 CRITICAL: 5 (rate dialog, WCAG fail × 3, semantic violation, touch target)
- 🟡 SHOULD: 8 (typography, time format, weak active, etc.)
- 💡 INFO: 6 (badge missing, divider opacity, etc.)
- Score: 52/100

## Em (Claude) prompt khi user gọi `/flutter-auto-test --visual <screen>`

```
1. Confirm sim booted + app installed
2. Setup baseline (apple status bar, cold launch)
3. Screenshot
4. For each rule V01-V10:
   - Vision analyze
   - Generate concrete findings
5. Aggregate score
6. Output report
7. Update memory per-screen
8. Prompt feedback
```

## Anti-pattern em tránh

- ❌ KHÔNG output "looks good overall" — phải list từng rule đã check
- ❌ KHÔNG flag drift < threshold (noise)
- ❌ KHÔNG flag system UI (status bar, home indicator)
- ❌ KHÔNG confuse decorative vs interactive element
- ❌ KHÔNG measure pixel mà KHÔNG note device pixel ratio
