# Buyer bug pass — 2026-10-28

Screenshots: CleanShot 8:31 / 8:34 / 8:35 / 8:37 / 8:40 / 8:47 (iPhone 18 Pro sim).
Follow-up: CleanShot 9:33 (Rawezh phone — dark dock / light app / lag).

## Image-numbered

1. **Connection** — Auto-refresh; one full-page unloaded state + one button that fixes/reloads the whole page (not a small inline “try again” tile only).
2. **Navbar glass** — Too high; restore jelly liquid-glass iOS (was changed to solid white pill).
3. **Navbar vs Google sign-in** — Navbar covers Google sign-in; do not show navbar everywhere (hide on auth/sheets).
4. **Navbar vs Add to cart** — Same as 3 on product detail; navbar must not cover primary CTAs.
5. **Alerts** — Bugs / success / notify as alerts (toasts/dialogs), not raw inline keys like `err_phone_not_registered`.
6. **Scrolling** — Fix scroll issues (content under dock, stuck scroll, overlap).

## No images

1. **Enter animations** — Opening products/cards feels like going into the object (shared-element / hero); better motion everywhere.
2. **Perf / lag** — Best experience; kill jank.
3. **UI** — Liquid glass + Apple design consistently.

## Status

| ID | Status | Notes |
|----|--------|-------|
| 1 Connection | Fixed | Full-page unload + one Fix; auto-refresh on reconnect |
| 2 Navbar glass/height | Fixed | Thin jelly seat + Flutter brightness → SwiftUI `preferredColorScheme` |
| 3 Navbar vs Google | Fixed | Hide dock on auth sheet + non-tab routes |
| 4 Navbar vs Add to cart | Fixed | Hide dock on `/product/…` (native overlay too) |
| 5 Alerts | Fixed | `err_phone_not_registered` localized; auth → error toasts |
| 6 Scrolling | Fixed | Tighter dock reserve; dock hidden off tabs |
| N1 Enter anim | Fixed | Hero on browse/PDP; home grid skips enter anim for FPS |
| N2 Perf | Fixed | Scroll setState gone; enter anims off home; fewer Fresnel surfaces; image decode budget |
| N3 Liquid glass UI | Fixed | Real `.glassEffect` + scheme sync; system dark wired |

## Glass + dark + FPS (9:33 follow-up)

- Dock: removed opaque white-72 seat; thin ultraThin + stroke; brightness param syncs glass with Flutter (not phone system alone while Flutter was light).
- Theme: `ThemeMode.system` + `AppTheme.darkFor` + `LaniAppShell` brightness + theme-aware canvas helpers.
- FPS: no home scroll rebuild; no per-card FadeRise/Hero on home; wishlist heart isolated; hero/typewriter pause on background; solid chips for category/market/vertical; overlay update debounce.

## Verify

Release on Rawezh’s phone (`00008150-001C44110242401C`). Confirm: translucent jelly dock; system Dark → dark buyer; home scroll smooth; dock still hides on PDP/auth.
