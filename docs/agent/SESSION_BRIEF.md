# Session brief (rolling)

- Host: randa-mac
- Branch: `area/buyer` — buyer app plus the dark-mode design pack it builds against
- Done: pack panes solid only — `LaniAppleGlassPane` no longer paints Fresnel; sheets/segments/fields follow
- Pack: dark tokens, `LaniSupport`, `LaniPlatformChrome`, kill-list, DESIGN_V2
- Figma SoT: https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK
- Pages: Foundations / Color, Components, Buyer + Supplier phones (photos, icon dock, bag sheet with stepper, spring prototypes)
- Still off the canvas: slider, dialog, stepper, empty state
- Forgejo `origin` is the primary remote. Mac and Shankar’s Linux checkout (`/home/adminuser/Documents/flutterprojects/lanicenterproject`) match `origin` and `github-backup` on `main` and every `area/*` tip (`area/buyer` `ed29206`).
- Linux checkout is on `area/supplier` `afb444f`. Stash `linux-local-dirt-2026-10-29` was kept. `/opt/lanicenter/repo` is an old `cursor/rename-sana-to-lani` checkout; its script edits already match `area/server` and were not reset. The API stays at `/opt/lanicenter/server`.
- Buyer chrome is solid. Profile menu icons sit on a neutral dark well, product share and heart use light glyphs, the unavailable bar is full width, and support chat uses the dark canvas.
- Device: Honor only. This sync pass did not change the phone.
- Database: Postgres on the Linux host is up; `https://api.lanicenter.com` storefront returns 200 with the app JSON headers.
- Next: app migrations on their area branches; certify kill-list
- Roles: Shankar owner / Rand worker
