# Lani Design — Perfect Correction Contract

**Goal:** One professional, Material 3 + Lani Ocean design system. Every
button, field, card, sheet, dialog, chip, stepper, badge, and placement
rule lives in `packages/lani_design`. Apps only compose.

## Non‑negotiables

1. **Exact Material 3** — every component matches https://m3.material.io/
   (color roles, shapes, nav pills, expressive sliders, soft fills).
2. **No hand-rolled chrome** in app screens (no raw `FilledButton` /
   `AlertDialog` / `showModalBottomSheet` / custom CTA `Container`s).
3. **No outlines** — soft fill + shadow only (`LaniSurfaces`); selected =
   `secondaryContainer` pill (M3), never a stroke.
4. **Tokens only** — never hardcode `Color(0xFF…)` for brand/ink/danger
   when a token / ColorScheme role exists.
5. **Sheets hug content** by default (`showLaniFormSheet` / confirms).
   Long forms opt into `forceFill: true`.
6. **Grey pill** (`LaniAppleGrabber`) on every sheet via `framed: true`
   or `LaniSheetFrame`.
7. **Safe bottom** via `laniSheetBottomInset` / viewPadding — never flush
   against the gesture bar.
8. **RTL-first** — DialogActions secondary→primary order; LTR for qty /
   phone digits only.
9. **Android = solid M3 + Ocean.** No fake Liquid Glass. Real glass only
   behind Impeller/iOS gates.

## Color (buyer Ocean)

| Role | Token | Hex |
|------|-------|-----|
| Primary | `LaniOcean.primary` | `#2563EB` |
| Primary deep | `primaryDeep` | `#1D4ED8` |
| Soft / Soft2 | `primarySoft` / `primarySoft2` | `#EFF6FF` / `#DBEAFE` |
| Canvas | `canvas` | `#F2F2F7` |
| Surface | `surface` | `#FFFFFF` |
| Field fill | `fieldFill` | `#FFFFFF` (lighter than canvas; never darker wells) |
| Ink / muted | `ink` / `muted` | black / `#3C3C43` family |
| Danger / success / warning | `danger` / `success` / `warning` | kit |

**Buttons**

- Primary → solid primary + glow (`LaniPrimaryButton` / `LaniSpringButton`)
- Secondary / Cancel → `primarySoft2` fill + primary text
- Destructive → danger fill (`LaniDestructiveButton`)
- Never twin solid blues for confirm + cancel

**Fields**

- Opaque `fieldFill`, soft shadow, no border, pill (single-line) / 16r multi
- Always under Material (kit wraps TextField)

## Spacing (`LaniSpace`)

`xxs2 xs4 sm8 md12 lg16 xl20 xxl24 xxxl32 huge48`

- Page gutter: `lg`–`xl`
- Field gap: `LaniFieldGap` (= 10)
- Sheet action bottom: `laniSheetBottomInset(breath: 8)`
- Shell tab content bottom: soft `10` (dock owned by shell Column)

## Component map (only these)

| Need | API |
|------|-----|
| Primary / secondary / danger | `LaniPrimaryButton`, `LaniSecondaryButton`, `LaniDestructiveButton` |
| Dual footer | `LaniDialogActions`, `LaniDualActionBar` |
| Field / search / switch | `LaniTextField`, `LaniSearchField`, `LaniSwitchTile` |
| Card / panel / choice | `LaniPanel`, `LaniSurfaces.card`, `LaniChoiceCard` |
| Sheet | `showLaniSheet`, `showLaniFormSheet*` |
| Confirm / message | `showLaniConfirmDialog`, `showLaniMessageDialog` |
| Qty | `LaniQuantityStepper`, `showLaniQuantitySheet` |
| Page steps | `LaniProgressSteps` |
| Soft linear progress | `LaniSoftProgress` |
| Slider / range | `LaniSlider`, `LaniRangeSlider` (M3 Expressive) |
| List row / chip / badge | `LaniListRow`, `LaniMenuTile`, `LaniFilterChip`, `LaniStatusBadge`, `LaniCountBadge` |
| Separator | `LaniDivider` |
| Motion / scroll | `LaniTapScale`, `LaniFadeRise`, `LaniScrollPhysics` |

