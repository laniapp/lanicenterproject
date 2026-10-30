# Private Forgejo (primary git — nothing public)

Forgejo on the Lani **Linux** host is the day-to-day git remote. GitHub is a **private cold backup** only (`github-backup` remote). Never make either public.

## Endpoints (Tailscale only)

| What | Value |
|------|--------|
| Host | `100.109.172.92` (Tailscale `lanicenter`) |
| Web UI | `http://100.109.172.92:3040/` |
| SSH | `git@lanicenter-git:lani/lanicenterproject.git` (port **3042**) |
| Org / repo | `lani` / `lanicenterproject` (**private**) |
| Admin user | `lanicenter` (password: Linux `/root/forgejo-admin-pass.txt`) |

Install pack: [`server/deploy/forgejo/`](../server/deploy/forgejo/).

**No** Cloudflare hostname, **no** `git.lanicenter.com`, **no** `0.0.0.0` publish. Ports bind Tailscale IP + `127.0.0.1` only.

## Mac SSH config

Classic OpenSSH only (Tailscale = network). **Do not** turn on Tailscale SSH on `lanicenter` — it prompts browser checkauth and breaks unattended deploys.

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

Host lanicenter-git
    HostName 100.109.172.92
    Port 3042
    User git
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

Add the same public key to Linux `authorized_keys` (root + adminuser) **and** Forgejo → Settings → SSH / GPG Keys.

## Remotes

```bash
git remote -v
# origin          git@lanicenter-git:lani/lanicenterproject.git
# github-backup   https://github.com/lanicenter/lanicenterproject.git
```

Daily push/pull uses **`origin`** (Forgejo). Do not push to `github-backup` unless refreshing the cold copy.

## `main` protection

Forgejo branch protection on `main`:

- Direct push disabled (including admins)
- Force-push blocked
- Merge via pull request / MR only (`area/*` → `main`)

Mac still runs [`scripts/install-main-push-guard.sh`](../scripts/install-main-push-guard.sh) as a second layer.

## Privacy checklist

1. `ss -lntp | grep -E '3040|3042'` → `100.109.172.92` / `127.0.0.1` only  
2. Curl public IP `:3040` → timeout / refused  
3. Registration disabled; `REQUIRE_SIGNIN_VIEW`; `FORCE_PRIVATE`  
4. GitHub repo visibility stays **Private** — never `gh repo edit --visibility public`

## GitHub cold backup

**Default after cutover: frozen** (last private snapshot on GitHub). To enable a one-way private push-mirror later: Forgejo → repo Settings → Mirror Settings → push mirror to `https://github.com/lanicenter/lanicenterproject.git` with a fine-scoped PAT. Repo must remain private.

## Backup / restore

Nightly timer: `lanicenter-forgejo-backup.timer` → `/var/lib/lanicenter/backups/forgejo/`.

Manual: `sudo /usr/local/sbin/lanicenter-forgejo-backup`

Restore: stop stack, restore Postgres dump + `forgejo-data` volume tarball, `docker compose up -d`.

## Upgrade

```bash
cd /opt/lanicenter/forgejo
docker compose pull
docker compose up -d
```
