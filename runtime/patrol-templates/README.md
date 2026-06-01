# Patrol & integration_test Templates

2 mode để chạy widget-level audit (tap widget by key/text, KHÔNG cần coordinate fragile).

## Mode A — `integration_test` plain (recommend cho first audit)

**Pros**:
- ✅ Built-in Flutter SDK, không install gì
- ✅ KHÔNG touch native iOS/Android config — SAFE cho production project
- ✅ Setup 5 phút

**Cons**:
- ❌ KHÔNG tap được native dialog (iOS permission popup)
- ❌ KHÔNG press home/back native button
- ❌ KHÔNG handle WebView, native pickers

**Files cần copy**:
1. `integration-test-plain.dart.template` → `<project>/integration_test/audit_<screen>_test.dart`
2. `test_driver.dart.template` → `<project>/test_driver/integration_test.dart`
3. Update pubspec.yaml:
   ```yaml
   dev_dependencies:
     integration_test:
       sdk: flutter
   ```

**Run**:
```bash
flutter test integration_test/audit_<screen>_test.dart -d <udid>
```

## Mode B — Patrol full (xịn hơn, cần native config)

**Pros**:
- ✅ Tap native dialog (permission, biometric, etc.)
- ✅ Press home/back/recent apps
- ✅ Notification interaction
- ✅ WebView support

**Cons**:
- ❌ Cần native iOS RunnerUITests target setup
- ❌ Cần Podfile modification
- ❌ Cần Android build.gradle config
- ❌ Risk break existing build nếu setup sai

**Setup**:
1. `dart pub global activate patrol_cli`
2. Update pubspec.yaml:
   ```yaml
   dev_dependencies:
     patrol: ^3.13.0
     integration_test:
       sdk: flutter
   
   patrol:
     app_name: YourApp
     ios:
       bundle_id: com.your.app
     android:
       package_name: com.your.app
   ```
3. Follow native config guide: https://patrol.leancode.co/getting-started
   - iOS: Add RunnerUITests target trong Xcode
   - Android: Update `android/app/build.gradle`
4. Copy template `audit-screen.dart.template`

**Run**:
```bash
patrol test --target integration_test/audit_<screen>_test.dart
```

## Em đề xuất workflow

```
1. Start với Mode A (integration_test plain)
   → Widget tap work + safe setup
   → Đủ cho 80% audit case

2. Migrate Mode B (Patrol) chỉ KHI cần:
   → Test permission flow (camera, location)
   → Test push notification handling từ killed state
   → Test WebView / native picker
   → Test biometric auth

3. Cả 2 mode đều support cùng test file structure
   → Migration A → B chỉ đổi import + helper API
```

## Real-world example (itg-mobile)

Em đã setup Mode A cho `itg-mobile`:
- `integration_test/audit_demo_test.dart`
- `test_driver/integration_test.dart`
- pubspec.yaml updated

Test catches 2 things:
1. App launches without crash
2. Number of Text widgets at startup > 0
