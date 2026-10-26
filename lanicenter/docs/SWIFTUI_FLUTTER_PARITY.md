# SwiftUI test ↔ Flutter production parity

Pure SwiftUI spike lives in `ios/Runner/LaniSwiftUITest/` (launch: `./scripts/run-swiftui-test.sh`).  
**Production buyer app is Flutter** with the same Liquid Glass language via Fresnel.

| SwiftUI test | Flutter (production) |
|--------------|----------------------|
| `TabView` + jelly dock | `GlassTabBar` in `native_glass_tab_bar.dart` |
| `.glassEffect` search capsule | `LaniAppleGlassPane` + `GlassSurface` in `shop_search_row.dart` |
| Glass chips | `LaniFilterChip` / vertical switcher panes |
| Circle category wells | `LaniAppleGlassPane(circle: true)` in `circular_category_grid.dart` |
| Glass product cards | `ProductCard` → `LaniAppleGlassPane(interactive: true)` |
| Glass profile group | `LaniImpellerGlassSurface` → `LaniAppleGlassPane` |
| SF Symbols | `GlassSymbol('house.fill', fallback: …)` |

Gate: `LaniLiquidGlassGate.useRealAppleGlass` / `LaniImpellerGlassGate.nativeGlassOverride` on iOS 26+.