## Placement rules

- **Short sheet** (qty, confirm, exit): hug content, `mainAxisMaxRatio` ≤ 0.4
- **Payment / auth**: framed kit sheet; content may fill ≤ 0.88
- **Checkout footer**: one bottom inset source (viewPadding), kit actions
- **Profile / home lists**: kit menu tiles; no decorative quick-grids unless kit

## Definition of done

- [x] Zero Material button/dialog primitives in buyer `lib/`
- [x] Critical `framed: false` sheets migrated to kit frame
- [x] Opaque fields (`fieldFill`) + visible secondary cancel
- [x] Form sheets hug content (no half-screen void)
- [x] Compare entry points removed
- [x] Compare route + screen + tray provider removed
- [x] Soft scroll rails / PDP / following / profile on `LaniScrollPhysics`
- [x] InkWell chrome → kit spring taps (classified banner, tracking, payment copy, gallery)
- [x] AI / home tabs / hero CTAs on kit
- [x] Support-chat specialty colors fully tokenized
- [x] Ocean hardcodes swept (danger/primary/rail/canvas/star/slate/…)
- [x] Soft-fill cards (variations/MOQ/AI/support/search) — no rim strokes
- [x] Residual outline chrome swept (auth Google/segment/brands, category
      filter, source badge, support header/composer, search glass focus)
