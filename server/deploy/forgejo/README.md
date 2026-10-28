# Private Forgejo (nothing public)

Tailscale-only git host for Lani Center. See also [`docs/FORGEJO.md`](../../../docs/FORGEJO.md).

## Install (Linux)

```bash
# From a checkout that has this folder, as root:
sudo bash server/deploy/forgejo/install.sh
# Or after rsync to /tmp/forgejo-pack:
sudo FORGEJO_DEST=/opt/lanicenter/forgejo bash install.sh
```

1. Open `FORGEJO_ROOT_URL` **only from a Tailscale Mac** (never Cloudflare).
2. Create the **owner admin** account (registration stays disabled after install lock).
3. Org `lanicenter` → repo `lanicenterproject` → **Private**.
4. Protect `main`: no direct push, no force-push, require pull request.

## Privacy checklist

- [ ] `ss -lntp | grep 3000` shows `100.109.172.92` and/or `127.0.0.1` only — **not** `0.0.0.0`
- [ ] Public IP curl times out / refused
- [ ] Anonymous browser hits login wall
- [ ] `DISABLE_REGISTRATION` / `REQUIRE_SIGNIN_VIEW` / `FORCE_PRIVATE` on
- [ ] No `git.lanicenter.com` Cloudflare route

## Backup

`systemctl list-timers | grep forgejo` — runs `backup.sh` → `/var/lib/lanicenter/backups/forgejo/`.

Manual: `sudo /usr/local/sbin/lanicenter-forgejo-backup`

## Upgrade

```bash
cd /opt/lanicenter/forgejo
docker compose pull
docker compose up -d
```
