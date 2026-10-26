# Flutter app + native SwiftUI Liquid Glass (iOS)

Buyer stays a **Flutter** app. On **iOS 26+**, chrome is **SwiftUI** hosted via
`UiKitView` platform views (real Apple `.glassEffect`).

## Native components (`ios/Runner/LaniGlassChrome/`)

| SwiftUI | Flutter host | View type |
|---------|--------------|-----------|
| `GlassTabBarRoot` | `NativeGlassTabBar` | `glass_tab_bar` |
| `GlassSearchRoot` | `NativeGlassSearchField` | `glass_search` |
| `GlassIconButtonRoot` | `NativeGlassIconButton` | `glass_icon_button` |
| `GlassPaneRoot` | `NativeGlassPane` | `glass_pane` |
| Sheets | `NativeGlassSheet` | method channel |

Gate: `LaniLiquidGlassGate.useRealAppleGlass` ← Runner `isLiquidGlassAvailable`
(`LANI_LIQUID_GLASS_SDK` + iOS 26+).

Android / older iOS → solid Lani / M3 (no FakeGlass docks).
