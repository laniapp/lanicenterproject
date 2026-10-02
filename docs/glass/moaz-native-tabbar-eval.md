# Moaz NativeTabBar evaluation (iOS dock only)

Repo: https://github.com/moaz126/flutter_liquid_glass

## Verdict: **defer — do not adopt for product chrome**

| Criterion | Finding |
|-----------|---------|
| Platforms | **iOS only** (`UiKitView` + `UIBlurEffect`). Android requires a separate Flutter fallback. |
| vs plan | Plan wants **same iOS-26 look on Android** via Impeller — moaz splits platforms. |
| vs fresnel | Buyer already has fresnel / `LiquidGlassChannel` for **real Apple glass on iOS 26+**. |
| vs Impeller | [`liquid_glass_widgets`](https://pub.dev/packages/liquid_glass_widgets) `GlassTabBar` already ships refractive liquid indicator on Android+iOS without PlatformView. |
| Risk | Native views always paint above Flutter (z-index); MethodChannel state sync — same class of issues we hit with Kyant AndroidView. |

**Product path:** Impeller `GlassTabBar` everywhere; fresnel when `hasNativeGlass` on iOS 26+. Revisit moaz only if Impeller dock fails visual QA on a real iOS 26 device and fresnel has no tab-bar host.