- [x] RTL back + directional alignments (PDP, edit profile, collections, gallery)
- [x] Page / nav / status chrome unified on `LaniOcean.canvas` (no white↔grey seams)
- [x] Chip/compact unselected = `fieldFill`; classified pages on canvas; vertical soft fills
- [x] Classified hero CTA contrast (white chip + accent ink on brand banner)
- [x] Profile grouped cards → soft `LaniSurfaces.card` (no rim / fake glass)
- [x] Checkout page steps → kit `LaniProgressSteps` (no hand-rolled bars)
- [x] Portrait lock (Flutter + AndroidManifest + iOS Info.plist)
- [x] Map pin picker chrome → kit bar/buttons/canvas (no Material FilledButton)
- [x] Support header + composer on canvas (no white dock seams under LaniPage)
- [x] Remove leftover Compare deep-link pathPrefixes; add `/ai` + `/notifications`
- [x] Rename glassCard/glassSheet → panel/sheet (solid Ocean; no fake glass API)
- [x] Progress indicators → kit `FCircularProgress` (no Material CircularProgressIndicator)
- [x] Count/dot badges → kit `LaniCountBadge` (nav/cart/filter; no Material Badge)
- [x] Separators → kit `LaniDivider` (settings/auth/cart/checkout/addresses)
- [x] Dropzone → soft fill + spring tap (no rim stroke / InkWell)
- [x] Flash strip header + StatCard → soft fill / spring tap (no rim / InkWell)
- [x] Order tracking icons → FLucide + Ocean onPrimary (no Material Icons/white hardcodes)
- [x] Auth fallbacks + kit search/camera/flame → FLucide (no Material Icons)
- [x] PDP wishlist/share + scroll-top → FLucide (no CupertinoIcons)
- [x] Loyalty / following / addresses / wishlist / orders / RE / confirm dialog verified soft kit chrome on Pixel_10
- [x] Apple kit search + segment fill → FLucide / Ocean surface (no CupertinoIcons / Colors.white)
- [x] Supplier storefront dual CTAs + product grid verified soft on Pixel_10
- [x] Cart quantity sheet hug + dual actions verified soft on Pixel_10
- [x] Auth sheet (guest) + PDP qty sheet always (Alibaba-style; seed qty=1) soft on Pixel_10
- [x] Overlay/CTA whites → `LaniOcean.onPrimary` (profile pencil, filter value chip)
- [x] Zero Material `Icons.*` in buyer — review stars → FLucide; hero/deals/sponsored/collections/PDP onPrimary
- [x] Category tile palette Ocean-only (drop muted/ink2 greys) — uniform soft-blue circles on Pixel_10
- [x] Settings + checkout-gated auth sheet re-verified soft kit chrome on Pixel_10
- [x] Kit `LaniPrimaryIconButton` — product-card + CTAs migrated; browse grid verified on Pixel_10
- [x] Support chat empty + composer soft fill verified on Pixel_10
- [x] `LaniPrimaryIconButton` extended (busy/radius) → support/AI send + edit-profile camera
- [x] Filter sheet (chips/fields/slider/apply) soft kit chrome verified on Pixel_10
- [x] Kit `LaniRangeSlider` — filter price range migrated off hand-rolled SliderTheme
- [x] Confirm dialog (clear-cache) soft dual actions RTL verified on Pixel_10
- [x] Profile edit badge → `LaniPrimaryIconButton` (no rim); timeline nodes soft-fill (no Border.all)
- [x] Media/overlay blacks → `LaniOcean.ink` (sponsored/collections/qty/checkout scrim)
- [x] Residual `Border.all` only intentional (filter swatches, album, language flags)
- [x] Variant picker + notifications leading → `LaniSurfaces.panel/compact` (no hand-rolled glow)
- [x] Settings / profile / support / order / search icon boxes → `LaniSurfaces.compact`/`chip`
- [x] Gallery / video / FIB toolbar / TOTP QR → Ocean ink + onPrimary / surface (no Colors.black*/white)
- [x] Album viewer chrome + shimmer + FIB WebView bg → Ocean tokens (intentional soft rim kept)
- [x] Checkout busy card + FIB toolbar → `LaniSurfaces.card` / soft elevation (no Material elevation)
- [x] Cart trust strip icons → `LaniSurfaces.compact` soft boxes
- [x] Kit `LaniSoftProgress` — free-ship / FIB / force-update off Material LinearProgressIndicator
- [x] Search screen field → kit `LaniSearchField` (opaque Ocean surface; no hand-rolled TextField)
- [x] Kit `LaniSearchField` → `LaniSurfaces.searchField` soft fill (no glass wrapper)
- [x] Home shop search row + bell → `LaniSurfaces.searchField` / soft circle (no glass)
- [x] Kit `LaniAppleGlassPane` Android solid → soft fill + elevationSoft (no Border.all rim)
- [x] Deals list row + countdown banner → `LaniSurfaces.panel` / `banner`; categories/onboarding soft lifts
- [x] Kit glass bar/dock + cart checkout footer → soft fill/shadow (no hairline Border)
- [x] Kit impeller dock → soft fill + `LaniCountBadge` (no rim strokes)
- [x] Material chrome InputDecoration → BorderSide.none (no focus/error outline rings)
- [x] Orders status leading → soft elevationSoft lift
- [x] Share-app l10n → real newlines + URL on own line (no literal `\n` / bidi smash)
- [x] Kit toast → soft surface fill (no hairline); brand lockup glyphs → onPrimary
- [x] Material switch/checkbox → soft fill, BorderSide.none (no outline chrome)
- [x] Timeline/star muted → Ocean muted soft (not border token)
- [x] Material bottomSheet dragHandle → soft containerHighest (not outline line)
- [x] Kit `LaniSecondaryButton` → elevationSoft soft lift
- [x] PDP discount badge + content sheet → `LaniSurfaces.elevationSoft`
- [x] Kit icon CTA / text field / impeller dock / marketplace banner → elevationSoft
- [x] Kit `LaniDestructiveButton` → elevationSoft
- [x] Kit glass primary CTA → elevationSoft (no colored fringe glow)
- [x] Kit `LaniSearchField` idle → elevationSoft; focus → soft primary tint lift
- [x] Sheet frame / apple glass tab / segmented pill → elevationSoft
- [x] `LaniSurfaces` banner/mediaShell/panel/sheet → elevationSoft only
- [x] `LaniSurfaces.elevation` ≡ `elevationSoft` (single soft lift token)
- [x] `LaniGlass.elevation*` → `LaniSurfaces.elevationSoft`
- [x] Forui focusedOutline transparent; borderWidth 0.5 (Divider assert-safe); apple floatShadow → elevationSoft
- [x] Material dialogTheme elevation 0 (sheets own soft lift)
- [x] Material FAB/card/sheet elevations → 0 (kit soft lifts only)
- [x] Kit `LaniDivider` → soft mutedSoft (not outline line token)
- [x] Kit `LaniSearchField` always elevationSoft (focus via icon tint only)
- [x] Material appBar scrolledUnderElevation 0; dividerTheme soft muted
- [x] Material snackBar/menu/popupMenu elevations → 0
- [x] Buyer `Border.all` leftovers intentional only (language_flag / album rim / filter swatches)
- [x] Vertical chips + PDP variant thumbs → elevationSoft only (no selected accent fringe glow)
- [x] Kit `LaniAppleMaterials.glassElevation` → soft elevationSoft token (no heavy 48px fringe)
- [x] Material sliderTheme → M3 Expressive (`year2023: false`, 16px gapped track,
      `HandleThumbShape`, tick marks) — matches m3.material.io/components/sliders
