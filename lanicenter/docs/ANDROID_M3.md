# Android — 100% Material 3 + Lani Ocean

Apple Liquid Glass does **not** exist on Android. Buyer Android ships
**Material 3** end-to-end, seeded with **Lani Ocean** brand tokens.

## Policy

| Platform | Chrome |
|----------|--------|
| **iOS 26+** | Real Apple `.glassEffect` |
| **Android** | `ThemeData(useMaterial3: true)` + `LaniM3` ColorScheme — no fake glass |

## What “100% M3” means here

- **Theme root:** `laniMaterial3Theme()` — not Forui `toApproximateMaterialTheme`
- **Color:** `ColorScheme.fromSeed` → Lani roles (`primary`, tonal `surfaceContainer*`)
- **Type:** Material 3 type scale (`Typography.material2021`) + NRT/Peshang
- **Dock:** stock `NavigationBar` + `NavigationDestination` + `Badge`
- **Buttons:** `FilledButton` / tonal / text / stadium shapes
- **Controls:** Switch, Checkbox, Radio, Slider, SegmentedButton, Chip, SearchBar
- **Chrome:** AppBar, Card, Dialog, BottomSheet, Date/Time picker, Menu
- **Motion:** InkSparkle splash + Lani page slides
- **Scroll:** hard clamp (no endless stretch)

## Color merge

- Seed: brand primary (`LaniOcean.primary` `#2563EB` for buyer)
- Surfaces: M3 tonal containers on Lani canvas `#F2F2F7` / white cards
- API: `LaniM3.light()` / `LaniM3.dark()` → `laniMaterial3Theme` / `laniApplyMaterialChrome`

## Softness

- Springs still available on kit presses (`LaniSprings` / `LaniTapScale`)
- Curves: `LaniCurves.easeOutQuint`
- No outlines — soft fill + shadow / tonal containers

## Links

- https://m3.material.io/styles/color/roles
- https://m3.material.io/components/navigation-bar
- https://docs.flutter.dev/ui/design/material
