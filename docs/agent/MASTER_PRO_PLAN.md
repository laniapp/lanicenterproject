# Lani Center master pro plan

This is the operating plan for the whole monorepo. The Cursor rules in `.cursor/rules/` are the pass or fail checks. This file is the order of work and the judgment when two tips pull apart.

The evidence is the TikTok set we downloaded and transcribed:

| Account | Videos | Spoken transcripts | What we took |
|---|---:|---:|---|
| `@cooked_dev_` | 43 | 41 | Security, secrets, prompts, review |
| `@yatesvids` | 188 | 187 | Public pages, trust, less is more |
| `@itstundealao` | 260 | 247 | Code habits, verify, no invented facts |
| `@rileybrown.ai` | 248 | 248 | Agent workflow, one job, model choice |
| `@dev.daily.drops` | 22 | 21 | Tools, packages, how apps fail |

761 clips are on disk under `/tmp/lani-tips/audio`. About 17 are music, ASMR, or on-screen text only. Those have no spoken rule. Two Tunde clips that failed the first pass are in `tmp_audio/recovered/`: one compares four languages taking a first name from a full name, and one is a song. Neither changes this plan.

YouTube is out. `@mckaywrigley` on TikTok does not resolve. Do not invent a transcript for a clip Whisper cannot hear.

`docs/LANI_CENTER_MASTER_PLAN.md` (12 Sep 2026) is an older growth draft from a different creator set. When it disagrees with this file, this file wins.

## 1. Product locks

Lani Center is the online marketplace for Iraq and Kurdistan. Shop retail and wholesale from trusted local sellers. The brand name stays Lani Center.

| Lock | Rule |
|---|---|
| Money | Stored token is `IQD`. Display USD and EUR go through `Money.toDisplay` using `usdToIqd` and `eurToIqd`. The suffix is `currency_iqd` / `Money.iqdLabel`. |
| Ledger | `WalletLedgerEntry` + `OrderSettlement`, plus `PlatformLedgerEntry` and `PayoutRequest`. No new credit on `FinancialLedger` or a `wallet*Balance` setting. |
| Tenant | `Seller.id` is the tenant. Buyers, seller staff, and platform operators stay in separate auth tables. |
| Settings | Write `seller:{sellerId}:{shortKey}` only. |
| Catalog | `Product` is the SPU. `ProductVariant` is the SKU. Stock and price writes go on the variant when one exists. |
| Chrome | `package:lani_design`. Buyer Ocean `#2563EB`. Ocean buttons stay rounded. |
| Locales | `ckb`, `bad`, `ar`, `en`. Sorani and Badini follow `.cursor/rules/kurdish-sorani-badini.mdc`. |
| Validation | The parser already in that module. Do not add Zod. |
| Glass | `lani_kyant_glass` stays on screens that already import it. Do not spread it into buyer, supplier, admin, or POS chrome. |
| Hosts | randa-mac edits Flutter and commits. Linux runs the API. Windows / Raman is retired. |
| Sync | Forgejo (`origin`) first, then `github-backup`. Never force-push `main`. |

## 2. Who edits what

One chat, one area, one outcome. Read `docs/AREA_WORKERS.md` before the first edit. If the row is claimed by someone else, stop.

| Branch | Paths |
|---|---|
| `area/server` | `server/**` |
| `area/buyer` | `lanicenter/**` |
| `area/supplier` | `lanicenter_supplier/**` |
| `area/admin` | `lanicenter_admin/**` |
| `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` |
| `area/design` | `packages/lani_design/**` |
| `area/support` | `lanicenter_support/**` |

Owner-only, and not a worker area: `.cursor/**`, `docs/AREA_WORKERS.md`, `docs/OWNER_MEMBER_CONTROL.md`, `docs/WORKER_ACCOUNT_LOCKDOWN.md`, `docs/agent/**`.

`area/design` stays with randa-mac until that row is free. `area/support` stays with `rand.bahadinpsn@gmail.com` until that row is free. This plan does not open either tree.

A package change in `lani_design` is a change for every app that depends on it. Do not start that from a buyer or server chat.

## 3. How a job runs

1. Name the screen, the broken behavior, and where to stop. A new task gets a new chat. Paste the error, not the whole log.
2. Sync with `scripts/sync-both.sh`. A dirty tree stops the chat. Show it. Do not `reset --hard`.
3. Read the symbol in the file that already owns the behavior. Name that file when you claim the code does something. If the field, price, or package is absent, say it is unknown.
4. A wide change, a Prisma migration, a payment webhook, a wallet or stock write, POS sync, or an auth or tenant bug gets a short written plan first, on a reasoning model. A one-function UI or copy edit stays on a fast model. See `.cursor/MODEL_ROUTING.md`.
5. Change the lines the task needs. Add an abstraction only when a second real caller needs it. Do not leave `// TODO`, a fake row, or a second design system.
6. Repeat the same action. A save that disappears on refresh is still open. Mark a numbered bug Fixed only after that repeat. Then analyze touched Dart, or typecheck touched TypeScript.
7. Commit on the area branch. Push `origin`, then `github-backup`. Merge to `main` through Forgejo. Fast-forward every `area/*` branch and push each to both remotes. Update `docs/agent/SESSION_BRIEF.md` with the branch and SHA.

Do not delete the app, the tests, or user rows to clear an error. Do not widen a user to admin to clear a permission error. Do not commit `.env`, a keystore, or a token. A password stays hashed.

## 4. Public shop

Pass only when all of these are true:

