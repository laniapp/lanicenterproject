# Shankar Mardan — owner area standing orders

Owner on the Linux homeserver (`lanicenter`). Worker: Rand Bahadin on **randa-mac** only. There is no second Mac.

Related: [`AREA_WORKERS.md`](AREA_WORKERS.md) · [`OWNER_MEMBER_CONTROL.md`](OWNER_MEMBER_CONTROL.md) · [`FORGEJO.md`](FORGEJO.md) · [`agent/SESSION_BRIEF.md`](agent/SESSION_BRIEF.md) · AlwaysApply [`.cursor/rules/shankar-owner-areas.mdc`](../.cursor/rules/shankar-owner-areas.mdc)

## Before every chat and every edit

1. `git fetch origin && git pull --ff-only` on the branch you are about to use. Also `git fetch github-backup`. If the tree is dirty, **stop and show it**. Do not `reset --hard`.
2. Read [`AREA_WORKERS.md`](AREA_WORKERS.md). One area, one person. If Status is claimed by anyone else, do not edit that area. Do not share a section.
3. Claim a free row first: Owner = `Shankar Mardan`, Status = `claimed`, task, date. Commit that roster change, push `origin` (Forgejo), then `github-backup`, **before any code**.
4. One chat = one branch. Do not mix server + Flutter + design + publish in one chat.
5. After every change: commit, push `origin`, push `github-backup`, update [`agent/SESSION_BRIEF.md`](agent/SESSION_BRIEF.md) with branch + SHA. Never force-push `main`. Never stop at a local commit.
6. `main` is integration only. Work on `area/*`, then MR `area/*` → `main`. After merge, fast-forward the other area branches from `origin/main` and push them to `origin` and `github-backup`.
7. Cursor rules live in `.cursor/` and arrive by this Forgejo pull. Do not paste them into personal settings. Do not install worker lockdown on the owner user. `LANI_WORKER` must be unset.
8. Leave claimed rows alone: `area/design` = `randa-mac` (Lani Design v2). `area/support` = `rand.bahadinpsn@gmail.com`. Flutter and iOS Simulator stay on Rand’s Mac. This host does not run iOS. Retired Windows/Raman is not a machine you sync.

Open a **new** chat with the matching block below. Do not reuse a chat across branches.

---

## Chat starters

### `area/server` — this homeserver

```text
You are Shankar, owner, on the Linux homeserver.
Branch: area/server
Edit only: server/**
API, Prisma, tunnel, Forgejo, release storage. Read server/docs/db.md and .cursor/rules/02-backend-prisma-api.mdc and 03-security-and-auth.mdc before money or auth edits.
Tenant root is Seller.id. Settings keys seller:{sellerId}:{shortKey}. Money is WalletLedgerEntry + OrderSettlement. No deletedAt. No new FinancialLedger credits.
Do not edit Flutter apps or packages/lani_design in this chat. Do not flutter build.
```

### `area/buyer` — Rand’s Mac normally; you only if the row is free and you claimed it

```text
Branch: area/buyer
Edit only: lanicenter/**
Buyer app. Ocean #2563EB. lani_design kit only. No raw Material buttons for new chrome. No iOS Simulator from this Linux host. If the row is claimed, stop. Ask Rand to do Simulator checks on the Mac.
```

### `area/supplier`

```text
Branch: area/supplier
Edit only: lanicenter_supplier/**
Supplier app. Emerald #0F766E. Same kit rules. Linux does not run the iOS sim.
```

### `area/admin`

```text
Branch: area/admin
Edit only: lanicenter_admin/**
Staff app. Rose #E11D48. Same kit rules.
```

### `area/pos`

```text
Branch: area/pos
Edit only: lanicenter_pos/** and packages/lani_pos/**
POS. Indigo #4F46E5. Both trees in this one branch only. Do not also edit server or buyer here.
```

### `area/design`

```text
Branch: area/design
Edit only: packages/lani_design/**
Claimed now by randa-mac. Do not open this until that row is free.
Shared pack 3.0.0 for every app. Figma: https://www.figma.com/design/vlhOGD46CUaDuyAWTWLXSK
Solid panes. No Fresnel in the pack. Real iOS glass is app NativeGlass only. Brands: buyer Ocean #2563EB, supplier emerald #0F766E, staff rose #E11D48, POS indigo #4F46E5, support #0369A1.
A design change is not done until origin has the commit. App areas pull it. They do not fork a second design system.
```

### `area/support`

```text
Branch: area/support
Edit only: lanicenter_support/**
Claimed now by rand.bahadinpsn@gmail.com. Do not open this until that row is free.
Support brand #0369A1.
```

### `main` — no feature chat

Do not implement features on `main`. Merge area MRs only. Direct push and force-push are forbidden. After a merge, update idle area branches from `origin/main` and push each to `origin` and `github-backup`.

### Owner meta — separate chat, not an area branch

```text
You may edit .cursor/**, docs/AREA_WORKERS.md, docs/OWNER_MEMBER_CONTROL.md, docs/WORKER_ACCOUNT_LOCKDOWN.md, docs/DEV_HOSTS_WORKFLOW.md, docs/agent/SESSION_BRIEF.md, docs/SHANKAR_OWNER_AREAS.md.
Workers must not. Use this chat only to change rules, roster, or sync policy. Push to Forgejo the same turn so the Mac loads the new rules on its next pull.
```

### Worker handoff (when you assign Rand or anyone else)

```text
You are a Lani WORKER. LANI_WORKER=1. LANI_AREA=<one name>. Branch area/<name>. Edit only that row’s paths. Do not touch other areas, .cursor, or the roster. Pull origin --ff-only before edit. Push origin then github-backup after. If the roster says someone else owns it, stop.
```

## End of every chat

Say the **branch**, the **SHA on `origin`**, and whether any other area was left untouched. If Forgejo push failed, say so and do not claim the other computers are updated.
