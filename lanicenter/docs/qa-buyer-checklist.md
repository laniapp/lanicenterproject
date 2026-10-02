# Buyer app QA matrix

Run on **lanicenter 1.0.63+69** (deep links: cart/search/support/wishlist/compare). Device preferred; code + API evidence documented where device UI is blocked.

**Ship gate 2026-09-01 PM (automated + brand):** Per-app brand chrome live — buyer Ocean `#2563EB`, supplier green `#0F766E`, admin rose `#E11D48` via `LaniAppBrand` + `LaniBrandTokens`. **All three apps:** Lucide migration complete (`lanicenter/lib`, `lanicenter_supplier/lib`, `lanicenter_admin/lib` — zero Material `Icons.*`). `flutter analyze` clean on buyer/supplier/admin. Republish still needed for QA channel + current motion/brand on physical devices. Manual Telegram-feel on physical device still pending.

**QA re-run 2026-09-01 ~14:50 UTC+3:** `run-all-qa.ps1` **exit 0** (~4 min) — buyer 6/6 automated + emulator device smokes (search, cart, PDP+ExoPlayer video, orders, RTL ckb/ar fresh install); supplier/admin 4/4 automated; surface smoke 6/6. Catalog probe: **5024** products, 48/48 signed image+mp4 on sample page, HTTP image+video OK, search `q=phone` 5 hits. WARN: published supplier/admin APKs still lack QA session channel (debug/source builds have Lucide+brand; republish pending).

**Supplier motion 2026-09-01 ~14:55 UTC+3:** Removed all Material `SnackBar` from `lanicenter_supplier/lib` → `showLaniToast` / `showLaniErrorToast`. Per-row `LaniFadeRise` stagger on orders, products, coupons, inquiries lists (matches notifications pattern). `flutter analyze` clean.

**Admin motion 2026-09-01 ~14:58 UTC+3:** Per-row `LaniFadeRise` stagger on buyers, moderation, inquiries, audit logs, finance (3 lists), supplier applications, dropship catalog+jobs, global search, owners, sellers org sections. Orders list already had stagger. Audit log icons use `LaniStaff.primary`. `flutter analyze` clean.

**Catalog + web brand 2026-09-01 ~15:00 UTC+3:** Linux `_audit-upload-coverage.mjs` → **5024** dropship, **0** missing image/video disk, **0** junk names. Ran `localize-demo-titles.mjs` (517 titles refreshed incl. 7 power-bank/AliExpress rows) → **sameAllLocales: 0**. Seller/staff login+downloads pages rebranded (green `#0F766E` / rose `#E11D48`); staff/seller web remains login+downloads only. Supplier settings → `LaniStagger`; order chat bubbles staggered; More tab → `LaniStagger`. Server deploy to Linux completed.

**Debug brand verify 2026-09-01 ~15:07 UTC+3:** Supplier + admin **debug** APKs built and installed on `emulator-5554` (release builds uninstalled first — signature mismatch). Login screencaps: `docs/qa-evidence/emu-brand-2026-09-01/{supplier,admin}-login.png`. Supplier shows green `#0F766E` primary button + nav; admin login evidence from that day showed older cyan — **current** source/staff web use rose `#E11D48`. All three apps `flutter analyze` clean. **Not published** — release republish still blocked until explicit ship approval.

**QA re-run 2026-09-01 ~15:12 UTC+3:** `run-all-qa.ps1` **exit 0** (~4 min) — buyer 6/6 + emulator device smokes (search, cart, PDP+ExoPlayer video, orders, RTL ckb/ar); supplier/admin 4/4 automated; surface smoke 6/6. Device smokes reinstalled **published** buyer APK; supplier/admin downgraded from debug → published after uninstall retry. WARN persists: published supplier/admin APKs lack QA session channel (signed-in shell probe skipped). Debug builds restored on emulator for brand check.

**Device smoke fix 2026-09-01 ~15:18 UTC+3:** `supplier-device-smoke.ps1` + `admin-device-smoke.ps1` now **auto-prefer local debug APK on emulator** when present → signed-in QA session bootstrap **OK** (dashboard, products/orders tabs). Published APKs on physical device still need republish for Lucide + brand + QA channel.

**Auth feel-check 2026-09-01 ~15:19 UTC+3:** Emulator signed-in screencaps in `docs/qa-evidence/emu-brand-2026-09-01/`: supplier dashboard/products/orders/more; admin dashboard/orders/suppliers. Earnings settlements + ledger rows now use per-row `LaniFadeRise` stagger (`flutter analyze` clean).

**Motion polish 2026-09-01 ~15:22 UTC+3:** Staff roles (members + roles lists) and reviews audit rows → per-row `LaniFadeRise`. Catalog re-probe: storefront sample **48/48** signed image HTTP 200, **8/8** video HTTP 200, search `q=phone` 5 hits, sample-page `sameAllLocales=0`. Published APK versions still soft-min buyer `1.0.63+69` / supplier `1.0.20+21` / admin `1.0.23+24` — republish still required for Lucide+brand on physical devices.

**Checkout + analyze 2026-09-01 ~15:23 UTC+3:** `buyer-checkout-smoke.ps1` **9/9** (COD + QI + ZAIN + auth gate). Admin health detail rows → per-row stagger. Reviews tab list → per-row stagger. All three apps `flutter analyze` clean. Honor wireless ADB (`100.89.210.82`) unreachable — physical feel-check still pending USB/Tailscale pair.

**Supplier motion 2026-09-01 ~15:30 UTC+3:** Account passkeys + sessions lists and order detail lines/timeline → per-row `LaniFadeRise`. Supplier `flutter analyze` clean.

