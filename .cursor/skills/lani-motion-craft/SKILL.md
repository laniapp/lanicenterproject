---
name: lani-motion-craft
description: Use the installed UI UX Pro Max skills plus Lani Design. Brand colors stay the Lani pack.
---

# Motion craft

Installed skills (do not delete them):

- `.cursor/skills/gsap-core/`, `gsap-timeline/`, `gsap-scrolltrigger/`, `gsap-performance/` — official GSAP, HTML only
- `.cursor/skills/lani-professor/` — what wins when skills disagree

- `.cursor/skills/ui-ux-pro-max/` — design search, including the GSAP domain
- `.cursor/skills/design/`, `design-system/`, `ui-styling/`, `brand/`, `banner-design/`, `slides/`

Sources the user named:

- GSAP: https://github.com/greensock/GSAP
- Lenis: https://github.com/darkroomengineering/lenis
- React Bits: https://github.com/DavidHDev/react-bits
- 21st.dev: https://21st.dev

## Which tool runs where

- Flutter apps (`lanicenter`, `lanicenter_admin`, `lanicenter_supplier`, `lanicenter_pos`) use `package:lani_design` and `LaniMotion`. Do not import GSAP, Lenis, or React Bits into Dart.
- A React or HTML page may use GSAP and Lenis. Search motion with `python3 .cursor/skills/ui-ux-pro-max/scripts/search.py "scroll reveal" --domain gsap`.
- Brand color still comes from `LaniAppBrand` (staff rose `#E11D48`). A generated palette from UI UX Pro Max does not replace it.
- Desktop ops lists use `AdminDeskTable`.
