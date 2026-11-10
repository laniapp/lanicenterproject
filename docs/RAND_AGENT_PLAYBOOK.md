# Lani Center — Agent playbook

Canonical operating guide for Cursor agents on **randa-mac** (main developer laptop) and **Linux** (server). Thin alwaysApply rules point here for narrative detail.

Related: [`docs/agent/SESSION_BRIEF.md`](agent/SESSION_BRIEF.md) · [`docs/DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md) · [`docs/AREA_WORKERS.md`](AREA_WORKERS.md)

---

## 1. Who this is for

Agents and operators working in this monorepo. Prefer this playbook + `SESSION_BRIEF` over re-pasting old chat threads.

## 2. Host map

| Host | Role |
|------|------|
| **randa-mac** | Main developer laptop — Cursor, source edits, Flutter apps, iOS Simulator / Xcode, commit/push |
| **Linux** | Server only — API, Prisma, tunnel, release storage under `server/public/{site,seller,staff}/releases/` |

**Retired:** Windows PC / **Raman** (`raman@…`, `D:\lanicenterproject`). Do not sync or require. Archive: [`PC_MIGRATION.md`](PC_MIGRATION.md), [`PC_AGENT_PROMPT.md`](PC_AGENT_PROMPT.md).

**Forgejo** (private, Tailscale-only on Linux) is the sync bus: Mac commits and pushes to `origin` → Forgejo. GitHub (`github-backup`) is a private cold backup only — never public. See [`FORGEJO.md`](FORGEJO.md).

## 3. How Rand reports bugs

- CleanShot / Simulator screenshots or short video.
- **Numbered lists** (`1 …`, `2 …`).
- After a pass: `N Fixed` / `N Not fixed`.
- Agents fix **only** what is still Not fixed. Never mark Fixed if unfinished or unverified.

## 4. How Rand talks

- Short Kurdish/English imperatives (“don’t stop until exact”, native iOS glass).
- Prefer **show** (image/path) over long prose.

## 5. Reply style

- Verdict first; cite paths; no recap fluff; no fake “follow-ups needed”.
- If anything remains, list open IDs honestly.

## 6. Area lock + meta paths

- One chat → one area branch and its allowed paths ([`AREA_WORKERS.md`](AREA_WORKERS.md)). Areas: server, buyer, supplier, admin, pos, design, **support** (`lanicenter_support/**`).
- Ask before editing another area’s app/server trees.
- Hard gates: hooks + `scripts/git-area-path-guard.sh` + [`OWNER_MEMBER_CONTROL.md`](OWNER_MEMBER_CONTROL.md).
- **Meta / agent-ops — owner only:** `.cursor/**`, roster, owner/worker lockdown docs. Workers must not write them.

## 7. Bug protocol

1. Map numbers → files.
2. One hypothesis.
3. Smallest correct fix.
4. Verify only open IDs.
5. Pass Definition of Done (§13).
6. Commit + push; update `SESSION_BRIEF`.

Skill: [`.cursor/skills/surgical-debug/SKILL.md`](../.cursor/skills/surgical-debug/SKILL.md).

## 8. Feature protocol

1. One-sentence goal; confirm area branch.
2. Scout → Architect (if schema/API) → Build → Verify.
3. Definition of Done → commit/push → brief.

Skill: [`.cursor/skills/architect-and-build/SKILL.md`](../.cursor/skills/architect-and-build/SKILL.md).

## 9. iOS glass norms

- Prefer native SwiftUI / platform glass for chrome when that is the task; Flutter body stays Flutter.
- No WNM-style fake glass leftovers.
- Dock/sheets/fields: keep hit-testing and PlatformView stacking correct (dedicated high window for tab chrome when Fresnel covers it).

## 10. Design

Always Lani Design Pack / Ocean `#2563EB`. Skill: [`.cursor/skills/lani-design-pack/SKILL.md`](../.cursor/skills/lani-design-pack/SKILL.md). Pack: [`packages/lani_design/DESIGN_PACK.md`](../packages/lani_design/DESIGN_PACK.md).

## 11. DB / money

Read [`server/docs/db.md`](../server/docs/db.md). Prefer `WalletLedgerEntry` + `OrderSettlement`. Do not add new credits to `FinancialLedger` or settings wallet balances. Tenant root = `sellerId`.

### Standing order: “migrate”

When Rand says **migrate** (or “migrate everything”), do **not** ask. Apply pending Prisma migrations **everywhere that matters**, with **Linux live mandatory**:

1. Sync `server/prisma/migrations` onto the homeserver API tree (`/opt/lanicenter/server`).
2. `cd /opt/lanicenter/server && npx prisma migrate deploy` (live `lanicenter` DB).
3. Deploy on Mac local DB too if that environment is in use for the task.
4. Confirm `npx prisma migrate status` is up to date on Linux.
5. Report which migrations applied (or already current). Never stop at Mac-only.

## 12. Publish

Only when the user **explicitly asks** to build or publish (`no-auto-flutter-builds`). Builds on **randa-mac**.

| App | Artifact |
|-----|----------|
| Buyer | `server/public/site/releases/lanicenter.apk` |
| Supplier | `server/public/seller/releases/lanicenter-supplier.apk` |
| Admin | `server/public/staff/releases/lanicenter-admin.apk` |

Do not invent Raman rsync; Linux gets artifacts via normal operator deploy when needed.

## 13. Definition of Done

Every job must be **complete for its requested scope**, free of residue, free of retry thrash, appropriately verified, and honestly reported. AlwaysApply: `job-definition-of-done`.

### Anti-loop

- Same failing action max **2** times without new evidence.
- Same hypothesis max **2** failed verifies → new hypothesis or clear blocker.
- No wait→retry→wait without new observed state.
- Anti-loop ≠ abandon.

### Never unfinished / never residue

1. Claimed outcomes met, or listed open with reason.
2. No stubs / “TODO later” from this job.
3. Remove temps, `.bak`, debug prints, dead code, unused imports/assets you added.
4. No duplicate old+new paths left live.
5. No new N+1 / redundant calls you introduced; match Lani patterns.
6. Verify per matrix below.
7. Meaningful edits → commit + push; update `SESSION_BRIEF`; no secrets.
8. Honest open list if anything remains.

### Verify matrix

| Job type | Minimum verify |
|----------|----------------|
| Rules/docs pack | Grep active rules for Raman/auto-APK contradictions; push; `HEAD == origin` |
| Flutter UI / glass | Those bug IDs via sim/screenshot path |
| Dart logic | Analyze/lints clean of **new** issues on touched files |
| Server/API | Endpoint reasoning + tenant safety in the diff |
| Money/auth | Extra caution; strict-audit / staff-code-reviewer when non-trivial |
| Publish (if asked) | Build succeeds; artifact in documented path |

### Also required

- No visible regression in the flow you touched.
- No secrets or local absolute machine paths committed.
- No force-push `main`; no amend of others’ commits.
- No cross-area app edits without asking.
- Prefer real fixes over permanent “temporary” hacks.
- UI: Design Pack / Ocean; iOS glass: no fake WNM leftovers.
- User-visible copy: do not break Kurdish/RTL on screens you touch.

### Done gate

```text
[ ] Scope complete for requested IDs
[ ] No retry thrash (or blocker reported)
[ ] Residue removed
[ ] Verify step done
[ ] Commit + push + SESSION_BRIEF when meaningful edits
[ ] Honest open list OR nothing left
```

## 14. Token anti-patterns

- Re-pasting long chat history instead of `SESSION_BRIEF` / playbook.
- Whole-monorepo reads; parallel scouts on the same tree.
- Auto APK after every UI tweak.
- Re-reading DESIGN_PACK / db.md every turn.
- Retry thrash; essay answers; Raman SSH rituals.

## 15. Faster feature checklist

1. Claim area (if app/server) → correct branch.
2. Read `SESSION_BRIEF`.
3. Surgical Grep/Read.
4. Build → verify → DoD gate → commit/push → brief.

## 16. Secrets / out of scope

Never commit `.env`, `*.jks`, `key.properties`, credentials. Never force-push `main`.

## 17. Personal vs project rules

Project `always-save-everywhere` **overrides** personal “only commit when asked” for this repo. Operators may relax the personal rule for Lani to reduce agent confusion. Release builds still require an explicit ask (`no-auto-flutter-builds`).