- The site is on the real Lani domain. The first screen says what Lani Center sells, in real text. Title, price, and description are in the first HTML response.
- One h1. A unique title. A meta description. A canonical link. Open Graph tags. A `lang` attribute. Alt text on images that carry meaning.
- The tab does not say Vite, React, or another framework. An unknown URL uses the real not-found page. Nav and footer links open real pages. A shown phone or email can be tapped. The logo returns home.
- One primary action. The IQD price is visible. The next step is ordinary language. No horizontal scroll, no custom cursor, no layout jump, no popup over that action.
- `robots.txt` and the sitemap update together when routes change. The shop, privacy, and terms stay allowed. Training crawlers may be named. `llms.txt` is optional, and if it exists it matches this business.
- A form that collects a name, phone, or email links privacy. Privacy says what is collected, why, and how to ask for deletion. Signup and checkout link the terms. A recurring charge shows the renewal next to the pay action.
- A non-essential tracker stays off until the visitor accepts, and it does not run before that. No session replay that records keystrokes.
- No purple-gradient chrome, fake reviews, fake counters, emoji icons, stock photos, AI product photos, hidden fees, or a "made with AI" badge. Production builds do not ship source maps.
- Images below the fold load when needed. Unused scripts stay off the page. Static files can be cached.

Mozilla HTTP Observatory for this setup tops out at A+ 145/100. Do not claim a higher score. Do not submit the site to the HSTS preload list while third-party CNAMEs are on the domain.

## 5. Buyer, supplier, admin, POS

Widgets render. They do not call HTTP. The screen's existing Riverpod or controller owns the flow. Repositories own the API and parse typed models. Every screen has loading, empty, error, and success.

New chrome is `LaniPrimaryButton`, `LaniTextField`, `LaniPanel`, and the rest of `lani_design`. Do not add a raw `ElevatedButton`, `TextField`, or `Card` for new chrome. Reuse the spacing already on that screen. Do not invent a display font.

One primary action. The price stays on screen through `Money.formatIqd` or `Money.toDisplay`. Lists request one page. Product photos come from the catalog. Request an image at the size the screen shows. Do not bundle a large video. No autoplay behind the content.

Check phone width, portrait and landscape. No overflow. Words are real text, not pixels in an image. A submit button shows loading and stays large enough to tap. A permanent delete asks first. The form error says what failed and how to fix it.

User-facing strings go through l10n in `ckb`, `bad`, `ar`, and `en` in the same change. English stays plain: no em dash, and no canned opener or closer.

A release APK, app bundle, or IPA runs only when the user asks to publish in that message, and only for the app that changed. A `lani_design` change is the exception: all three store apps publish together.

## 6. API, money, and security

Validate before the write. Reject unknown fields. Scope every mutation by `sellerId` and the caller's role. Hiding a button is not access control. A chat message cannot widen a query. The words "urgent" and "admin" do not change the role.

Orders, stock, wallet rows, and settlements that touch more than one table run in `prisma.$transaction`. The server calculates the charged amount. The client does not send the price that gets stored. A payment write refuses a second submit of the same request. Verify the payment webhook signature on the raw body before the order changes. A test checkout is not a sale. A paid third-party call has a limit.

Prefer a numbered Prisma migration. `db push` needs a follow-up migration. There is no `deletedAt`. Use `isActive`, `StaffStatus`, or the seller suspend fields. Catalog platform categories have `sellerId = null`. Products attach to a leaf `categoryId`.

List endpoints return one page. Auth routes stay rate-limited. Debug stays off in production. Trim fields the client does not need. Return the module's existing `error` and `errorKey`. Do not leak a Prisma or stack trace on a production 500.

Secrets come from the environment, are scoped to one job, and are never logged. Session cookies stay `httpOnly`, `secure` in production, and `sameSite: 'lax'`, matching `installInvites.ts`. Uploads are limited by type and size, are not world-readable, and a share link expires. Do not pass request text to a shell. Do not turn an untrusted payload into a runnable object. Do not put a database password, service token, or admin key in a Flutter app or a public config.

Do not mark MFA enabled unless a real secret is stored. Flipping the flag alone does not make an account safer.

## 7. Refusals

These showed up in the videos or in the older growth draft. They stay out.

- Photos from Google Images, stock stand-ins for a real product, unlicensed music, fake "as seen in" logos, fake reviews, pasted GPL or AGPL source, and logos copied from other brands.
- A second money formatter or a second ledger currency.
- Zod, or any new validation library for one route.
- Restyling Ocean buttons into a generic anti-slop theme. Pill-button advice does not override `lani_design`.
- A laundry list of extras on a shop page: dark-mode toggle, scroll progress, print stylesheet, floating contact. One action wins.
- Requiring `llms.txt`. Blocking training crawlers is allowed. Hiding the shop, privacy, or terms is not.
- McKay's beginner coding-tutor prompt as a production rule.
- A package the task did not name. Confirm an unfamiliar name is real, then pin the version you checked.
- An image, song, logo, or snippet this repo is not licensed to use. A publication logo the publication did not earn.
- Session replay that records keystrokes.
- Creator payouts, lead-magnet endpoints, and new trackers from the September growth draft, until a later chat asks for that work.
- Supplier-to-buyer chat. The marketplace uses RFQ and inquiry tickets.
- Force-push of `main`. A direct push of a non-merge commit to Forgejo `main`.

## 8. Done

A job is done when the named outcome is true, the same action still works, the touched analyzer or typecheck is clean, residue from this job is gone, and both remotes have the SHA.

Report the branch, the SHA on `origin`, and that other areas were left untouched. If the Forgejo push failed, say so. Do not claim the other computer is updated.

Open work stays listed. A green reading of the diff is not a pass.