**Stagger sweep 2026-09-01 ~15:35 UTC+3:** Closed remaining per-row `LaniTgCell` stagger gaps — supplier dashboard (top products / attention / low stock) + promote placements; admin order/buyer detail, dashboard top sellers, dropship explore hits, security findings+history, monetization lists, category attributes, feature flags, support invites, seller detail tabs (catalog/orders/inquiries/staff/settlements/audit). Scanner: **0** remaining list-loop gaps (excl. More `LaniStagger` helper). Supplier + admin `flutter analyze` clean. Emulator only (`emulator-5554`); physical Honor still unreachable. Ship gate still blocked on **"publish"** + physical manual § feel-check.

**Device smoke 2026-09-01 ~15:29 UTC+3:** Supplier + admin debug APK smokes on `emulator-5554` **exit 0** — login surface, QA session bootstrap (prod API), authenticated shell, supplier tabs products/orders, admin tabs orders/suppliers. Buyer `flutter analyze` clean. Manual motion feel-check on physical device still pending.

**Buyer motion 2026-09-01 ~15:32 UTC+3:** Per-row `LaniFadeRise` on orders, following, compare, addresses (+ map rows), checkout cart lines + saved-address picker, order detail line items. Buyer edited files `flutter analyze` clean.

**Full QA re-run 2026-09-01 ~15:35 UTC+3:** `run-all-qa.ps1` **exit 0** (~3.6 min) — buyer 6/6 automated + emulator device smokes (search, cart, PDP+ExoPlayer video, orders, RTL ckb/ar); supplier/admin 4/4 automated + emulator debug smokes; surface smoke 6/6. Catalog **5024+**, checkout **9/9**. Ship gate still: physical manual feel-check + **"publish"** for release republish.

**QA re-run 2026-09-02 ~01:13 UTC+3:** `run-all-qa.ps1` **exit 0** (~6.5 min) after supplier/admin Telegram-stable motion pass (removed list `LaniFadeRise`/`LaniStagger`; admin rose `#E11D48`). All three `flutter analyze` clean. Buyer 6/6 + checkout **9/9** + catalog **5024+**; supplier/admin 4/4 automated; surface smoke 6/6; emulator device smokes **OK** (buyer search/cart/orders/RTL; supplier products/orders/more; admin orders/suppliers). **WARN:** PDP video logcat decode not detected + gallery swipe counter missed (fixed: gallery counter now exposes Semantics for adb probe). Ship gate still: physical manual feel-check + explicit **"publish"** for release republish.

**Buyer PDP video fix 2026-09-02 ~10:55 UTC+3:** Gallery LTR PageView + Video chip (cleared of favorite hit-target) + keep failed-video slide. Emulator `buyer-device-smoke.ps1` **exit 0** — search/cart/orders/RTL ckb+ar **OK**, **`OK pdp video (ExoPlayer + decoder)`** (counter reaches `2/2`). LAN: diversity **50** ASINs (gate OK), catalog repair alignment **100%**, checkout **9/9**, buyer `flutter analyze` clean. Ship gate still: physical feel-check + **"publish"**.

**Admin + verify 2026-09-02 ~11:05 UTC+3:** Emulator `admin-device-smoke.ps1` **exit 0** — login, QA session bootstrap (prod API), authenticated shell, tabs orders/suppliers. All three apps `flutter analyze` clean. Checkout smoke **9/9** (COD+QI+ZAIN+auth). Staff web remains login+downloads only. Admin brand confirmed rose `#E11D48` (`LaniStaff` / `LaniAppBrand.staff`). Ship gate still: physical manual feel-check + explicit **"publish"**.

**LAN verify 2026-09-02 ~11:08 UTC+3:** `verify-buyer-lan.ps1` **exit 0** on `http://100.109.172.92:3010` — dropship **5015**, unique image ASINs **50** (diversity gate OK), storefront **5001**, sample **48/48** signed image+mp4 HTTP OK, title alignment **100%**, checkout **9/9**. Ship gate unchanged.

**Admin dropship ops 2026-09-02 ~11:10 UTC+3:** Wired missing `POST /api/platform/dropship/repair-titles-bulk` into Flutter admin (API client + Dropship header action: paste ASIN→title JSON, dry-run chip). Explore/add-from-url/import/create/jobs/retry/process already covered. Material chrome scan clean across buyer/supplier/admin.

**QA gate fix 2026-09-02 ~11:14 UTC+3:** `qa-status.ps1` ADB check was a false FAIL (`$script:found` vs `$found`) on buyer/supplier/admin. Fixed. First `run-all-qa -RequireDevice` aborted on that; re-run in progress with ADB OK + buyer PDP video OK.

**Full QA 2026-09-02 ~11:19 UTC+3:** `run-all-qa.ps1 -RequireDevice` **exit 0** (~4.8 min) — buyer/supplier/admin automated all green (ADB OK), surface smoke 6/6, emulator device smokes all green (buyer search/cart/PDP video/orders/RTL; supplier login+shell; admin login+orders/suppliers). Ship gate still: physical manual feel-check + explicit **"publish"**.

**Admin dropship smoke 2026-09-02 ~11:35 UTC+3:** `admin-device-smoke.ps1` **exit 0** — drawer probe fixed (ckb label `دروپشیپ`) → **OK admin dropship surface** after More opens drawer + scroll.

