# Dev hosts + area branches (Lani Center)

How to work across **randa-mac** (main developer laptop) and **Linux** (server) without mixing commits or driving the wrong machine.

Canonical agent guide: [`RAND_AGENT_PLAYBOOK.md`](RAND_AGENT_PLAYBOOK.md).

## Machines

| Machine | Role |
|---------|------|
| **Mac** (`randa-mac`) | **Main developer laptop** — Cursor, source, Flutter apps, iOS Simulator / Xcode, commit/push |
| **Linux** (`lanicenter`) | API, Prisma, DB, Cloudflare tunnel, release *storage* under `server/public/.../releases/` |

**Retired:** Windows PC / Raman (`randa-pc`, `D:\lanicenterproject`) — archive only: [`PC_MIGRATION.md`](PC_MIGRATION.md). Do not sync or require for normal work.

**Rule:** the agent that edits Flutter for a platform must run on a machine that can build/run that platform. Do not edit buyer iOS on Linux and puppet the Mac Simulator from a remote Linux agent.

## Area branches

`main` is integration (what ships). Day-to-day work uses **area branches**:

| Branch | Edit only | Default host |
|--------|-----------|--------------|
| `area/server` | `server/**` | Linux |
| `area/buyer` | `lanicenter/**` | Mac |
| `area/supplier` | `lanicenter_supplier/**` | Mac |
| `area/admin` | `lanicenter_admin/**` | Mac |
| `area/pos` | `lanicenter_pos/**`, `packages/lani_pos/**` | Mac |
| `area/design` | `packages/lani_design/**` | Mac (merge before app areas if shared) |
| `area/support` | `lanicenter_support/**` | Mac |

**Meta / agent-ops:** `.cursor/**` and control docs are **owner-only** — see [`AREA_WORKERS.md`](AREA_WORKERS.md) and [`OWNER_MEMBER_CONTROL.md`](OWNER_MEMBER_CONTROL.md).

**Who works on what:** edit the roster in [`AREA_WORKERS.md`](AREA_WORKERS.md). Run `./scripts/area-workers.sh` to print branches + claims. Do not keep long-lived `cursor/*` branches.

### Rules

1. One AI chat / one person → **one area branch** at a time (must match a claimed row in `AREA_WORKERS.md`), except meta/agent-ops paths.
2. Do not edit outside that area’s paths on that branch (app/server code).
3. When a slice is done: open a PR **area → `main`**, then refresh other area branches from `main` (`git checkout area/X && git merge origin/main` or recreate from `main`).
4. Optional topic branches later: `area/buyer/fix-glass`.
5. Never force-push `main`. Prefer small PRs over mega “fix everything” commits.

### No-mix (AI + colleagues)

- **Claim before edit:** update `AREA_WORKERS.md`, then put branch name + allowed paths in the first message of the chat.
- Two writers must not own the same paths in parallel; serialize or split first.
- One AI chat owns one branch; new task → new chat → (usually) same area branch or a short topic branch off it.
- Ban prompts that span API + Flutter + publish + Simulator while another person is mid-work.

## Mac (main laptop — buyer / iOS / Flutter)

### Sync latest from Forgejo (primary — private Tailscale)

See [`FORGEJO.md`](FORGEJO.md). `origin` = Forgejo; `github-backup` = private GitHub cold copy.

```bash
cd ~/Projects/lanicenterproject \
  || cd ~/Documents/flutterprojects/lanicenterproject
./scripts/sync-both.sh
git checkout area/buyer
git pull --ff-only origin area/buyer
git log -1 --oneline
```

Fresh clone (Tailscale required):

```bash
mkdir -p ~/Projects && cd ~/Projects
git clone git@lanicenter-git:lani/lanicenterproject.git
cd lanicenterproject
git checkout area/buyer
# optional: git remote add github-backup https://github.com/lanicenter/lanicenterproject.git
```

### Cursor on Mac

1. **File → Open** the Mac local folder (workspace root = Mac paths).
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
./scripts/sync-both.sh
git checkout area/server
git pull --ff-only origin area/server
# edit server/** only, then PR to main
```

### SSH (never Tailscale checkauth)

Use **classic OpenSSH over the Tailscale IP** with the Mac ed25519 key. Do **not** enable Tailscale SSH (`tailscale set --ssh=…`) on `lanicenter` — that mode forces periodic browser login and breaks agent `BatchMode`.

Mac `~/.ssh/config` (required):

```sshconfig
Host lanicenter lanicenter-api remote-machine
    HostName 100.109.172.92
    User root
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes

Host lanicenter-admin
    HostName 100.109.172.92
    User adminuser
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

Agents / deploys: `ssh lanicenter '…'` or `ssh -i ~/.ssh/id_ed25519 root@100.109.172.92`.

On Linux, keep `RunSSH=false` (`tailscale set --ssh=false --accept-risk=lose-ssh`) and Mac pubkey in `/root/.ssh/authorized_keys` + `/home/adminuser/.ssh/authorized_keys`. `/opt/lanicenter/repo` `origin` must be the **local Forgejo bare**, never GitHub HTTPS.

Do not start `flutter run` for iOS from a Linux agent chat.

## Release builds (randa-mac, explicit ask)

Do **not** auto-build APKs. Only when the user explicitly asks: follow `no-auto-flutter-builds` and the publish-*.mdc rules. Artifacts land under `server/public/.../releases/`. Linux serves those paths; operators deploy artifacts as needed — do not invent Raman/Windows sync.

## Sync habit

- Pull at **task start**, push (branch) at **task end**.
- Forgejo `origin` is the live sync bus. GitHub `github-backup` is the private cold copy. Both machines pull `origin`. Run `./scripts/sync-both.sh` before every edit.
