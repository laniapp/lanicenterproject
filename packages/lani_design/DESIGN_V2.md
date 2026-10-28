# Lani Design v2 — contract (3.0.0)

**Version:** `packages/lani_design` **3.0.0**  
**Visual SoT:** [Lani New Design Replace](https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK/Lani-New-Design-Replace)  
**Code SoT:** this package (tokens + kit). Apps compose only.

## Surfaces that must pin 3.0.0

| Surface | Brand enum | Primary |
|---------|------------|---------|
| `lanicenter` | `LaniAppBrand.buyer` | Ocean `#2563EB` |
| `lanicenter_supplier` | `supplier` | Emerald `#0F766E` |
| `lanicenter_admin` | `staff` | Rose `#E11D48` |
| `lanicenter_pos` / `lani_pos` | `pos` | Indigo `#4F46E5` |
| `lanicenter_support` | `support` | Slate blue `#0369A1` |
| Web CSS | tokens in `web/lani-ocean.css` | mapped `--lani-*` |

## Platform chrome

| Platform | Policy |
|----------|--------|
| iOS 26+ | Real SwiftUI Liquid Glass (`LaniPlatformChrome.useNativeLiquidGlass`) |
| Android / web / older iOS | Solid Material 3 — **no fake glass** |

Use `LaniPlatformChrome` + app `NativeGlass*` hosts. Fresnel `GlassSurface` is not production chrome.

## Dark mode

Full semantic dark tokens on `LaniOcean.dark*` (canvas, surface, ink, muted, field, line).  
Wire every app: `theme` + `darkTheme` + `ThemeMode.system`.

## Kill-list

```bash
chmod +x packages/lani_design/tool/kill_list_chrome.sh
./packages/lani_design/tool/kill_list_chrome.sh
```

Must exit 0 before calling v2 migration done for an app tree.

## Bootstrap

See [`templates/flutter_app_bootstrap.md`](templates/flutter_app_bootstrap.md). Always:

```dart
LaniAppShell(
  brand: LaniAppBrand.buyer, // or supplier / staff / pos / support
  brightness: Theme.of(context).brightness,
  child: child,
)
```

## Figma sync

Until the generative plugin lands: export Figma variables → update `design/tokens.ocean.json` + Dart `tokens.dart` + `web/lani-ocean.css` in the same PR. Hex drift = fail review.