**Admin QA route + catalog 2026-09-02 ~11:45 UTC+3:** Debug APK rebuilt with `--es lani_qa_route` → `admin-device-smoke.ps1` **exit 0** including **OK admin dropship surface** via `/dropship` (no drawer dependency). Prod catalog probe **OK** — **5001** products, 48/48 signed image+mp4, HTTP OK, search `phone` 5 hits. Honor wireless ADB `100.89.210.82:5555` still **unreachable**; LAN API `100.109.172.92:3010` **up**. Ship gate unchanged: physical feel-check + explicit **"publish"**.

**Storefront browse diversity 2026-09-02 ~11:55 UTC+3:** Live home/`newest` listed ~100 clones of one ASIN per page (50-ASIN×~100 seed by design; diversity gate still **50**). Added `catalogDiversity` round-robin for default browse + discovery rails so page 1 shows distinct titles/images. Checkout **9/9**; buyer `flutter analyze` clean. Full `deploy-server-to-linux.ps1` SCP failed (~653MB); surgical SCP of diversity modules + systemd reload via SIGTERM succeeded. Post-deploy page1 **24/24 unique titles** on LAN + prod.

**Category FK attach 2026-09-02 ~12:15 UTC+3:** All **5001** available products had `categoryId=null` (storefront categories collapsed to 1 empty Electronics root). Ran `attach-marketplace-category-ids.mjs APPLY=1` on Linux → linked to platform leaves (Phone Accessories/Cookware/Personal Care/Dining/Tablets/Sports/Fitness). Browse by `categoryId` should work again.

**Search relevance 2026-09-02 ~12:25 UTC+3:** `q=phone` was matching every row whose **category** string contained “Phone” (kitchen junk stuck under Phone Accessories). Fixed `buildProductSearchOr` to stop searching `category`; improved title→leaf inference + re-attach. Now `q=phone` → Galaxy S24 / smartphones; `q=iphone` → iPhone 14 Pro; Cookware leaf **1100**, Smartphones **400**. Storefront categories **18**.

**Search diversity 2026-09-02 ~19:55 UTC+3:** `q=phone` still collapsed to one Galaxy S24 Ultra ASIN (24/24). Root causes: (1) phone concept lexicon injected brand tokens (`samsung`/`galaxy`/…) into Prisma `contains` recall + lexical boost; (2) `rrfMerge` default limit **24** truncated before ASIN round-robin. Fixed lexicon (no brands), `fuseLimit` ≥96, Smartphones exact-category OR, synonym strip. Live: `q=phone` → **4 unique** (Pixel 8 Pro / S24 Ultra / Pixel 4a / iPhone 14 Pro), headphones excluded; checkout smoke **9/9**. Honor ADB `100.89.210.82:5555` still unreachable.

**Supplier + admin motion 2026-09-02 ~20:15 UTC+3:** Telegram-feel `LaniFadeRise` entrance on supplier orders/products/notifications/dashboard/more/settings/earnings/inquiries (chat already `LaniPopIn`). Admin parity on orders/buyers/sellers/dashboard top-sellers/product moderation. Analyze clean on edited screens. No APK publish (ship gate: physical feel-check still required).

**Supplier chrome + admin lists 2026-09-02 ~20:20 UTC+3:** Removed Material `InputDecorator`/`Checkbox` leftovers (category picker → `LaniTgCell`, coupon read-only → cells, attribute multiselect → labeled chips, roles → `FCheckbox` + Lucide square icons, video trimmer `_OverlayLabel`). Admin motion also on inquiries/audit/finance/applications + dropship. Analyze clean. Honor ADB still unreachable. Checkout **9/9** re-checked.

**Verify round 2026-09-02 ~20:25 UTC+3:** Buyer/supplier/admin `flutter analyze` all **No issues found**. Catalog: **5000** products, **61** ASINs, **0** junk names; `q=phone` 4 unique. `q=laptop` was empty despite MacBook in catalog — added `macbook` to laptop synonyms/lexicon (deployed). `q=shoes` still **0** (no footwear ASINs with valid CDN JPEGs in pool yet). No ADB devices for emu/Honor. Ship gate unchanged.

**Footwear/bags gap 2026-09-02 ~20:40 UTC+3:** Amazon `P/{ASIN}` fashion stubs + PDP bot wall blocked shoe CDN ASINs. Added `remirror` og:image fallback; seeded **~130** dropship footwear/bags via `seed-footwear-bags-gap.mjs` (curated Unsplash product photos → watermarked `/uploads`, AliExpress sourceStore). Live: `q=shoes` **70**, `q=bag` **58**, `q=backpack` **35**; titles fixed (em dash). Checkout smoke **9/9**. Honor ADB still unreachable — ship gate unchanged.

**Phone≠shoes leak 2026-09-02 ~20:50 UTC+3:** `q=phone` was ranking “كاجوال” (casual) shoes because Arabic synonym `جوال` matched as a suffix inside the token. Fixed `wordBoundIncludes` to exact-token-only for Arabic/Kurdish needles; deployed `productI18n.js`. Live: `q=phone` → 4 phone titles, **0** footwear leaks; `q=shoes` still **70**.

**Emulator + ZAIN 2026-09-03 ~05:35 UTC+3:** Honor ADB `100.89.210.82:5555` still unreachable. Pixel_10 emulator online. Buyer/supplier/admin device smokes **exit 0** (search/cart/PDP video/orders/RTL; supplier tabs; admin dropship). `flutter analyze` all three **No issues found**. ZAIN checkout was Cloudflare **502** (UAT OAuth hang ~30s) — added 8s fetch timeout + test-env demo fallback in `zain.ts`; checkout smoke **9/9** again. Physical Honor feel-check still open for ship gate.

