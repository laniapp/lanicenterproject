# Worker account lockdown (Lani Center only)

**Owner account (`rand` / your Cursor login on randa-mac):** full access — do not apply worker lockdown files to it. How you invite and operate members: [`OWNER_MEMBER_CONTROL.md`](OWNER_MEMBER_CONTROL.md).

**Worker account:** locked to Lani Center job only, assigned via [`AREA_WORKERS.md`](AREA_WORKERS.md). Test member email: `rand.bahadinpsn@gmail.com` (worker, not owner).

## What Cursor can and cannot do

| Goal | Reality |
|------|---------|
| Lock a Cursor login so it *cannot open any other repo* | **Not available** on personal/Teams as a hard “repo allowlist only.” Enterprise has blocklists / MDM / Allowed Team IDs — still not “this Mac user may only code Lani.” |
| Restrict what the **agent** may run/edit in this repo | **Yes** — hooks + `permissions.json` + area rules (this pack). |
| Restrict GitHub to one org/repo | **Yes** — invite worker as collaborator / org member with access only to `lanicenter/lanicenterproject`. |
| Restrict the **Mac** so the person only sees Lani work | **Yes** — separate standard macOS user + only this clone + Screen Time / app limits. |

Hard security = **separate Mac user + separate Cursor login + GitHub scoped to this repo + worker hooks**. Soft steering alone is not enough if they can open Finder and clone something else.

## Recommended setup (strong)

### 1. Create Mac user `laniworker` (standard, not admin)

```bash
# On owner session — will prompt for admin password
sudo ./docs/worker-account/setup-mac-worker.sh
```

Or System Settings → Users & Groups → Add User → **Standard**.

- Home: `/Users/laniworker`
- Only clone: `/Users/laniworker/Projects/lanicenterproject`
- Do **not** give admin, sudo, or access to `/Users/rand`

Share the booted Simulator with the worker (same Mac, Fast User Switching is OK; Simulator is per-user — prefer **stay logged into owner GUI** and have worker use Cursor under `laniworker` *or* run Simulator under the same GUI session the worker uses). Practical Mac pattern:

1. Owner keeps Xcode/Simulator logged in as `rand` **or**
2. Worker session boots Simulator itself: `open -a Simulator` then `flutter run -d "iPhone 18 Pro"`.

### 2. Separate Cursor account for the worker

1. Worker signs into Cursor with **their** email (not yours).
2. You invite them to your Cursor Team (if you have one) and set dashboard **Run Mode → Auto-review** (not Run Everything).
3. Enforce Privacy Mode on the team if available.
4. On the **worker Mac user only**, install lockdown files (do **not** copy these into owner `~/.cursor/`):

```bash
# As laniworker:
cp docs/worker-account/permissions.json ~/.cursor/permissions.json
cp docs/worker-account/hooks.json ~/.cursor/hooks.json
mkdir -p ~/.cursor/hooks
cp docs/worker-account/hooks/*.sh ~/.cursor/hooks/
chmod +x ~/.cursor/hooks/*.sh
# Force worker mode for hooks that also exist in the repo:
echo 'export LANI_WORKER=1' >> ~/.zshrc
echo 'export LANI_AREA=support'   # or buyer|server|supplier|admin|pos|design — must match roster
# Also install git path guard inside the clone:
# ./scripts/install-area-git-hooks.sh
```

### 3. GitHub: one repo only

- Invite the worker GitHub user to `lanicenter/lanicenterproject` with **Write** (or less).
- Do **not** add them to other private repos/orgs.
- Prefer a fine-grained PAT / SSH key used only for this clone.
- Workers push only to their claimed `area/*` branch — never force-push `main`.

### 4. Assign work

Edit [`AREA_WORKERS.md`](AREA_WORKERS.md): set Owner, Status `claimed`, Current task. Open Cursor **as the worker**, checkout that `area/*` branch, paste the starter prompt from the roster doc.

### 5. Run on iOS Simulator (buyer)

```bash
cd ~/Projects/lanicenterproject
git fetch origin && git checkout area/buyer && git merge origin/main
cd lanicenter
flutter pub get
open -a Simulator
flutter run -d "iPhone 18 Pro"
```

API: `https://api.lanicenter.com` (or Tailscale Linux). Workers must **not** redeploy server unless roster says they own `area/server`.

## Repo hooks (always present, owner-safe)

Project hooks in `.cursor/hooks.json` **no-op for owner** (`USER=rand` or `LANI_OWNER=1`). When `LANI_WORKER=1` (or username is not the owner allowlist), they:

- Block shell that leaves the repo, hits other homes, or runs destructive git (`push --force`, `reset --hard` outside area, etc.)
- Block edits outside the claimed area paths
- Remind the agent of area + roster at session start

## Owner checklist

- [ ] Keep secrets (`.env`, keystores, PFX) out of worker home; use `.cursorignore` / never copy
- [ ] Only you remain admin on this Mac
- [ ] Worker Cursor is not signed into your account
- [ ] Roster in `AREA_WORKERS.md` is the source of truth for who owns which area
- [ ] After worker finishes: free the roster row; PR `area/*` → `main`

## Weaker option (same Mac user, second Cursor login)

Possible but **weak**: they still have your filesystem. Use only for trusted people. Still install worker `permissions.json` + set `LANI_WORKER=1` in that account’s shell profile, and rely on GitHub + roster.
