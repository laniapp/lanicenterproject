---
name: lani-motion-craft
description: Make Lani screens feel finished through pack motion and desktop structure. Do not add GSAP, Lenis, React Bits, or 21st.dev.
---

# Motion craft

The useful lesson from the motion clips is rhythm, not a new library. Lani already has the tools.

## Do not install

- Do not add `gsap`, `lenis`, `react-bits`, `21st.dev`, or a second theme.
- Flutter motion is `LaniMotion` and `LaniSpringTap` in `packages/lani_design`.
- Web motion, if a public page needs it, stays in `packages/lani_design/web/lani-ocean.css`. No scroll-hijack library.

## How a screen should feel

- Same information, quieter chrome. A desk is a table (`AdminDeskTable` in `lanicenter_admin/lib/widgets/admin_desk_table.dart`), not a phone cell list, when the window is desktop width.
- Motion is 150–280ms, ease-out or the pack spring. One fade when the desk changes. Do not stagger every row.
- Glass, rose, emerald, and Ocean come only from `LaniAppBrand`. No extra gradient, glow, or glassmorphism.
- Every new view still has loading, empty, error, filled, and a disabled submit.