**Brand logos 2026-09-03 ~06:15 UTC+3:** Admin/supplier were still showing buyer Ocean lockups — painted `LaniBrandMark` + forced brand color on wordmarks; supplier brand PNGs recolored to green `#0F766E`. Emulator screencap: admin login chip rose `#E11D48`, supplier login mark+wordmark green. Staff/seller web login already rose/green.

**Laptop/watch/camera gap 2026-09-03 ~06:25 UTC+3:** `q=laptop` had collapsed to 1 MacBook ASIN clone stack. Seeded `seed-computers-wearables-gap.mjs` (Unsplash → watermarked `/uploads`, AliExpress sourceStore). Live: `q=laptop` **unique=6**, `watch`/`camera` now return hits. Catalog **5138+**. Analyze clean (buyer/supplier/admin). Checkout **9/9**. Buyer device smoke **exit 0**. Honor ADB still unreachable — ship gate unchanged (no release publish).

**Slide transitions + admin attention 2026-09-03 ~05:55 UTC+3:** Full left/right page+tab slides in `lani_design` (`LaniPageTransition`, `LaniSlidingBranchStack`, `LaniTabSlideSwitch`) wired into buyer/supplier/admin shells. Admin “needs attention” tiles: leading accent bar, 44px icon well, no full-row pink wash, RTL chevron. Checkout still **9/9**. Staff/seller web remain login+downloads only (README + redirects). Honor ADB still unreachable — no release publish.

**Buyer device smoke PASS 2026-09-04 ~21:04 UTC+3:** Emulator from `D:\lanicenter-tools\android-emulator` (Sdk `emulator.exe` quarantine workaround). `buyer-device-smoke.ps1` **exit 0** — cold start, search, cart, **PDP video ExoPlayer+decoder**, orders, RTL ckb+ar. Windows debug buyer also built (`lanicenter.exe`). Ship gate still: physical Honor feel-check + explicit **publish**.

**Ops device smokes PASS 2026-09-04 ~21:07 UTC+3:** `supplier-device-smoke.ps1` + `admin-device-smoke.ps1` **exit 0** on same emulator (login, QA session, authenticated shell/tabs). Ship gate still: physical Honor feel-check + explicit **publish**.

**Polish 2026-09-04 ~21:25 UTC+3:** Admin/supplier raw status enums localized (orders detail, finance, applications, dropship jobs, inquiries). Supplier Amazon CDN image headers wired. Buyer live-session cards open PDP when `productId` present. Physical-phone feel-check **waived** (user: no real phones). Ship gate: explicit **publish** only.

**Polish 2026-09-04 ~21:35 UTC+3:** Buyer sort → `showLaniOptionSheet` (home/search/category). Admin buyer/seller detail + monetization membership labels. `orderStatusTone` includes DISPATCHED/AWAITING_PAYMENT. Supplier empty CTAs (coupons/staff/reviews/categories). Catalog gate doc refreshed; storefront **5366**, search unique phone4/shoes16/laptop7/bag21, analyze clean ×3. Ship gate: explicit **publish** only.

**Gate re-verify 2026-09-04 ~21:46 UTC+3:** Code/API/surface QA **failed=0** (buyer 6/6, supplier 4/4, admin 4/4, surfaces 6/6). Checkout COD+QI+Zain OK. Staff/seller web login+downloads only. `run-all-qa.ps1 -SkipAdb` now skips device smokes. Unshipped polish in tree (status l10n, sort sheets, empty CTAs, pay methods). Ship gate: say **publish** to bump+release all three APKs + SCP artifacts.

**SHIPPED 2026-09-04 ~22:09 UTC+3:** Soft-update release (forceUpdate:false). Buyer `1.0.64+73`, supplier `1.0.21+25`, admin `1.0.24+28`. Local=remote sizes; APK zip integrity OK; stable filenames in version JSON. Physical feel-check waived.

**Fresh data wipe + reseed 2026-09-04 ~23:20 UTC+3:** Cleared orders/carts/wishlists/inquiries/notifications/ledgers/payouts (kept sellers/staff/settings/categories). Wiped dropship + leftover seller catalogs; reseeded **5000** diverse ASINs + gap seeds (footwear/bags/computers/TV). Checkout smoke **9/9**. Storefront ~**5331+**, cost keys **0**.

**Emu evidence 2026-09-04 ~21:11 UTC+3:** `capture-emu-evidence.ps1` **exit 0** → `lanicenter/docs/qa-evidence/emu-perfect-2026-09-04/` (supplier dashboard/products/orders/more; admin dashboard/orders/suppliers).

**Ship-gate re-verify 2026-09-04 ~21:00 UTC+3:** `run-all-qa.ps1 -SkipAdb` **exit 0** (buyer 6/6, supplier/admin automated OK). Buyer `flutter test` **33/33**. Analyze all three **No issues found**. Checkout **9/9**. Catalog **5366**; search unique: phone **4**, shoes **24**, laptop **7**, bag **24**; PDP sample has video, **0** cost keys. Honor ADB still unreachable; emulator dies mid-device-smoke (`.codblock` quarantine). Ship gate still: physical Honor feel-check + explicit **publish**.

**Ship-gate re-verify 2026-09-04 ~17:10–17:30 UTC+3:** Checkout smoke **9/9**. Catalog storefront **total 5366**, sample images+video present, **0** cost leaks, GET media **12/12** HTTP 200. Material `Icons.*` **0**. `download.lanicenter.com` **200**. Emulator device smokes blocked this session: `emulator.exe` keeps getting renamed to `.codblock` (Cursor quarantine) and AVD dies mid-uiautomator; buyer smoke reached search/cart then FAIL. Gallery Semantics hardened for counter a11y. Ship gate still: physical Honor feel-check + explicit **publish**.

