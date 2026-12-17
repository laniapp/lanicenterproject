# Lani Design Pack (v2 / 3.0.0)

**Visual SoT:** [Lani New Design Replace](https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK/Lani-New-Design-Replace).  
**Code SoT:** `package:lani_design` **3.0.0**. See [`DESIGN_V2.md`](DESIGN_V2.md) for the full contract.

Use this pack for **every** Lani surface: buyer, supplier, admin, POS, support, Flutter, and web chrome.

| Item | Path |
|------|------|
| Flutter package | [`packages/lani_design`](.) · version **3.0.0** |
| Figma library | [Lani New Design Replace](https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK/Lani-New-Design-Replace) |
| Tokens (DTCG) | [`design/tokens.ocean.json`](design/tokens.ocean.json) |
| Web CSS | [`web/lani-ocean.css`](web/lani-ocean.css) |
| Platform policy | `LaniPlatformChrome` |
| Kill-list | [`tool/kill_list_chrome.sh`](tool/kill_list_chrome.sh) |
| Bootstrap | [`templates/flutter_app_bootstrap.md`](templates/flutter_app_bootstrap.md) |
| Agent skill | [`.cursor/skills/lani-design-pack/SKILL.md`](../../.cursor/skills/lani-design-pack/SKILL.md) |

---

## Brand lock (per app)

Shared neutrals + Forui chrome; **primary brand color differs by app**:

| App | `LaniAppBrand` | Primary | Notes |
|-----|----------------|---------|--------|
| Buyer | `buyer` | `#2563EB` Ocean | Customer L logo |
| Supplier | `supplier` | `#0F766E` emerald | Seller green |
| Staff / admin | `staff` | `#E11D48` rose | Not Ocean |
| POS | `pos` | `#4F46E5` indigo | Cashier (allowed for POS only) |
| Support | `support` | `#0369A1` slate blue | Support desk |

Each app passes `LaniAppBrand` into `LaniAppShell` + `LaniTheme.ofBrightness(..., brand: ...)`.

**Semantic (all apps):** danger `#DC2626`, success `#059669`, warn `#D97706`. Full dark semantics on `LaniOcean.dark*`.

**Platform:** iOS 26+ real Liquid Glass; Android solid M3 — never fake glass.

---

## Surface nesting (visibility)

**Child fills must be lighter than the parent background.** Darker wells on lighter parents look broken.

| Layer | Light fill |
|-------|------------|
| Page | `LaniOcean.canvas` `#F2F2F7` |
| Card / sheet / panel | `LaniOcean.surface` white |
| Field / search / chip / light control | `LaniOcean.fieldFill` white (lighter than canvas) |

On an already-white parent: same white + soft shadow only — **no hairline borders**, never recessed grey (`#E5E7EB` / `gray5`). Brand CTAs and text/icons are exempt from the neutral ladder.

Agent rule: [`.cursor/rules/lani-surface-nesting.mdc`](../../.cursor/rules/lani-surface-nesting.mdc).

---

## Flutter — required wiring

```dart
import 'package:lani_design/lani_design.dart';

MaterialApp(
  theme: laniApplyMaterialChrome(
    LaniTheme.lightTouch.toApproximateMaterialTheme(),
  ),
  darkTheme: laniApplyMaterialChrome(
    LaniTheme.darkTouch.toApproximateMaterialTheme(),
    dark: true,
  ),
  localizationsDelegates: FLocalizations.localizationsDelegates,
  supportedLocales: FLocalizations.supportedLocales,
  builder: (context, child) => LaniAppShell(child: child!),
  // ...
);
```

`pubspec.yaml`:

```yaml
dependencies:
  lani_design:
    path: ../packages/lani_design   # or ../../packages/lani_design
```

Thin app theme file (buyer style):

```dart
import 'package:lani_design/lani_design.dart';
export 'package:lani_design/lani_design.dart';

class LaniColors {
  static const primary = LaniOcean.primary;
  static const accent = LaniOcean.sky;
  static const background = LaniOcean.canvas;
  static const surface = LaniOcean.surface;
  static const text = LaniOcean.ink;
  static const textMuted = LaniOcean.muted;
  static const border = LaniOcean.line;
  static const danger = LaniOcean.danger;
  static const success = LaniOcean.success;
}

class AppTheme {
  static ThemeData get light =>
      laniApplyMaterialChrome(LaniTheme.lightTouch.toApproximateMaterialTheme());
  static ThemeData get dark =>
      laniApplyMaterialChrome(LaniTheme.darkTouch.toApproximateMaterialTheme(), dark: true);
}
```

---

## Kit map (buyer chrome — use these)

