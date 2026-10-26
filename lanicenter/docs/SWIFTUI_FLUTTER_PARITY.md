# SwiftUI test ↔ Flutter production parity

Pure SwiftUI spike lives in `ios/Runner/LaniSwiftUITest/` (launch: `./scripts/run-swiftui-test.sh`).  
**Production buyer app is Flutter.**

## Glass stack (trial order)

1. **`liquid_glass_renderer`** ([whynotmake-it](https://github.com/whynotmake-it/flutter_liquid_glass/tree/main/packages/liquid_glass_renderer)) — Impeller + Flutter GPU (`FLTEnableFlutterGPU`). iOS 27-style refraction / frost / glint. See `wnm_liquid_glass.dart` + `NativeGlassTabBar`.
2. **Fresnel** — fallback Apple-native glass panes when WNM is off.
3. **Solid Lani / M3** — Android/web when neither path applies.

| Surface | Flutter |
|---------|---------|
| Jelly dock | `LiquidGlassLayer` + capsule in `native_glass_tab_bar.dart` |
| Search / bell | `WnmLiquidGlass.capsule` / `.circle` |
| Category wells | `WnmLiquidGlass.circle` |
| Product cards | `WnmLiquidGlass.rounded` |

Run with GPU (also set in `Info.plist`):

```bash
cd lanicenter
flutter run -d <ios-sim> --enable-flutter-gpu
```
