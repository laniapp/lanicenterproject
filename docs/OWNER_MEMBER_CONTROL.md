# Owner control: invite and operate members

**Owner:** your primary Cursor + Mac login on **randa-mac** (macOS user typically `rand`). Full cross-area access. Do **not** install worker lockdown files into the owner `~/.cursor/`.

**Test member (this pack):** `rand.bahadinpsn@gmail.com` — **worker**, not owner. Assign one area at a time via the roster.

Related: [`AREA_WORKERS.md`](AREA_WORKERS.md) · [`WORKER_ACCOUNT_LOCKDOWN.md`](WORKER_ACCOUNT_LOCKDOWN.md) · [`scripts/area-allowlist.sh`](../scripts/area-allowlist.sh)

---

## How restriction works (layers)

| Layer | What it blocks |
|-------|----------------|
| Roster + Cursor rules | Soft steering — agents must stay in claimed paths |
| Project hooks (`.cursor/hooks/`) | Worker shell: other `area/*` checkout, foreign `git add`, secrets, force-push |
| Git pre-commit (`scripts/git-area-path-guard.sh`) | Commits with files outside allowlist |
| GitHub CODEOWNERS + branch protection | Merges touching owned paths need owner review |
| Cursor Team + separate Mac user | Strongest: member cannot use your login or other repos |

Soft rules alone are **not** 100%. Use all layers for test member.

---

## A. Invite Cursor member (owner dashboard)

1. Sign into Cursor as **owner** (not the Gmail worker).
2. Open **Cursor Dashboard → Team** (or Settings → People / Members).
3. **Invite** `rand.bahadinpsn@gmail.com` as **Member** (not admin).
4. Set team **Run Mode → Auto-review** (not Run Everything).
5. Enable **Privacy Mode** if available.
6. Member accepts email and signs into Cursor with **that** Gmail only.

You cannot complete the invite from the agent — only from the owner dashboard.

## B. Invite GitHub (same person)

1. Invite their GitHub user (same email if possible) to `lanicenter/lanicenterproject` with **Write**, not Admin.
2. Do **not** add them to other private repos.
3. [`CODEOWNERS`](../CODEOWNERS) owner is **`@lanicenter`** (repo admin user).
4. Protect `main` **without GitHub Pro** (this private repo cannot enable Rulesets/branch protection — API 403):
   - Run `./scripts/install-main-push-guard.sh` on every clone (blocks force / non-merge pushes to `main` locally)
   - Workflow `main-push-audit` fails the check if `main` tip is not a merge commit (visibility)
   - Habit: always PR `area/*` → `main` (as in PR #1 / #2)
   - Paid upgrade later: turn on Settings → Branches → protect `main` if you want server-enforced rules

## Ops compatibility checklist (owner)

- [x] Cursor Team invite — **skipped** (not used)
- [ ] GitHub **Write** invite (optional): Settings → Collaborators → add their GitHub user with **Write** so they can push `area/*` branches. Skip if they only use your Mac owner account.
- [x] Area path git hook: `./scripts/install-area-git-hooks.sh` (owner Mac safe; workers also need `LANI_WORKER=1`)
- [x] Free `main` guard (no GitHub Pro): `./scripts/install-main-push-guard.sh` + workflow [`main-push-audit.yml`](../.github/workflows/main-push-audit.yml) (private repos cannot use Rulesets/branch protection without Pro)
- [ ] Personal Team device: phone online → `flutter run -d <id> --profile` (see [`ios-build.md`](ios-build.md))
- [x] Do **not** re-add Associated Domains until paid Apple Developer

### What “GitHub Write invite” means

Giving another person permission to **push code** to `lanicenter/lanicenterproject` on GitHub. Not Cursor. Only needed if they have their own GitHub login and will push from another machine.

## C. Assign work (roster)

1. Edit [`AREA_WORKERS.md`](AREA_WORKERS.md).
2. Set one row: Owner = `rand.bahadinpsn@gmail.com`, Status = `claimed`, Current task = short text.
3. Tell the member:

```text
You are a Lani WORKER (not owner).
Email: rand.bahadinpsn@gmail.com
Branch: area/<name>
LANI_WORKER=1
LANI_AREA=<name>
Edit only the paths for that area in docs/AREA_WORKERS.md.
Read docs/OWNER_MEMBER_CONTROL.md and docs/WORKER_ACCOUNT_LOCKDOWN.md.
```

Current test claim: **support** → `area/support` → `lanicenter_support/**`.

## D. Member machine setup

Prefer a **separate Mac user** (see [`WORKER_ACCOUNT_LOCKDOWN.md`](WORKER_ACCOUNT_LOCKDOWN.md)).

```bash
# As worker user, inside the clone:
cp docs/worker-account/permissions.json ~/.cursor/permissions.json
cp docs/worker-account/hooks.json ~/.cursor/hooks.json
mkdir -p ~/.cursor/hooks
cp docs/worker-account/hooks/*.sh ~/.cursor/hooks/
chmod +x ~/.cursor/hooks/*.sh

echo 'export LANI_WORKER=1' >> ~/.zshrc
echo 'export LANI_AREA=support' >> ~/.zshrc   # match roster

# Install git path guard (every clone):
./scripts/install-area-git-hooks.sh

git fetch origin
git checkout area/support
```

## E. Member day-to-day

1. Only checkout claimed `area/<name>` (hooks block other areas / `main`).
2. Edit only allowlisted paths; commit/push that branch.
3. Open PR `area/<name>` → `main`.
4. Owner reviews/merges; refresh other area branches from `main`.
5. Owner sets roster row back to `_unassigned_` / `free`.

## F. Revoke

1. Cursor Team → remove `rand.bahadinpsn@gmail.com`.
2. GitHub → remove collaborator.
3. Free the roster row.
4. Optionally delete worker Mac user / revoke PAT.

---

## Area → paths (allowlist)

| Area | Branch | Write paths |
|------|--------|-------------|
| Server | `area/server` | `server/**` |
| Buyer | `area/buyer` | `lanicenter/**` |
| Supplier | `area/supplier` | `lanicenter_supplier/**` |
| Admin | `area/admin` | `lanicenter_admin/**` |
| POS | `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` |
| Design | `area/design` | `packages/lani_design/**` |
| Support | `area/support` | `lanicenter_support/**` |

**Meta (owner only):** `.cursor/**`, `docs/AREA_WORKERS.md`, this file, worker lockdown docs.

Server-side support API under `server/**` remains **area/server**, not support.
