# Rule V10 — Dark Mode Coverage

iOS 13+ và Android 10+ support system dark mode. App KHÔNG support = bad UX 4pm-7am.

## Detection

```bash
# Toggle dark mode trên simulator
xcrun simctl ui $UDID appearance dark

# Cold launch app + screenshot
./runtime/scripts/launch-app.sh com.app --cold
sleep 3
./runtime/scripts/screenshot.sh --label dark-mode

# Vision compare:
# - Background: should be dark (#0F0F0F-#1C1C1E range)
# - Text: should be light (#FFFFFF-#E5E5EA)
# - Brand color: may stay same hoặc shift
```

## Anti-patterns

### 10.1 Background hardcode white
```dart
// BAD
Scaffold(backgroundColor: Colors.white)

// FIX
Scaffold(backgroundColor: Theme.of(context).scaffoldBackgroundColor)
// OR with dark theme:
Scaffold() // uses theme automatically
```

### 10.2 Text color hardcode black
```dart
// BAD
Text("Hello", style: TextStyle(color: Colors.black))

// FIX
Text("Hello")  // uses theme.textTheme
// or explicit
Text("Hello", style: Theme.of(context).textTheme.bodyMedium)
```

### 10.3 Image asset không có dark variant
```
assets/icon_chat.png         → tối khó nhìn trong dark mode
assets/icon_chat_dark.png    → cần variant
```

Fix:
```dart
Image.asset(
  Theme.of(context).brightness == Brightness.dark
    ? 'assets/icon_chat_dark.png'
    : 'assets/icon_chat.png',
)
```

### 10.4 Shadow opacity inappropriate cho dark
Shadow đen trên bg đen = invisible.
**FIX**: trong dark mode, shadow nên alpha .6 hoặc dùng border thay shadow.

### 10.5 Status bar style không adapt
```dart
// BAD: hardcode
SystemUiOverlayStyle(statusBarIconBrightness: Brightness.dark)

// FIX: derive from theme
SystemUiOverlayStyle(
  statusBarIconBrightness:
    Theme.of(context).brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark,
)
```

## Severity

| Issue | Severity |
|---|---|
| App KHÔNG support dark mode | WARN (if iOS 13+) |
| Background hardcode trong dark mode | ERROR |
| Text invisible (low contrast) trong dark mode | ERROR |
| Image asset no dark variant | INFO |
| Shadow invisible dark mode | INFO |

## Concrete (itg-mobile)

Em quick test:
```bash
xcrun simctl ui BCE7D895 appearance dark
./launch-app.sh com.wssv.itg.stg --cold
sleep 5
./screenshot.sh --label dark-mode-check
```

→ Predict: itg-mobile dùng hardcode `Colors.white` cho bg → dark mode sẽ vẫn white = chói. Confirm vision check.

## Theme setup pattern

```dart
MaterialApp(
  theme: ThemeData.light().copyWith(
    primaryColor: AppColors.brand,
    scaffoldBackgroundColor: Color(0xFFF4F0FD),
    textTheme: TextTheme(/* ... */),
  ),
  darkTheme: ThemeData.dark().copyWith(
    primaryColor: AppColors.brand,  // brand stay same
    scaffoldBackgroundColor: Color(0xFF0F0F0F),
    textTheme: TextTheme(/* light text colors */),
  ),
  themeMode: ThemeMode.system,  // follow OS preference
)
```
