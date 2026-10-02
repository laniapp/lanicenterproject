# lani_design — Lani Design Pack

**Buyer-app Ocean design system** for every Lani Center product (Flutter + web).

Full pack: **[DESIGN_PACK.md](DESIGN_PACK.md)**

| Asset | Path |
|-------|------|
| Flutter kit + Forui | this package |
| DTCG tokens | [design/tokens.ocean.json](design/tokens.ocean.json) |
| Web CSS | [web/lani-ocean.css](web/lani-ocean.css) |
| New app bootstrap | [templates/flutter_app_bootstrap.md](templates/flutter_app_bootstrap.md) |
| Cursor skill | `.cursor/skills/lani-design-pack/` |

## Quick start (Flutter)

```dart
import 'package:lani_design/lani_design.dart';

MaterialApp(
  theme: laniApplyMaterialChrome(
    LaniTheme.lightTouch.toApproximateMaterialTheme(),
  ),
  localizationsDelegates: FLocalizations.localizationsDelegates,
  supportedLocales: FLocalizations.supportedLocales,
  builder: (context, child) => LaniAppShell(child: child!),
);
```

Ocean primary: **`#2563EB`**. Do not use forest/gold as brand chrome.

## Shared kit

| Kind | Widgets |
|------|---------|
| Colors | `LaniOcean`, `LaniFather`, `LaniTone` |
| Buttons | `LaniPrimaryButton`, `LaniOutlineButton`, `LaniDestructiveButton`, `LaniDualActionBar` |
| Fields | `LaniTextField`, `LaniSearchField`, `LaniFormRow` |
| Cards | `LaniPanel`, `LaniStatCard`, `LaniStatsGrid` |
| Select | `LaniSelectChip`, `LaniFilterChip`, `LaniChoiceGroup`, `LaniMenuChip` |
| Lists | `LaniMenuTile`, `LaniListRow`, `LaniSectionTitle` |
| Chrome | `LaniPage`, `showLaniToast`, `showLaniSheet`, async bodies |
| Motion | `LaniTapScale`, `LaniFadeRise`, `LaniStagger`, `LaniMotion` |

Prefer kit + Forui over app-local Material chrome.

## Web

```html
<link rel="stylesheet" href="packages/lani_design/web/lani-ocean.css" />
<button class="lani-btn">Continue</button>
```

## Theme preset note

Forui neutrals from [create.forui.dev](https://create.forui.dev) preset `aaddbc` (Nunito Sans, Lucide, Medium radius), Ocean primary in `lib/src/forui_theme/colors.dart`.