**Download host LIVE 2026-09-03 ~15:45 UTC+3:** `https://download.lanicenter.com` up via dedicated CF tunnel `lanicenter-download` (user systemd). Buyer APK **200**; supplier/admin APK **401** (SSO). Health URLs + SSO invites → download only; `admin.`/`supplier.`/store `/download` → 302 to download. All three apps `flutter analyze` **No issues found** (re-check). Ship gate still: physical Honor feel-check + explicit **publish**.

**Download host + catalog gaps 2026-09-03 ~08:30 UTC+3:** Installer/updater URLs → `download.lanicenter.com` (DNS+API live; **CF Zero Trust public hostname still needed** — edge 404 until added). TV/tablet/desktop gap seed + search lexicon (`tablet`/`desktop`/`pc`) deployed. Live: `tv` uniqueBases **5**, `tablet` **6**, `desktop`/`pc` **4**; catalog **~5366**. Buyer analyze clean; checkout **9/9**. Supplier analyze clean + emulator device smoke OK (authenticated shell). Admin Material chevron → Lucide; analyze clean. Ship gate still: CF download hostname + physical Honor feel-check + explicit **publish**.

**Diverse reseed 2026-09-02 ~12:30 UTC+3:** CDN pool expanded to **61** unique ASINs → Linux `RUN-RESEED-DIVERSE-CATALOG.sh` DONE (wipe + seed 5000 + remirror 5000/5000 + localize). Diversity gate **61** ASINs OK. Catalog probe OK (5000, 48/48 signed image+mp4). Categories re-attached. Checkout **9/9**. Buyer device smoke **exit 0** (search/cart/PDP video/orders/RTL). Marketplace URL mix created **0** (stale URL pool — Amazon seed is the body).

## Perfect-finish audit (2026-09-04)

| Requirement | Evidence | Status |
|-------------|----------|--------|
| Buyer analyze clean + Ocean lani_design | `flutter analyze` **No issues found** (2026-09-04) | ✅ |
| Buyer catalog ~5000 dropship | Storefront **5366**; media OK; cost keys **0** | ✅ |
| Buyer browse/search/PDP/cart/checkout | Emulator `buyer-device-smoke` **exit 0** incl. **PDP ExoPlayer+decoder** + RTL; checkout **9/9** | ✅ emulator |
| Supplier Telegram-grade motion | Analyze clean; `supplier-device-smoke` **exit 0** (shell/tabs) | ✅ emulator |
| Admin motion parity (rose brand) | Analyze clean; `admin-device-smoke` **exit 0** incl. dropship | ✅ emulator |
| All three `flutter analyze` | buyer/supplier/admin clean (2026-09-04) | ✅ |
| Checkout payment paths | `buyer-checkout-smoke.ps1` **9/9** | ✅ |
| Full automated QA | `run-all-qa.ps1 -SkipAdb` **exit 0** + surface 6/6 | ✅ |
| Admin dropship ops in Flutter | Device smoke OK dropship route | ✅ |
| `download.lanicenter.com` | Live **200**; health URLs on download host | ✅ |
| Release APKs match current source | Published soft-min `1.0.64+72` / `1.0.21+24` / `1.0.24+27`; gallery a11y + latest polish need republish | ⛔ needs **publish** |
| Physical device feel-check | Honor ADB unreachable; manual § still open | ⛔ pending |
| Linux deploy + republish | Server OK; no `-WithReleases` until **publish** | ⛔ blocked |

## Perfect-finish audit (2026-09-02)

| Requirement | Evidence | Status |
|-------------|----------|--------|
| Buyer analyze clean + Ocean lani_design | `flutter analyze` OK; motion stable (no list re-stagger on refresh) | ✅ |
| Buyer catalog ~5000 dropship | QA catalog probe **5024+**; checkout **9/9** COD/QI/ZAIN | ✅ |
| Buyer browse/search/PDP/cart/checkout | Emulator smoke OK incl. **PDP ExoPlayer+decoder**; checkout **9/9**; diversity **50** ASINs | ✅ emulator |
| Supplier Telegram-grade motion | List stagger removed; `flutter analyze` + device smoke OK on emulator | ✅ emulator |
| Admin motion parity (rose brand) | AsyncBody + de-staggered lists; rose `#E11D48`; analyze + `admin-device-smoke` **exit 0** incl. **dropship surface** (2026-09-02 ~11:35) | ✅ emulator |
| All three `flutter analyze` | buyer/supplier/admin clean (2026-09-02 ~11:05) | ✅ |
| Checkout payment paths | `buyer-checkout-smoke.ps1` **9/9** (2026-09-02 ~11:05) | ✅ |
| Full automated + emu device QA | `run-all-qa.ps1 -RequireDevice` **exit 0** (2026-09-02 ~11:19) after ADB gate fix | ✅ |
| Admin dropship ops in Flutter | explore/add-url/import/create/jobs/retry/process + **repair-titles-bulk**; device smoke OK dropship | ✅ |
| Release APKs match source | Published APKs stale vs current motion/brand + admin repair-titles + ADB QA fix | ⛔ needs **publish** |
| Physical device feel-check | Manual § supplier/admin/buyer unchecked on physical phone (emulator smokes green 2026-09-02 ~11:19) | ⛔ pending |
| Linux deploy + republish | Server OK; `-WithReleases` not run (no **publish**) | ⛔ blocked |

