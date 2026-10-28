# Platform chrome policy

## Rule

| Platform | What Lani ships |
|----------|-----------------|
| **iOS 26+** (Xcode 26 + `LANI_LIQUID_GLASS_SDK`) | **Real** Apple Liquid Glass — SwiftUI `.glassEffect` via `UiKitView` |
| **iOS &lt; 26** | Solid Lani / Material 3–style chrome (no fake glass) |
| **Android** | **Exact Material 3** + Lani Ocean — see [`ANDROID_M3.md`](ANDROID_M3.md) |

Apple Liquid Glass is an Apple OS material. It **cannot** exist on Android.
Do not ship Flutter shader “jelly”, FakeGlass, or milky `BackdropFilter` as product chrome.

Gate: `LaniLiquidGlassGate` / `LaniImpellerGlassGate`  
→ `useRealAppleGlass` / `useGlassChrome` **only** on iOS 26+.

---

## iOS — SwiftUI native (Flutter hosts)

### Official Apple

1. [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
2. [Applying Liquid Glass to custom views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)
3. [Meet Liquid Glass — WWDC25](https://developer.apple.com/videos/play/wwdc2025/219/)

### Lani code map

- Runner: `ios/Runner/LaniGlassChrome/` (tab, search, icon, pane, sheets)
- Flag: `SWIFT_ACTIVE_COMPILATION_CONDITIONS = LANI_LIQUID_GLASS_SDK`
- Flutter hosts: `lib/widgets/native_glass/`
- Parity notes: [`SWIFTUI_FLUTTER_PARITY.md`](SWIFTUI_FLUTTER_PARITY.md)

Expect debug: `chrome=ios-swiftui-native` (or gate `ios-native-apple-glass`).

---

## Android — Material 3 only

Stock M3 components seeded with Ocean — **not** a glass clone.

| Piece | Where |
|-------|--------|
| Theme | `laniMaterial3Theme` / `AppTheme.lightFor` |
| Dock | `LaniFabNav` → `NavigationBar` |
| Surfaces | `surfaceContainer*`, Cards, Chips, SearchBar |
| Gate label | `android-solid-lani-design` |

Checklist: [`ANDROID_M3.md`](ANDROID_M3.md).

---

## Dead for buyer product chrome

- `liquid_glass_renderer` / vendored LoupeTabBar
- Impeller FakeGlass sold as “iOS Liquid Glass on Android”
- Kyant Compose platform views as storefront chrome

`liquid_glass_flutter` catalog remains a **lab** screen only — not dock/search chrome.
