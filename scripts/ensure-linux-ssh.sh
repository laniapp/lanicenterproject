#!/usr/bin/env bash
# Keep Linux deploy SSH key-based (no Tailscale checkauth browser prompts).
set -euo pipefail

HOST="${LANI_LINUX_HOST:-100.109.172.92}"
KEY="${LANI_SSH_KEY:-$HOME/.ssh/id_ed25519}"
PUB="${KEY}.pub"

if [[ ! -f "$KEY" || ! -f "$PUB" ]]; then
  echo "Missing $KEY / $PUB — generate: ssh-keygen -t ed25519 -f $KEY -N ''" >&2
  exit 1
fi

echo "==> Probe classic SSH (BatchMode, no browser)"
if ! ssh -o BatchMode=yes -o ConnectTimeout=12 -o IdentitiesOnly=yes -i "$KEY" \
  "root@${HOST}" 'echo ok; hostname'; then
  echo "SSH failed. Ensure Tailscale is up and this pubkey is in root authorized_keys:" >&2
  cat "$PUB" >&2
  exit 1
fi

echo "==> Enforce RunSSH=false + key in authorized_keys + Forgejo origin"
MAC_PUB=$(cat "$PUB")
ssh -o BatchMode=yes -o ConnectTimeout=12 -o IdentitiesOnly=yes -i "$KEY" "root@${HOST}" \
  "MAC_PUB='$MAC_PUB' bash -s" <<'REMOTE'
set -euo pipefail
for home_user in "/root:root" "/home/adminuser:adminuser"; do
  home="${home_user%%:*}"; user="${home_user##*:}"
  mkdir -p "$home/.ssh"; chmod 700 "$home/.ssh"
  touch "$home/.ssh/authorized_keys"; chmod 600 "$home/.ssh/authorized_keys"
  grep -qxF "$MAC_PUB" "$home/.ssh/authorized_keys" || echo "$MAC_PUB" >>"$home/.ssh/authorized_keys"
  chown -R "$user:$user" "$home/.ssh" 2>/dev/null || true
done
# Safe if already false
tailscale set --ssh=false --accept-risk=lose-ssh 2>/dev/null || true
python3 - <<'PY'
import json,subprocess
p=json.loads(subprocess.check_output(["tailscale","debug","prefs"]))
print("RunSSH", p.get("RunSSH"))
if p.get("RunSSH"):
  raise SystemExit("RunSSH still true — fix manually")
PY
BARE=/var/lib/docker/volumes/lanicenter-forgejo_forgejo-data/_data/git/repositories/lani/lanicenterproject.git
REPO=/opt/lanicenter/repo
if [[ -d $REPO/.git && -d $BARE ]]; then
  cd "$REPO"
  url=$(git remote get-url origin 2>/dev/null || true)
  if [[ "$url" != "$BARE" ]]; then
    git remote remove origin 2>/dev/null || true
    git remote add origin "$BARE"
  fi
  git config --local --unset-all remote.origin.promisor 2>/dev/null || true
  git config --local --unset-all remote.origin.partialclonefilter 2>/dev/null || true
  echo "origin=$(git remote get-url origin)"
fi
echo ensure_linux_ssh_ok
REMOTE

echo "OK — use: ssh lanicenter   (or ssh -i $KEY root@$HOST)"
