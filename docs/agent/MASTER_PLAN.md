# Lani Center master plan

This is the working plan for the whole monorepo. It comes from the TikTok accounts we transcribed: `@cooked_dev_` (43), `@yatesvids` (188), `@itstundealao` (260), `@rileybrown.ai` (248), and `@dev.daily.drops` (22). The Cursor rules in `.cursor/rules/` are the checks an agent must pass. This file is the order of work.

Lani Center is the online marketplace for Iraq and Kurdistan. Shop retail and wholesale from trusted local sellers. The brand name stays Lani Center. The stored money token stays `IQD`. Display USD and EUR are conversions through `Money`. Ocean buttons from `lani_design` stay as they are.

## 1. One job

One chat, one area branch, one outcome. Read `docs/AREA_WORKERS.md` before editing. Name the screen, the broken behavior, and where to stop. When the task changes, start a fresh chat. Paste the error, not the whole log. Keep an always-on rule short, because it is sent on every turn.

A wide change gets a short plan first. A reasoning model plans money, schema, tenant, and auth work. A fast model implements an approved one-function change. Write the working code in the file that already owns that behavior. Add an abstraction only when a second real caller needs it.

## 2. Before any edit

Read the symbol you will change. Name the file when you claim the code does something. If a field, price, or package is not in the repo, say it is unknown. Do not fill the gap. Review the work as if someone else delivered it. Finding nothing wrong is an acceptable answer.

Do not install a package the task did not name. Confirm an unfamiliar name is a real package, then pin the version you checked. Do not copy an image, a song, a logo, or code this repo is not licensed to use.

## 3. Buyer, supplier, admin, POS

Chrome comes from `package:lani_design`: `LaniPrimaryButton`, `LaniTextField`, `LaniPanel`. One primary action on a screen. The price stays visible in IQD. The next step after that action is obvious in ordinary language.

Check the screen at phone width, in portrait and landscape. No horizontal scroll, no text overflow, no custom cursor, no layout jump, no popup over the primary action. A submit button shows a loading state and stays large enough to tap. A form has an error state and a success state. The error says what failed and how to fix it. A permanent delete asks first. The logo returns home.

Product photos come from the catalog. A large video is not bundled into the app. An image is requested at the size the screen shows. Images that carry meaning have alt text. Lists request one page.

User-facing strings go through l10n: `ckb`, `bad`, `ar`, `en`. Native Sorani and Badini rules still apply. English stays plain.

## 4. Public shop

The public site uses the real Lani domain. The first screen says what Lani Center sells, in real text. The words, including the title, price, and description, are in the first HTML response.

Each public page has one h1, a real title, a meta description, a canonical link, Open Graph tags, a `lang` attribute, and alt text. The browser tab does not say Vite, React, or another framework name. An unknown URL uses the real not-found page. There is a contact path. A shown phone or email can be tapped. Nav and footer links open real pages.

When routes change, update `robots.txt` and the sitemap together. Allow the shop, privacy, and terms. A form that collects a name, phone, or email links the privacy page. That page says what is collected, why, and how to ask for deletion. Signup and checkout link the terms page. A non-essential tracker stays off until the visitor accepts, and it does not run before that. A recurring charge shows the renewal next to the pay action.

No purple gradients, fake reviews, fake metrics, emoji icons, stock photos, AI product photos, hidden fees, or a "made with AI" badge. Production builds do not ship source maps.

## 5. API, tenant, money

Tenant root is `Seller.id`. Buyers, seller staff, and platform operators stay in their own auth tables. Hiding a button is not access control. The handler rejects another seller's id. A chat message is not permission. "Urgent" or "admin" in the text does not change the caller's role.

Validate with the parser already in that module. Do not add Zod. Orders, stock, wallet, and settlement writes that touch more than one table run in `prisma.$transaction`. The server calculates the charged amount. A payment write refuses a second submit. Verify payment webhook signatures before the order changes. A test checkout is not a sale. A third-party call that costs money per use has a limit.

List endpoints return one page. Uploads are limited by type and size, are not world-readable, and a share link expires. Secrets come from the environment, are scoped to one job, and are never committed. Passwords stay hashed. Session cookies stay `httpOnly`, `secure` in production, and `sameSite: 'lax'`. Debug mode stays off in production. Do not pass request text to a shell.

## 6. Done

Repeat the same action and confirm the result stays. A save that disappears on refresh is still open. After a Dart edit, analyze the touched files. After a server edit, typecheck the touched TypeScript. Do not run a full Flutter release build unless the user asked to publish.

Commit on the area branch, push Forgejo (`origin`) first, then `github-backup`, then merge to `main` and fast-forward every `area/*` branch so both computers match. Never force-push `main`.
