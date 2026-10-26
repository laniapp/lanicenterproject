# Flutter app + platform chrome

Buyer is a **Flutter** app. Chrome materials differ by OS:

| Platform | Chrome |
|----------|--------|
| **Android** | Exact Material 3 + Lani Ocean — [`ANDROID_M3.md`](ANDROID_M3.md) |
| **iOS 26+** | Native **SwiftUI** Liquid Glass via `UiKitView` |
| **iOS &lt; 26** | Solid Lani / M3-style (same as Android fallback) |

Do **not** use Flutter liquid-glass packages (`liquid_glass_renderer`, FakeGlass, etc.) for product chrome.

## iOS SwiftUI hosts (`ios/Runner/LaniGlassChrome/`)

| SwiftUI | Flutter | View type |
|---------|---------|-----------|
| `GlassTabBarRoot` | `NativeGlassTabBar` | `glass_tab_bar` |
| `GlassSearchRoot` | `NativeGlassSearchField` | `glass_search` |
| `GlassIconButtonRoot` | `NativeGlassIconButton` | `glass_icon_button` |
| `GlassPaneRoot` | `NativeGlassPane` | `glass_pane` |
| Sheets | `NativeGlassSheet` | method channel |

Gate: `LaniLiquidGlassGate.useRealAppleGlass` ← Runner `isLiquidGlassAvailable`
(`LANI_LIQUID_GLASS_SDK` + iOS 26+).

## Android dock

Always `LaniFabNav` → Material 3 `NavigationBar` + `NavigationDestination` + `Badge`.