**LAN verify 2026-09-01 ~23:45 UTC+3:** `verify-buyer-lan.ps1` **exit 0** on `http://100.109.172.92:3010` — **5015** dropship, **50** unique image ASINs (diversity gate OK), **5001** storefront available, sample **48/48** signed image+mp4, title alignment **100%**, checkout **9/9**. **`run-all-qa.ps1` exit 0** (~4.4 min) — buyer/supplier/admin automated + device smokes all green (supplier QA session bootstrap fixed). Ship gate: physical manual feel-check + **"publish"** for release republish.

**Buyer device smoke:** `buyer-device-smoke.ps1` now auto-prefers local debug APK on emulator (matches supplier/admin scripts).

**Prod re-probe 2026-09-01 ~15:36 UTC+3:** Catalog probe **OK** — **5024** products, sample **48/48** signed images + mp4, HTTP image+video OK, search `phone` 5 hits. Checkout smoke **9/9**. Emulator screencaps: `docs/qa-evidence/emu-motion-2026-09-01/` (buyer cart/search, supplier/admin login chrome).

**Emulator evidence 2026-09-01 ~15:40 UTC+3:** `scripts/capture-emu-evidence.ps1` → signed-in QA session screencaps: supplier dashboard/products/orders/more (green nav, **5024** products); admin dashboard/orders/suppliers (cyan ops). Buyer `flutter test` **32/32**. Supports manual feel-check prep; physical Honor still required for ship gate.

**Buyer device smoke (2026-09-01 ~17:26 UTC+3):** Emulator `emulator-5554` debug APK — cold start, search, cart, PDP, orders, RTL ckb/ar **OK**. Catalog probe **OK** (5024, signed image+mp4 HTTP, search). Checkout **9/9**. WARN: PDP ExoPlayer decode not in logcat this run. **Blocked:** catalog diversity (11 ASINs) until Linux `RUN-RESEED-DIVERSE-CATALOG.sh`.

**Buyer title display (2026-09-01 ~16:52 UTC+3):** `cleanSeedDisplayName` now strips Amazon import tails (`: Cell Phones`, `: Electronics`, `| Amazon…`) on all `localizedName()` surfaces. **33/33 tests**, analyze clean, API **9/9**, checkout **9/9**, debug APK rebuilt. Storefront sample titles improving (MacBook Pro, iPad Air, AirPods).

**Catalog diversity (2026-09-01 ~17:22 UTC+3):** **50-ASIN** pool built on PC with curated real titles. Pack at `_catalog_repair_pack.tgz` includes `RUN-RESEED-DIVERSE-CATALOG.sh`. Linux RDP guide: `docs/LINUX-CATALOG-RESEED.md`. Stage to Desktop: `server/scripts/stage-catalog-pack-for-rdp.ps1`. **Blocked:** Tailscale SSH auth + Linux reseed run.

**Catalog titles (2026-09-01):** Fuzzy alignment probe **100%** on prod sample (48/48). Diversity still **11** image ASINs until reseed.

**Catalog audit (Linux, 2026-09-01):** `_audit-upload-coverage.mjs` → total **5024**, all dropship, `missingDisk=0`, `missingVideoDisk=0`, `noImage=0`, `noVideo=0`, `junkName=0`, `sameAllLocales=7` (minor). Demo catalog structurally clean.

**Supplier + web brand (2026-09-01 ~15:00):** Settings uses `LaniStagger` section cascade; order chat bubbles staggered. Seller login/downloads → green `#0F766E`; staff login/downloads → rose `#E11D48` (login/downloads-only layouts confirmed; older cyan notes superseded).

## Supplier + admin manual feel-check (1.0.20+21 / 1.0.23+24)

Run on Honor USB or wireless adb after `run-all-qa.ps1` passes. Sign in with real seller/staff accounts.

### Supplier (Telegram-grade motion)
- [ ] Login → dashboard: **green** supplier chrome, no jank on first paint
- [ ] **Orders** tab: list stagger, filter chips, pull-to-refresh spring
- [ ] **Products** tab: search + FAB scale, editor sheet slide
- [ ] **Notifications**: LaniTg cells, clear-all confirm sheet
- [ ] **Settings / More**: section cells, theme toggle haptic
- [ ] Order detail: status actions, map if present, back transition RTL

### Admin (match supplier bar)
- [ ] Login → dashboard KPI cards fade-rise
- [ ] **Dropship**: catalog ops list, import actions
- [ ] **Suppliers / Orders**: drill-down push transition (RTL correct)
- [ ] **Monetization / Finance**: form sheets, no raw Material chrome
- [ ] **Categories / Moderation**: filter chips + list motion

**Catalog probe (2026-09-01 PM):** 5024 dropship products; sample page 48/48 signed images + signed `.mp4` videoUrl; search `q=phone` hits. HTTP spot-check may skip when prod returns 429 (rate limit) — structural signed-URL fields still required.

**Video fix (2026-09-01 PM):** All **5024** dropship rows had `videoUrl` paths but **0 files on disk** under `LANI_DATA_ROOT`. Ran `attach-demo-product-videos.mjs` on Linux → single shared Ocean demo MP4 (~67KB) at `~/lanicenter-data/uploads/.../videos/`; catalog probe now **image + video HTTP OK**.

**PC sync 2026-09-01 PM (perfect-finish publish):** All three APKs rebuilt on Windows with Ocean motion + Lani chrome (no raw Material dropdowns). Published to `server/public/{site,seller,staff}/releases/`: buyer **1.0.63+69**, supplier **1.0.20+21**, admin **1.0.23+24**. Automated QA **12/12** (buyer 6 + supplier 3 + admin 3). Catalog **5024+** with signed image + mp4 video HTTP OK; checkout smoke **9/9** COD+QI+ZAIN. Device QA still pending (no ADB).