| Need | Use |
|------|-----|
| Primary CTA | `LaniPrimaryButton` / `FButton(variant: .primary)` |
| Secondary | `LaniOutlineButton` |
| Destructive | `LaniDestructiveButton` |
| PDP dual actions | `LaniDualActionBar` |
| Text field | `LaniTextField` / `FTextField` |
| Search entry | `LaniSearchField` |
| Panel / card | `LaniPanel` / `FCard` |
| Stats | `LaniStatCard`, `LaniStatsGrid` |
| Filters | `LaniFilterChip`, `LaniSelectChip`, `LaniChoiceGroup` |
| Menu trigger | `LaniMenuChip` |
| Lists | `LaniTgCell`, `LaniTgSection`, `LaniListRow`, `LaniMenuTile`, `LaniSectionTitle` |
| Status | `LaniStatusBadge`, `orderStatusTone` |
| Page chrome | `LaniPage`, `showLaniToast`, `showLaniSheet` (Telegram grabber by default; `framed: false` if nesting `LaniSheetFrame`) |
| Async states | `LaniLoadingBody`, empty/error helpers |
| Motion | `LaniTapScale`, `LaniFadeRise`, `LaniStagger`, `LaniMotion` |
| Press feel | `LaniTapScale` / `LaniSpringTap` on cards/tiles |

**Do not** invent app-local `BrandButton` / `AppCard` / Material `ElevatedButton` / raw `TextField` for chrome.

---

## Motion (buyer feel)

| Token | Value |
|-------|--------|
| Instant / fast / normal / slow | 90 / 180 / 280 / 420 ms |
| Dramatic / epic (featured / hero) | 560 / 720 ms |
| Curve | `easeOutCubic` / `easeInOutCubic` / `easeOutBack` (spring release) |
| Tap scale | ~0.94 spring (`LaniTapScale` / `LaniSpringTap`) |
| Entrances | `LaniFadeRise`, `LaniPopIn`, `LaniStagger`, `LaniStaggerRow` |
| Featured shell | `LaniOceanPulse` |
| Telegram-feel chrome | `LaniSpringButton`, `LaniSheetFrame`, `LaniTgCell`, `LaniTgSection`, `LaniCompactBar` |
| Haptics | `LaniMotion.lightHaptic` on selection |

Optional, 150–280ms, reduced motion duration zero: `LaniMotion.fluidEase` (`Cubic(0.22, 1, 0.36, 1)`), `LaniMotion.liquidSpring` (280ms), `LaniMotion.snappySpring` (160ms), `LaniMotion.sheetSpring` (260ms). Same objects: `LaniCurves.fluidEase`, `LaniSprings.liquidSpring`, `LaniSprings.snappySpring`, `LaniSprings.sheetSpring`. Opt-in glass: `LaniGlass.liquidBlurSigma`, `LaniGlass.specularTopBorder` (1px white), `LaniGlass.liquidElevation` (`elevationSoft`). Web: `--lani-fluid-ease`, `--lani-liquid-dur`, `--lani-snappy-dur`, `--lani-sheet-dur`, `--lani-glass-blur`, `--lani-glass-specular`, `--lani-glass-shadow`.

Respect `prefers-reduced-motion` on web.

---

## Web surfaces

Import [`web/lani-ocean.css`](web/lani-ocean.css) (or copy `:root` into storefront / admin CSS).

Map:

| CSS | Flutter |
|-----|---------|
| `--lani-primary` | `LaniOcean.primary` |
| `--lani-primary-deep` | `LaniOcean.primaryDeep` |
| `--lani-canvas` | `LaniOcean.canvas` |
| `--lani-ink` | `LaniOcean.ink` |
| Classes `.lani-btn`, `.lani-field`, `.lani-switch`, `.lani-chip` | Kit analogues |

Seller/staff panels: lock `--tb-primary` to Ocean; no multi-theme escape.

---

## New app checklist

1. Depend on `packages/lani_design`
2. Wire `LaniAppShell` + `LaniTheme` + `laniApplyMaterialChrome`
3. Copy bootstrap theme from [`templates/flutter_app_bootstrap.md`](templates/flutter_app_bootstrap.md)
4. Use kit widgets only for chrome
5. Primary `#2563EB` only
6. Web: include `lani-ocean.css` tokens
7. Do not reintroduce forest/gold/teal chrome

---

## Regenerate Forui neutrals (rare)

```bash
cd packages/lani_design
dart run forui theme create --preset aaddbc -o lib/src/forui_theme/theme.dart --force
# then re-apply Ocean primary in lib/src/forui_theme/colors.dart
```
