# Lani Design System — one place for every UI type

**Rule:** Apps (buyer / supplier / admin / POS) **never** hand-roll buttons,
cards, sheets, dialogs, fields, badges, steppers, or chrome. They compose
widgets from `package:lani_design`.

**Perfect-correction contract:** see [`DESIGN_PERFECT.md`](./DESIGN_PERFECT.md)
(tokens, contrast, sheet hug, safe-area, definition of done).

## Where things live

| Type | API |
|------|-----|
| **Theme / M3** | `laniMaterial3Theme`, `LaniM3`, `laniApplyMaterialChrome` |
| **Tokens** | `LaniOcean`, `LaniBrandTokens`, `LaniSpace` (`fieldFill`) |
| **Surfaces** | `LaniSurfaces`, `LaniPanel`, `LaniChoiceCard` |
| **Buttons** | `LaniPrimaryButton`, `LaniSecondaryButton`, `LaniDestructiveButton`, `LaniOutlineButton`, `LaniSpringButton`, `LaniDualActionBar`, `LaniDialogActions` |
| **Fields** | `LaniTextField`, `LaniSearchField`, `LaniSwitch`, `LaniSwitchTile` |
| **Lists / tiles** | `LaniListRow`, `LaniMenuTile`, `LaniFilterChip`, `LaniStatusBadge` |
| **Sheets** | `showLaniSheet`, `showLaniFormSheet*`, `LaniSheetFrame`, `laniSheetBottomInset` |
| **Dialogs** | `showLaniConfirmDialog`, `showLaniMessageDialog`, `showLaniGlassConfirm` |
| **Quantity** | `LaniQuantityStepper`, `showLaniQuantitySheet` |
| **Page steps** | `LaniProgressSteps` |
| **Toast** | `showLaniToast`, `showLaniErrorToast` |
| **Motion** | `LaniMotion`, `LaniSprings`, `LaniTapScale`, `LaniFadeRise`, `LaniScrollPhysics` |
| **Nav chrome** | App uses `NavigationBar` themed via `navigationBarTheme` |

## Do / don’t

- **Do** import `package:lani_design/lani_design.dart` (or app `app_theme.dart`).
- **Do** add new shared widgets under `packages/lani_design/lib/src/kit/` or `chrome/`.
- **Don’t** `AlertDialog` / raw `ElevatedButton` / custom `Container` CTAs in screens.
- **Don’t** duplicate primary/secondary colors — use tokens.
- **Don’t** `framed: false` unless the child *is* already a single `LaniSheetFrame`.

Android = solid Material 3 + Lani Ocean. iOS 26+ may use real Apple glass via gates.
