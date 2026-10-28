---
name: lani-design-pack
description: >-
  Use the Lani Design Pack (buyer Ocean + Forui + lani_design kit) whenever
  building or restyling any Lani Center app, screen, widget, or web chrome.
  Apply for Flutter buyer/supplier/admin, new apps, storefront CSS, and seller/staff panels.
---

# Lani Design Pack (required)

**SoT:** buyer app design → `package:lani_design`  
**Pack guide:** [`packages/lani_design/DESIGN_PACK.md`](../../../packages/lani_design/DESIGN_PACK.md)

## When this skill applies

- Creating or editing any Lani Center UI (Flutter or web)
- Scaffolding a new Lani app
- Restyling buttons, fields, selects, switches, chips, cards, sheets, empty states
- Touching `lanicenter/`, `lanicenter_supplier/`, `lanicenter_admin/`, `lanicenter_pos/`, `server/public/site/`, seller/staff CSS, or support desk branding CSS under `lanicenter_support/`

## Hard rules

1. **Primary = Ocean `#2563EB`** only. Never forest/gold/teal/indigo as chrome primary.
2. **Flutter chrome** only from `package:lani_design` + Forui:
   - Buttons: `LaniPrimaryButton`, `LaniOutlineButton`, `LaniDestructiveButton`, `FButton`
   - Fields: `LaniTextField`, `LaniSearchField`, `FTextField`
   - Surfaces: `LaniPanel`, `FCard`
   - Filters: `LaniFilterChip`, `LaniSelectChip`, `LaniMenuChip`
   - Motion: `LaniTapScale`, `LaniFadeRise`, `LaniStagger`
3. **Do not** invent app-local button/card/input kits.
4. Wire every Flutter app with `LaniAppShell` + `LaniTheme` + `laniApplyMaterialChrome` (see pack bootstrap template).
5. **Web:** use [`packages/lani_design/web/lani-ocean.css`](../../../packages/lani_design/web/lani-ocean.css) tokens (`--lani-*`) or map `--lc-*` / `--tb-*` 1:1 to Ocean.
6. Business widgets may compose the kit; they must not invent new chrome primitives.

## New Flutter app checklist

Copy wiring from [`packages/lani_design/templates/flutter_app_bootstrap.md`](../../../packages/lani_design/templates/flutter_app_bootstrap.md):

1. Path-depend on `packages/lani_design`
2. `MaterialApp` theme from `LaniTheme` + `LaniAppShell` builder
3. Thin `LaniColors` / `AppTheme` re-export (buyer pattern)
4. Prefer kit widgets on every new screen

## Web checklist

1. Import or mirror `lani-ocean.css` `:root`
2. Buttons / inputs / switches / chips use `.lani-*` or store equivalents mapped to Ocean
3. Seller/staff: lock `--tb-primary: #2563EB`; no non-ocean theme picker

## Tokens

- Flutter: `LaniOcean` / `LaniSpace` / `LaniMotion` in `packages/lani_design`
- DTCG JSON: `packages/lani_design/design/tokens.ocean.json`
- CSS: `packages/lani_design/web/lani-ocean.css`

## Anti-patterns

- `ElevatedButton` / raw `TextField` / Material `Card` / `FilterChip` for new chrome
- Forest `#0F3D2E` or gold `#C4A35A` as brand
- Debug-looking empty circles / unstyled selects
- Per-app duplicate design systems

## Ops

Respect area path lock when editing apps. Pass `job-definition-of-done` before claiming UI chrome done. Index: `.cursor/README.md`.