- [x] Kit `LaniRangeSlider` → M3 Expressive gapped range track + handle thumbs
- [x] Kit `LaniSlider` → M3 Expressive single-value gapped track + handle thumb
- [x] Material progressIndicatorTheme → M3 Expressive (`year2023: false`, trackGap)
- [x] Kit `LaniSoftProgress` → M3 Expressive track gap + 4px height
- [x] Material NavigationBar height → 80 (M3 standard)
- [x] Buyer `LaniFabNav.barHeight` → 80 (matches M3 NavigationBar)
- [x] Material chipTheme → stadium soft-fill M3 filter/assist chips
- [x] `LaniM3` shape radii → m3.material.io shape scale (8/12/16/28)
- [x] `LaniM3` ColorScheme → `DynamicSchemeVariant.fidelity` + M3 surface
      containers (not flattened canvas) — m3.material.io/styles/color
- [x] NavigationBar / Rail indicator → `secondaryContainer` selected pill
      (m3.material.io navigation)
- [x] Buyer `LaniFabNav` → theme `secondaryContainer` pill + onSecondaryContainer
- [x] TabBar → soft secondaryContainer pill indicator (not underline)
- [x] SegmentedButton → stadium + secondaryContainer selected
- [x] Kit `LaniSurfaces.chipM3` / `compactM3` → secondaryContainer selected
- [x] Kit `LaniSelectChip` → ColorScheme secondaryContainer / onSecondaryContainer
- [x] Buyer vertical switcher → M3 stadium + secondaryContainer for Ocean selected
- [x] Dialog / sheet / drawer / nav-drawer themes → M3 soft fill, no outline
- [x] SearchBar + SearchView + DropdownMenu + MenuButton → M3 soft surfaces
- [x] Kit `LaniSearchField` → ColorScheme surfaceContainerLowest
- [x] Kit `LaniPanel` / `LaniChoiceCard` → cardM3 / groupedSectionM3 roles
- [x] Hero carousel → 16dp corners + secondaryContainer dots
- [x] DatePicker / TimePicker themes → M3 soft fill, range/today pills, no outline
- [x] Menu / PopupMenu → soft surface, zero elevation/shadow
- [x] Kit `LaniPrimaryIconButton` → ColorScheme primary / onPrimary
- [x] Kit `LaniSecondaryButton` → secondaryContainer tonal (M3 filled tonal)
- [x] Kit `LaniDestructiveButton` → ColorScheme error / onError
- [x] Kit `LaniTextField` → surfaceContainerHighest filled, no outline
- [x] Kit `LaniSoftProgress` / `LaniProgressSteps` → ColorScheme track roles
- [x] Kit `LaniSwitchTile` → onSurface / onSurfaceVariant
- [x] Kit panels/stats/section/dropzone → ColorScheme onSurface roles
- [x] Confirm/message sheets + qty stepper → onSurfaceVariant / chipM3
- [x] `LaniTgCell` / sheet chrome → ColorScheme list roles + soft divider
- [x] Form sheet action bar → surfaceContainerLowest
- [x] Marketplace bar / flash strip → ColorScheme search + soft fills
- [x] Buyer screens/widgets → textMuted/text/ink/muted → ColorScheme roles
- [x] Buyer Surfaces chip/card/compact → chipM3/cardM3/compactM3
- [x] Buyer `color: LaniColors.primary` → ColorScheme.primary
- [ ] Remaining density / carousel media polish vs m3.material.io
- [ ] Device install + visual sign-off (user) — never PRO_M2/IPTV
