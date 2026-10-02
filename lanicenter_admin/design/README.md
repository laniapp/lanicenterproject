# Lani Ops · Penpot design system

Source of truth for `lanicenter_admin` visuals, structured the Penpot way: **tokens → library assets → components → screens**.

**Brand primary:** Ocean blue `#2563EB` (customer L logo). Do not use forest/gold as brand primary.

## Import into Penpot

1. Open (or create) a Penpot file named **Lani Ops DS**.
2. Connect the **Penpot MCP Plugin** so Cursor can sync the canvas (optional but recommended).
3. Tokens panel → Import → choose [`tokens.json`](tokens.json) (DTCG).
4. Activate the imported set / create themes `Light` and `Dark` if prompted.

## Token groups

| Group | Role |
|-------|------|
| `color.brand.*` | Ocean `#2563EB` + soft/deep variants + sky accent |
| `color.neutral.*` | Ink, canvas, surfaces, lines |
| `color.rail.*` | Dark ops sidebar (Ocean accent) |
| `color.semantic.*` | Success / warning / danger / info |
| `fontFamilies` / `fontSizes` / `typography.*` | Sora (+ Vazirmatn for RTL) |
| `spacing.*` / `borderRadius.*` / `shadow.*` | Layout primitives |

## Flutter mapping

| Token | Code |
|-------|------|
| Ocean brand + neutrals | `package:lani_design` → `LaniOcean` / kit (`LaniPrimaryButton`, `LaniTextField`, `LaniPanel`, …) + Forui |
| App aliases | [`lib/core/theme/app_theme.dart`](../lib/core/theme/app_theme.dart) `LaniColors` / re-export |
| ThemeData | `AppTheme.light()` / `AppTheme.dark()` |
| Shell rail | [`lib/screens/shell_screen.dart`](../lib/screens/shell_screen.dart) |

## Screens to mirror in Penpot boards

1. **Foundations** — color swatches, type scale, radii, spacing ladder  
2. **Components** — Button (primary/outline/destructive), Field, Panel, Chip, Stat card, Nav item  
3. **Login** — 1440×900 board  
4. **Shell + Dashboard** — rail + KPI grid  

Keep component names slash-grouped: `Button/Primary/Default`, `Nav/Item/Active`, etc.