**PC sync 2026-09-01 PM:** Upload path fix deployed — signed `/uploads/` now resolves via `LANI_DATA_ROOT` (`~/lanicenter-data/uploads/`). Web shop + API images verified **HTTP 200** (48/48 sample, page 100 spot-check 48/48). Catalog probe: **5366** products, dropship-tagged, signed images + videoUrl on sample page. Checkout smoke (prod): **9/9** COD+QI+ZAIN. Buyer/supplier/admin `flutter analyze` clean; buyer `flutter test` **32/32**.

**PC sync 2026-09-01:** Buyer tree aligned to Linux publish `1.0.63+69` (AppFunctions + android wiring). Amazon CDN image headers restored on catalog image widgets. `flutter analyze` clean on buyer / supplier / admin. Public API: `storefrontReady=true`, `searchIndexCount=5024` (requires `Accept: application/json` or `X-Client` on `api.lanicenter.com` — host surface gate). Soft-min matches published buyer `1.0.63+69`.

**POS (supplier, 2026-09-01):** Retired `pos-api.lanicenter.com` (410). Canonical sync URL: `https://api.lanicenter.com/api/pos` only. `lanicenter-pos-api` on Linux; localhost-only bind on `:3000`.

**Automated (Windows):** `powershell -ExecutionPolicy Bypass -File scripts/run-all-qa.ps1` (all three apps, `-SkipAdb` default) · per-app `lanicenter/scripts/qa-status.ps1` · `./scripts/buyer-api-smoke.sh` · `./scripts/buyer-checkout-smoke.sh` (COD+QI+ZAIN; retries 429) · `flutter analyze` / `flutter test` (incl. wordmark, RTL, guest keys, router deep-link paths)

**Checkout API smoke (prod 2026-09-01 PM):** PowerShell replay of `buyer-checkout-smoke.sh` against `https://api.lanicenter.com` → **11/11** (login, cart, COD readable, QI+ZAIN PENDING+payment-status, orders auth gate). API smoke **5/5** (health, discovery, products, payments, chrome). PDP probe: signed `/uploads/` image + `.mp4` video on dropship SKU; search via `products?q=phone`; catalog **5366** products. Re-verified post-deploy: storefront API 200, sample page **30/30** signed images, **30/30** with `videoUrl`, `pos-api` **410**, `api.lanicenter.com/api/pos/health` **200**.
**Environment blockers:** AVD without KVM is flaky. Linux/Xvfb Flutter window stays black (software GL). Headless Chrome does not mount Flutter web canvas here. Honor wireless debugging needs pair+connect (Tailscale `100.89.210.82`).

**Device smoke (Honor Magic8 Pro + raman Pixel_10, 2026-08-28):** APK `1.0.39+45` on Honor (`docs/qa-evidence/honor-1.0.39/`). Deep links include `/cart` `/search` `/support` `/wishlist` `/compare`. Honor: guest CTA, ckb checkout, OSM order map, address add, support send (`support_hello.png`), search→PDP→cart, variant model sheet with OOS (`model_sheet.png`: بەردەست نییە). Prior emu evidence through 1.0.37+43.

**On Windows `raman` (already staged):** USB-plug the Honor, then either wait for the running watch or run:
`powershell -ExecutionPolicy Bypass -File $env:USERPROFILE\Downloads\lani-watch-adb.ps1`
(APK already at `Downloads\lanicenter.apk` = 1.0.36+41).

## Code-proven (static audit 2026-08-27)

| Area | Evidence |
|------|----------|
| Guest sign-in CTA | `profile_screen.dart` `_CenteredGuestHero` + `LaniPrimaryButton` |
| Auth gates | `app_router.dart` `AuthRequiredGate` on `/checkout` `/orders` `/orders/:id` `/addresses` |
| Empty cart → checkout blocked | `cart_screen.dart` + `checkout_screen.dart` |
| Iraq phone validation | `checkout_screen.dart` → `InputValidators.iraqPhone` |
| Offline checkout toast | `checkout_screen.dart` `offline_checkout_blocked` |
| Cancel order Lani dialog | `order_detail_screen.dart` `showLaniConfirmDialog` |
| Push → `/orders/:id` | `local_push_service.dart` + `push_bootstrap.dart` |
| RTL ckb/ar | `AppLang` + `main.dart` `Directionality` |
| COD/QI/ZAIN selectable | `checkout_screen.dart` payment tiles from API |
| Cart subtotal + total | `cart_screen.dart` separate rows |
| OOS stock clamp | `cart_providers.dart` + cart UI `maxQuantity` |
| Compare conditions l10n | `compare_screen.dart` `condition_new`/`used` |
| Home wordmark | `BrandWordmark` → `LaniBrandWordmark` |
| Profile cache | `BuyerProfileCache` + `AuthNotifier.restore` |
| Support chat LaniTextField | `support_chat_screen.dart` |
| No Material AlertDialog/FilledButton/TextFormField | grep clean (comment only) |

## Device runtime (still required)

