# Area workers (who works on what)

Owner control board for Lani Center. Edit this file to assign people or AI chats to an area. **One owner per area at a time** (or mark `shared` only when you explicitly allow parallel writers).

Canonical host / path rules: [`DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md).  
**Lock down a second Mac/Cursor account** (job-only): [`WORKER_ACCOUNT_LOCKDOWN.md`](WORKER_ACCOUNT_LOCKDOWN.md).

## Roster (edit me)

| Area | Branch | Allowed paths | Owner | Status | Current task | Updated |
|------|--------|---------------|-------|--------|--------------|---------|
| Server / API | `area/server` | `server/**` | _unassigned_ | free | — | 2026-10-26 |
| Buyer app | `area/buyer` | `lanicenter/**` | _unassigned_ | free | — | 2026-10-26 |
| Supplier app | `area/supplier` | `lanicenter_supplier/**` | _unassigned_ | free | — | 2026-10-26 |
| Admin app | `area/admin` | `lanicenter_admin/**` | _unassigned_ | free | — | 2026-10-26 |
| POS | `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` | _unassigned_ | free | — | 2026-10-26 |
| Design pack | `area/design` | `packages/lani_design/**` | _unassigned_ | free | — | 2026-10-26 |

**Status values:** `free` · `claimed` · `blocked` · `review`

**Owner:** real name, Slack handle, or chat label (e.g. `randa-mac`, `Mac-Buyer-Agent`).

## Meta / agent-ops paths (no area claim required)

These may be edited from **randa-mac** on the current branch without claiming a roster row:

- `.cursor/rules/**`, `.cursor/skills/**`, `.cursor/agents/**`
- `docs/RAND_AGENT_PLAYBOOK.md`, `docs/agent/**`
- Host workflow docs touched for agent ops (`DEV_HOSTS_WORKFLOW.md`, this file)

Do **not** mix those edits with unrelated `lanicenter/**` / `server/**` / other app trees in the same turn unless that area is claimed and in scope.

## How you assign work

1. Pick a free row (or free someone first).
2. Set **Owner**, **Status** → `claimed`, and a short **Current task**.
3. Tell that worker (human or Cursor chat) to open the matching branch and stay inside **Allowed paths**.
4. When the slice is done: PR `area/*` → `main`, then set Owner back to `_unassigned_`, Status `free`, task `—`.

### Starter prompt for a worker chat

```text
You are assigned to <AREA> only.
Branch: area/<name>
Edit only: <allowed paths>
Do not touch other apps, server, or design unless this roster says you own that area.
Read docs/AREA_WORKERS.md and docs/DEV_HOSTS_WORKFLOW.md before editing.
Task: <one sentence>
```

## Rules (non-negotiable)

1. Do **not** create long-lived `cursor/*` topic branches for day-to-day work. Use `area/*` (optional short topic: `area/buyer/fix-glass`).
2. Do **not** edit outside your row’s paths while claimed.
3. Two writers on the same paths = serialize or split the task first.
4. `main` is integration only — merge via PR, never force-push.
5. After merging to `main`, refresh idle area branches:  
   `git checkout area/X && git merge origin/main && git push`.

## Quick commands

```bash
# See remote branches (should be main + area/* only)
git ls-remote --heads origin

# Claim locally (example: buyer on Mac)
git fetch origin
git checkout area/buyer
git merge origin/main   # or reset --hard when intentionally aligning

# List roster from CLI
./scripts/area-workers.sh
```

## Branch policy

| Keep | Delete / avoid |
|------|----------------|
| `main` | Old agent spam: `cursor/*` |
| `area/server` `area/buyer` `area/supplier` `area/admin` `area/pos` `area/design` | Random feature branches that never PR |
