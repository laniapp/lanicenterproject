---
name: lani-design-pack
description: >-
  Use Lani Design v2 (package:lani_design 3.0.0 + Figma SoT) for every Lani
  Center app and web chrome. Buyer Ocean, supplier emerald, staff rose, POS
  indigo, support slate — iOS Liquid Glass, Android M3 solid.
---

# Lani Design Pack v2 (required)

**Visual SoT:** Figma [Lani New Design Replace](https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK/Lani-New-Design-Replace)  
**Code SoT:** [`packages/lani_design`](../../../packages/lani_design) **3.0.0**  
**Contract:** [`DESIGN_V2.md`](../../../packages/lani_design/DESIGN_V2.md) · [`DESIGN_PACK.md`](../../../packages/lani_design/DESIGN_PACK.md)

## When this skill applies

Any UI in `lanicenter/`, `lanicenter_supplier/`, `lanicenter_admin/`, `lanicenter_pos/`, `packages/lani_pos/`, `lanicenter_support/`, or web CSS under `server/public/` / `packages/lani_design/web/`.

## One chrome, forever

The buyer screen is the only layout. Every app, the website, and every new or old screen uses that chrome: canvas, white cards, search, pills, the same radius, Nunito, the dock or the same header. Do not invent a second look.

Color is the only difference. In Figma it is the **Brand** collection on [All surfaces](https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK/Lani-New-Design-Replace?node-id=56-35). `color/bg/brand`, `color/bg/brand-soft`, `color/text/brand`, and `color/bg/brand-pressed` follow the mode. Set the mode on the frame. In code the mode is `LaniAppBrand`.

| Mode | Primary |
|------|---------|
| Buyer | `#2563EB` |
| Supplier | `#0F766E` |
| Staff | `#E11D48` |
| POS | `#4F46E5` |
| Support | `#0369A1` |

## Hard rules

1. **Compose kit only** — `LaniPrimaryButton`, `LaniTextField`, `LaniPanel`, `LaniFilterChip`, sheets/toasts from pack. No app-local chrome kits.
2. **Brand via `LaniAppBrand`** — buyer Ocean `#2563EB`, supplier `#0F766E`, staff `#E11D48`, pos `#4F46E5`, support `#0369A1`. Same components. Never a separate admin, POS, or web kit.
3. **Surface nesting** — child fill **lighter** than parent (`canvas` → white cards/fields). Never darker grey wells on white; no hairline borders for contrast. See `lani-surface-nesting` rule.
4. **Platform** — iOS 26+: real SwiftUI glass (`LaniPlatformChrome.useNativeLiquidGlass` / app `NativeGlass*`). Android: solid M3. Never fake blur.
5. **Theme** — every app: `theme` + `darkTheme` + `ThemeMode.system` + `LaniAppShell(brightness: …)`.
6. **Web** — `lani-ocean.css` `--lani-*` (incl. dark media query). Map `--lc-*` / `--tb-*` 1:1.
7. **Kill-list** — run `packages/lani_design/tool/kill_list_chrome.sh` before claiming chrome migration done.

## Anti-patterns

- Raw `ElevatedButton` / `TextField` / `FilterChip` / `AlertDialog` / `showModalBottomSheet` for chrome
- Fresnel `GlassSurface` as production dock/chips
- Hardcoded brand hex outside token files
- Inventing a second design system in an app
- Darker nested fills (`#E5E7EB`, `gray5`) on lighter parents
