# SwiftUI test ↔ Flutter production parity

Pure SwiftUI spike lives in `ios/Runner/LaniSwiftUITest/` (launch: `./scripts/run-swiftui-test.sh`).  
**Production buyer app is Flutter.**

## Glass stack

1. **Dock (real jelly):** vendored `LoupeTabBar` from the
   [`liquid_glass_renderer` example](https://github.com/whynotmake-it/flutter_liquid_glass/tree/main/packages/liquid_glass_renderer/example/lib/bottom_bar)
   — `LiquidGlassLayer` + `LiquidGlassBlendGroup` + loupe platter. Needs Impeller + Flutter GPU.
2. **In-content panes:** Fresnel `LaniAppleGlassPane` (or solid Lani). Do **not** stack many
   independent `LiquidGlass.auto` layers over the feed — that kills refraction and FPS.

```bash
cd lanicenter
flutter run -d <ios-sim> --enable-flutter-gpu
```
