# Lani Design Pack

**Source of truth:** buyer app (`lanicenter/`) visual language, extracted into `package:lani_design`.

Use this pack for **every** Lani Center surface: buyer, supplier, admin, Flutter, and web chrome.

| Item | Path |
|------|------|
| Flutter package | [`packages/lani_design`](.) |
| Figma library | [Lani Design System](https://www.figma.com/design/WFrwLxfL9iIOJw94cRCrX1) (Cover · Color · Space · Type · Kit · Desktop Chrome) |
| Ocean tokens (DTCG) | [`design/tokens.ocean.json`](design/tokens.ocean.json) |
| Web CSS variables | [`web/lani-ocean.css`](web/lani-ocean.css) |
| New Flutter app wiring | [`templates/flutter_app_bootstrap.md`](templates/flutter_app_bootstrap.md) |
| Cursor agent skill | [`.cursor/skills/lani-design-pack/SKILL.md`](../../.cursor/skills/lani-design-pack/SKILL.md) |

---

## Brand lock (per app)

Shared neutrals + Forui chrome; **primary brand color differs by app**:

| App | Primary | Notes |
|-----|---------|--------|
| **Buyer** (`lanicenter`) | `#2563EB` Ocean | Customer L logo |
| **Supplier** (`lanicenter_supplier`) | `#0F766E` emerald/teal | Seller green (launcher match) |
| **Staff / admin** (`lanicenter_admin`) | `#E11D48` dynamic rose | Not Ocean, not indigo/purple |

Each app passes `LaniAppBrand` into `LaniAppShell` + `LaniTheme.ofBrightness(..., brand: ...)`.

| Token | Buyer | Supplier | Admin |
|-------|-------|----------|-------|
| Primary deep / press | `#1D4ED8` / `#1E40AF` | `#0D9488` / `#115E59` | `#BE123C` / `#9F1239` |
| Soft fills | `#EFF6FF` / `#DBEAFE` | `#F0FDFA` / `#CCFBF1` | `#FFF1F2` / `#FFE4E6` |
| Accent | `#0EA5E9` sky | `#14B8A6` teal | `#FB7185` rose |

**Semantic (all apps):** danger `#DC2626`, success `#059669`, warn `#D97706`. Ink/canvas/surface shared slate neutrals.

**Forbidden as staff primary:** indigo/purple `#4F46E5`. Product logo marks may differ; **UI chrome** uses the app brand above.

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
