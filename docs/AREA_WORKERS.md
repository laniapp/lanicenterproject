# Area workers (who works on what)

Owner control board for Lani Center. Edit this file to assign people or AI chats to an area. **One owner per area at a time** (or mark `shared` only when you explicitly allow parallel writers).

Canonical host / path rules: [`DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md).  
**Owner operates members:** [`OWNER_MEMBER_CONTROL.md`](OWNER_MEMBER_CONTROL.md).  
**Lock down a worker Mac/Cursor account:** [`WORKER_ACCOUNT_LOCKDOWN.md`](WORKER_ACCOUNT_LOCKDOWN.md).  
**Path allowlist SoT:** [`scripts/area-allowlist.sh`](../scripts/area-allowlist.sh).

## Roster (edit me)

| Area | Branch | Allowed paths | Owner | Status | Current task | Updated |
|------|--------|---------------|-------|--------|--------------|---------|
| Server / API | `area/server` | `server/**` | _unassigned_ | free | — | 2026-10-29 |
| Buyer app | `area/buyer` | `lanicenter/**` | _unassigned_ | free | — | 2026-10-28 |
| Supplier app | `area/supplier` | `lanicenter_supplier/**` | `Shankar Mardan` | claimed | Supplier app work | 2026-10-29 |
| Admin app | `area/admin` | `lanicenter_admin/**` | _unassigned_ | free | — | 2026-10-26 |
| POS | `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` | _unassigned_ | free | — | 2026-10-26 |
| Design pack | `area/design` | `packages/lani_design/**` | `randa-mac` | claimed | Lani Design v2 3.0.0 | 2026-10-29 |
| Support desk | `area/support` | `lanicenter_support/**` | `rand.bahadinpsn@gmail.com` | claimed | Test worker lockdown | 2026-10-27 |
| Admin app | `area/admin` | `lanicenter_admin/**` | _unassigned_ | free | — | 2026-10-26 |
| POS | `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` | _unassigned_ | free | — | 2026-10-26 |
| Design pack | `area/design` | `packages/lani_design/**` | `randa-mac` | claimed | Lani Design v2 3.0.0 | 2026-10-29 |
| Support desk | `area/support` | `lanicenter_support/**` | `rand.bahadinpsn@gmail.com` | claimed | Test worker lockdown | 2026-10-27 |

**Status values:** `free` · `claimed` · `blocked` · `review`

**Owner column:** real name, Slack handle, chat label, or member email (e.g. `randa-mac`, `rand.bahadinpsn@gmail.com`).

## Meta / agent-ops — owner only

These paths are **owner-only** (not a worker area claim):

- `.cursor/rules/**`, `.cursor/skills/**`, `.cursor/agents/**`, `.cursor/hooks/**`
- `docs/AREA_WORKERS.md`, `docs/OWNER_MEMBER_CONTROL.md`, `docs/WORKER_ACCOUNT_LOCKDOWN.md`, `docs/worker-account/**`
- Host workflow docs when changing agent-ops policy

Workers must not write these trees (hooks + `scripts/git-area-path-guard.sh`).

## How you assign work

1. Pick a free row (or free someone first).
2. Set **Owner**, **Status** → `claimed`, and a short **Current task**.
3. Tell that worker to open the matching branch, set `LANI_WORKER=1` + `LANI_AREA=<name>`, and stay inside **Allowed paths**.
4. When the slice is done: PR `area/*` → `main`, then set Owner back to `_unassigned_`, Status `free`, task `—`.

### Starter prompt for a worker chat

```text
You are a Lani WORKER (not owner).
Branch: area/<name>
LANI_WORKER=1
LANI_AREA=<name>
Edit only: <allowed paths>
Do not touch other apps, server, design, .cursor, or roster docs.
Read docs/AREA_WORKERS.md, docs/OWNER_MEMBER_CONTROL.md, docs/WORKER_ACCOUNT_LOCKDOWN.md.
Task: <one sentence>
```

## Rules (non-negotiable)

1. Do **not** create long-lived `cursor/*` topic branches for day-to-day work. Use `area/*` (optional short topic: `area/buyer/fix-glass`).
2. Do **not** edit outside your row’s paths while claimed.
3. Two writers on the same paths = serialize or split the task first.
4. `main` is integration only — merge via PR, never force-push.
5. After merging to `main`, refresh idle area branches:  
   `git checkout area/X && git merge origin/main && git push`.
6. Workers cannot checkout `main` or another `area/*` than their claim (enforced by hooks when `LANI_WORKER=1`).

## Quick commands

```bash
# See remote branches (should be main + area/* only)
git ls-remote --heads origin

# Claim locally (example: support worker)
git fetch origin
git checkout area/support
git merge origin/main   # or reset --hard when intentionally aligning

# Install commit path guard
./scripts/install-area-git-hooks.sh

# List roster from CLI
./scripts/area-workers.sh
```

## Branch policy

| Keep | Delete / avoid |
|------|----------------|
| `main` | Old agent spam: `cursor/*` |
| `area/server` `area/buyer` `area/supplier` `area/admin` `area/pos` `area/design` `area/support` | Random feature branches that never PR |
