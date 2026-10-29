# Real iOS Liquid Glass (hybrid)

Buyer iOS uses **Apple Liquid Glass** (iOS 26+) via SwiftUI platform views when
built with Xcode 26+. Android stays on solid Lani / Material 3 design.

## Status (enabled)

`LANI_LIQUID_GLASS_SDK` is **on by default** in:

- `ios/Flutter/Debug.xcconfig`
- `ios/Flutter/Release.xcconfig`
- `ios/Flutter/Profile.xcconfig`
- Runner target `SWIFT_ACTIVE_COMPILATION_CONDITIONS` (Debug / Release / Profile)

## Requirements for *real* glass at runtime

| Need | Notes |
|------|--------|
| macOS | Required to compile iOS |
| **Xcode 26+** | Ships the iOS 26 SDK with `View.glassEffect` |
| iOS 26+ device/simulator | Runtime for real material |

Without Xcode 26, this project **will not compile** (by design — flag is on).
Temporarily remove `LANI_LIQUID_GLASS_SDK` from the xcconfigs / pbxproj to get a
frost-only (`.ultraThinMaterial`) build on older Xcode.

## Build on Mac

```bash
cd lanicenter
flutter pub get
cd ios && pod install && cd ..
flutter build ios --release   # or open ios/Runner.xcworkspace in Xcode 26
```

CI: `.github/workflows/ios-liquid-glass.yml` (prefers Xcode 26; frost fallback if missing).

## Flutter bridge

| Piece | Path |
|-------|------|
| Gate | `lib/widgets/native_glass/lani_liquid_glass_gate.dart` → `useRealAppleGlass` |
| Channel / availability | `lib/widgets/native_glass/liquid_glass_channel.dart` |
| Tab bar | `NativeGlassTabBar` → SwiftUI `GlassEffectContainer` + `.glassEffect(.regular.interactive(), in: .capsule)` overlay (jelly pill); Android `LaniFabNav` (M3) |
| Search | `NativeGlassSearchField` → `glass_search` |
| Icon buttons | `NativeGlassIconButton` → `glass_icon_button` when `symbol` set |
| Panes | `NativeGlassPane` → `glass_pane` |
| Sheets | `NativeGlassSheet`; variations via `preferGlassSheetChrome` |

## Native sources

`ios/Runner/LaniGlassChrome/` — plugin, tab, search, panes, icons, sheets, `.glassEffect`.

Android policy: [`docs/ANDROID_M3.md`](../docs/ANDROID_M3.md).

## Runtime matrix

1. **Android** — solid Lani / Material 3 chrome (no Liquid Glass fakes).
2. **iOS &lt; 26** with SDK flag — native frost fallback (`.ultraThinMaterial`) in Swift hosts.
3. **iOS 26+** with SDK flag — real Liquid Glass on tab / icons / native sheets.

See also: `docs/LIQUID_GLASS_BOTH.md`, `docs/ANDROID_LIQUID_GLASS.md`.
