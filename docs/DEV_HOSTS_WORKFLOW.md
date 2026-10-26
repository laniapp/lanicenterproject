# Dev hosts + area branches (Lani Center)

How to work across Linux, Mac, and Windows without mixing commits or puppeting the Simulator from a remote agent.

## Machines

| Machine | Role |
|---------|------|
| **Linux** (`lanicenter`) | API, Prisma, DB, Cloudflare tunnel, release *storage* under `server/public/.../releases/` |
| **Mac** (`randa-mac`) | iOS Simulator / Xcode; buyer UI day-to-day |
| **Windows PC** (`randa-pc`) | Android/Windows builds and publish into Linux releases |

**Rule:** the agent that edits Flutter for a platform must run on a machine that can build/run that platform. Do not edit buyer iOS on Linux and drive Mac Terminal via Computer Use for the inner loop.

## Area branches

`main` is integration (what ships). Day-to-day work uses **area branches**:

| Branch | Edit only | Default host |
|--------|-----------|--------------|
| `area/server` | `server/**` | Linux |
| `area/buyer` | `lanicenter/**` | Mac |
| `area/supplier` | `lanicenter_supplier/**` | PC / Mac |
| `area/admin` | `lanicenter_admin/**` | PC / Mac |
| `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` | PC |
| `area/design` | `packages/lani_design/**` | whoever is theming; merge before app areas if shared |

**Who works on what:** edit the roster in [`AREA_WORKERS.md`](AREA_WORKERS.md). Run `./scripts/area-workers.sh` to print branches + claims. Do not keep long-lived `cursor/*` branches.

### Rules

1. One AI chat / one person → **one area branch** at a time (must match a claimed row in `AREA_WORKERS.md`).
2. Do not edit outside that area’s paths on that branch.
3. When a slice is done: open a PR **area → `main`**, then refresh other area branches from `main` (`git checkout area/X && git merge origin/main` or recreate from `main`).
4. Optional topic branches later: `area/buyer/fix-glass`.
5. Never force-push `main`. Prefer small PRs over mega “fix everything” commits.

### No-mix (AI + colleagues)

- **Claim before edit:** update `AREA_WORKERS.md`, then put branch name + allowed paths in the first message of the chat.
- Two writers must not own the same paths in parallel; serialize or split first.
- One AI chat owns one branch; new task → new chat → (usually) same area branch or a short topic branch off it.
- Ban prompts that span API + Flutter + publish + Simulator while another person is mid-work.

## Mac handoff (buyer / iOS)

### Sync latest from GitHub

```bash
cd ~/Projects/lanicenterproject \
  || cd ~/Documents/flutterprojects/lanicenterproject
git fetch origin
git checkout area/buyer
git reset --hard origin/area/buyer
git log -1 --oneline
```

Fresh clone:

```bash
mkdir -p ~/Projects && cd ~/Projects
git clone https://github.com/lanicenter/lanicenterproject.git
cd lanicenterproject
git checkout area/buyer
```

### Cursor on Mac

1. **File → Open** the Mac local folder (workspace root = Mac paths). Do **not** use the Linux `remote-machine` workspace for iOS UI.
2. Start a **new chat**. Example first message:

   > Workspace is Mac local `area/buyer`. Only edit `lanicenter/**` (ask before `packages/lani_design`). Run on iPhone 18 Pro Simulator. API is on Linux — do not redeploy server unless I ask.

3. Run:

```bash
cd lanicenter
flutter pub get
flutter run -d "iPhone 18 Pro"
```

4. Point the app at `https://api.lanicenter.com` or Tailscale `http://100.109.172.92:3010` / `http://lanicenter:3010`.

## Linux (API only)

```bash
git fetch origin
git checkout area/server
git merge origin/main   # or reset --hard when intentionally aligning
# edit server/** only, then PR to main
```

Do not start `flutter run` for iOS from a Linux agent chat.

## Windows PC (ship)

Follow [PC_MIGRATION.md](PC_MIGRATION.md). Build/publish APKs and desktop installers there; copy artifacts into Linux release paths.

## Sync habit

- Pull at **task start**, push (branch) at **task end**.
- GitHub is the human sync bus — not a hot-reload pipe between Linux and Mac.
