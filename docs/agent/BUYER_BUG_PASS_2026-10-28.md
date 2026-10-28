# Buyer bug pass — 2026-10-28

Screenshots: CleanShot 8:31 / 8:34 / 8:35 / 8:37 / 8:40 / 8:47 (iPhone 18 Pro sim).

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
| 2 Navbar glass/height | Fixed | Dock band 92; less bottom pad; native glass path kept |
| 3 Navbar vs Google | Fixed | Hide dock on auth sheet + non-tab routes |
| 4 Navbar vs Add to cart | Fixed | Hide dock on `/product/…` (native overlay too) |
| 5 Alerts | Fixed | `err_phone_not_registered` localized; auth → error toasts |
| 6 Scrolling | Fixed | Tighter dock reserve; dock hidden off tabs |
| N1 Enter anim | Fixed | `enableHero: true` on home + catalog cards |
| N2 Perf | Partial | Hero + less overlay thrash; deeper lag pass later |
| N3 Liquid glass UI | Partial | Native glass restored/tightened; full-app glass = ongoing |

## Verify

Hot restart iOS sim (profile/debug). Confirm: no dock on PDP/auth; glass capsule lower; home Fix button; toasts on bad phone.