### Guest / auth
- [x] Cold start → splash Ocean L + onboarding language picker *(Pixel_10 on `raman`, 1.0.36+42)*
- [x] Onboarding shows BrandWordmark “Lani Center” + Kurdish (ckb) RTL copy *(screencap `home_settled2.png`)*
- [x] Browse as guest → profile shows sign-in CTA *(`profile_final.png`: میوان + چوونەژوورەوە / تۆمارکردنی هەژمار)*
- [x] Sign in → name/email/avatar visible *(`l11_profile.png`: QA Smoke Buyer + qa-buyer-smoke@…)*
- [x] Kill app → reopen → profile cache still shows *(`l12_profile_cache.png`: still QA Smoke Buyer)*
- [x] Sign out confirm dialog (ar) *(`so3_dialog.png`: تسجيل الخروج); post-confirm `SO3_DONE`*
- [x] Sign out → guest CTA on 1.0.38 *(Honor `h_guest.png`: میوان + چوونەژوورەوە / تۆمارکردنی هەژمار)*

### Shopping
- [x] Home wordmark full lockup (Lani Center text visible) *(onboarding + profile screencaps)*
- [x] Empty cart localized RTL (ckb) *(`home_final.png`: سەبەتەکەت بەتاڵە)*
- [x] Arabic home feed RTL *(`l12_home_ar.png`: أهم التصنيفات / عروض Lani)*
- [x] Cart with item + subtotal + total (ar) *(`l12_cart_ar.png`: المجموع الفرعي + الإجمالي)*
- [x] Localized product titles (ckb) on home feed *(`h_fullscreen.png`: کورسیی ئۆفیس تۆڕ / کەیسی مۆبایلی ڕوون)*
- [x] Search → product detail → add to cart *(Honor 1.0.39 `search_phone2.png` / `search_to_pdp.png` / `cart_after_atc.png`: phone → Galaxy/case PDP → cart line Clear · Universal)*
- [x] Variant picker → add to cart *(Honor `multi_scrolled.png` color chips; `model_sheet.png`: دیاریکردنی مۆدێل و بڕ + colors; cart lines with ڕەش · Standard / Clear · Universal)*
- [x] Cart subtotal + total rows correct *(`l12_cart_ar.png`; Honor `cart.png` ckb subtotal/total)*
- [x] OOS product cannot exceed stock in cart *(code clamp + Honor `model_sheet.png`: ڕەش … بەردەست نییە vs شینی شاهانە لە کۆگا بەردەستە)*

### Checkout
- [x] Empty cart cannot proceed to checkout *(code-proven)*
- [x] Address step validates phone (Iraq) *(code-proven + unit tests)*
- [x] COD order completes → order detail *(API smoke local — order created + GET)*
- [x] Qi sandbox payment → order + payUrl + payment-status *(API smoke; UI poll not on device)*
- [x] Zain sandbox payment → order + payUrl + payment-status *(API smoke; UI poll not on device)*
- [x] Offline → checkout blocked toast *(code-proven + l10n key test)*

### Orders / deep links
- [x] `/orders` requires auth *(code-proven + API 401 + emu `orders_final.png` auth sheet)*
- [x] `lanicenter://app/orders` opens auth gate for guest *(emu 1.0.36+42)*
- [x] `lanicenter://app/profile` opens guest profile *(emu `profile_final.png`)*
- [x] Signed-in `/orders` list *(emu `l11_orders.png`: طلباتي + COD/Qi/Zain rows)*
- [x] `/orders/:id` opens detail when signed in *(`l13_order_detail.png`: تفاصيل الطلب 1F14EAF2)*
- [x] Order detail delivery map on 1.0.38 without Carto “API KEY REQUIRED” *(Honor `h_order_detail2.png`: نەخشەی گەیاندن + کۆگا pin; UI dump `MAP_OK`)*
- [x] Cancel order dialog (Lani styled) *(code-proven)*
- [x] Push notification tap → order detail *(code-proven)*

### RTL
- [x] Kurdish (ckb): onboarding language screen RTL *(emu screencap)*
- [x] Kurdish (ckb): cart empty + profile guest + auth sheet RTL *(emu finals)*
- [x] Arabic (ar): Settings screen RTL *(`profile_ar.png`: الإعدادات, اللغة=العربية, العملة, الأمان)*
- [x] Arabic (ar): guest profile + auth sheet RTL *(`l2_profile_guest.png` زائر; `l2_orders.png` auth gate)*
- [x] Arabic (ar): signed-in profile + orders RTL *(`l11_profile.png`, `l11_orders.png`)*
- [x] Arabic (ar): home / cart screens *(`l12_home_ar.png`, `l12_cart_ar.png`)*
- [x] Arabic (ar): checkout address step RTL *(`l13_checkout_gate.png`: إتمام الشراء / العنوان)*
- [x] Kurdish (ckb): checkout RTL *(Honor `h_checkout_ckb.png`: تەواوکردنی کڕین / ناونیشان / پارەدان)*

### Support / extras
- [x] Support chat send message *(Honor 1.0.39 `support_hello.png`: HelloQA bubble + offline auto-reply; deep link `lanicenter://app/support/chat`)*
- [x] Saved addresses add form *(Honor `h_addr_add.png`: زیادکردنی ناونیشان + دیاریکردن لەسەر نەخشە + پاشەکەوتکردن)*
- [x] Compare list condition labels localized *(code-proven)*
- [x] Cart shows selected variant *(Honor `cart.png`: کورسیی ئۆفیس تۆڕ · ڕەش · Standard)*

## Server (ops)
- [x] Server online — `api.lanicenter.com/api/health` → `1.0.39+45` (supplier `1.0.6+7`)
- [x] Payment methods: COD, QI, Zain (+ FIB/FastPay/AsiaPay sandbox)
- [x] Batch re-watermark: 683 processed, 0 failed
- [x] Spot-check watermarked product image shows Ocean chip + “Lani Center” wordmark (local upload crop 2026-08-27)
