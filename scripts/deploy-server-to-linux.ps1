# Deploy server from Windows PC → Linux (optimized production build).
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1
#   powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1 -WithReleases

param(
  [string]$RemoteHost = "adminuser@100.109.172.92",
  [string]$SshKey = "$env:USERPROFILE\.ssh\id_ed25519_lanicenter",
  [switch]$WithReleases,
  [switch]$SkipRestart
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path $PSScriptRoot -Parent
$RemoteRoot = "/opt/lanicenter"
$Stage = Join-Path $ProjectRoot "_deploy_stage"
$Tar = Join-Path $Stage "server-deploy.tgz"

Write-Host "==> Deploy server: $ProjectRoot -> $RemoteHost"

if (Test-Path $Stage) { Remove-Item -Recurse -Force $Stage }
New-Item -ItemType Directory -Force -Path $Stage | Out-Null

Push-Location (Join-Path $ProjectRoot "server")
tar -czf $Tar `
  --exclude=node_modules `
  --exclude=dist `
  --exclude=.env `
  --exclude=deploy/mail `
  --exclude=deploy/run `
  --exclude=public/site/releases `
  --exclude=public/seller/releases `
  --exclude=public/staff/releases `
  --exclude=public/uploads `
  . 2>&1 | Out-Null
Pop-Location

Write-Host "    tarball: $([math]::Round((Get-Item $Tar).Length / 1MB, 2)) MB"
scp -i $SshKey -o IdentitiesOnly=yes $Tar "${RemoteHost}:/tmp/server-deploy.tgz"

$skip = if ($SkipRestart) { "1" } else { "0" }
# Single-quoted here-string so PowerShell does not expand $p / $(tr …) meant for remote bash.
$remote = @'
set -euo pipefail
mkdir -p '__REMOTE_ROOT__/server'
cd '__REMOTE_ROOT__/server'
echo '==> Extract server tree'
# Keep data-root symlinks for uploads/releases (never replace with tarball dirs)
for p in public/uploads public/site/releases public/seller/releases public/staff/releases; do
  if [ -L "$p" ]; then
    mv "$p" "/tmp/lani-keep-$(echo "$p" | tr / _)"
  fi
done
tar xzf /tmp/server-deploy.tgz
rm -f /tmp/server-deploy.tgz
for p in public/uploads public/site/releases public/seller/releases public/staff/releases; do
  keep="/tmp/lani-keep-$(echo "$p" | tr / _)"
  if [ -L "$keep" ]; then
    rm -rf "$p"
    mv "$keep" "$p"
  elif [ ! -e "$p" ]; then
    case "$p" in
      public/uploads) ln -sfn /var/lib/lanicenter/uploads "$p" ;;
      public/site/releases) ln -sfn /var/lib/lanicenter/releases/site "$p" ;;
      public/seller/releases) ln -sfn /var/lib/lanicenter/releases/seller "$p" ;;
      public/staff/releases) ln -sfn /var/lib/lanicenter/releases/staff "$p" ;;
    esac
  fi
done
echo '==> npm ci + build'
npm ci --omit=optional
npm install --include=optional sharp
npm run build
echo '==> prisma migrate deploy'
npx prisma migrate deploy
echo '==> POS API build'
if [ -d pos-api ]; then
  cd pos-api
  npm ci --omit=optional
  npm run build
  cd ..
fi
echo '==> clean repo junk'
bash deploy/scripts/linux-clean.sh
echo '==> ensure HOST_* canonical order (supplier/admin mains)'
bash deploy/scripts/ensure-host-aliases.sh
if [ '__SKIP_RESTART__' != '1' ]; then
  # Drop orphaned manual node dist/server.js so systemd can bind :3010
  if command -v fuser >/dev/null 2>&1; then
    fuser -k 3010/tcp 2>/dev/null || true
    sleep 1
  fi
  sudo /usr/bin/systemctl restart lanicenter-api.service 2>/dev/null || sudo /usr/bin/systemctl restart lani-center-api.service 2>/dev/null || true
  if [ -f pos-api/deploy/.env ]; then
    if systemctl list-unit-files lanicenter-pos-api.service 2>/dev/null | grep -q lanicenter-pos-api; then
      sudo /usr/bin/systemctl restart lanicenter-pos-api.service 2>/dev/null || true
    elif [ -f pos-api/deploy/scripts/install-autostart.sh ]; then
      echo '==> install lanicenter-pos-api (first run)'
      sudo bash pos-api/deploy/scripts/install-autostart.sh || true
    fi
  fi
  for legacy in sana-center-api sana-center-tunnel; do  # pre-Lani unit names
    sudo /usr/bin/systemctl stop "$legacy" 2>/dev/null || true
    sudo /usr/bin/systemctl disable "$legacy" 2>/dev/null || true
    sudo /usr/bin/systemctl mask "$legacy" 2>/dev/null || true
  done
  sleep 2
  curl -sf -H 'Accept: application/json' http://127.0.0.1:3010/api/health | head -c 200 || true
  echo
  curl -sf -H 'Accept: application/json' http://127.0.0.1:3010/api/pos/health | head -c 200 || true
  echo
fi
echo '==> deploy complete'
'@
$remote = $remote.Replace('__REMOTE_ROOT__', $RemoteRoot).Replace('__SKIP_RESTART__', $skip)

$remote | ssh -i $SshKey -o IdentitiesOnly=yes $RemoteHost "bash -s"

if ($WithReleases) {
  Write-Host "==> Syncing release binaries to Linux /var/lib/lanicenter/releases"
  foreach ($surface in @("site", "seller", "staff")) {
    $localRel = Join-Path $ProjectRoot "server\public\$surface\releases"
    if (-not (Test-Path $localRel)) { continue }
    $remoteDir = "/var/lib/lanicenter/releases/$surface"
    ssh -i $SshKey -o IdentitiesOnly=yes $RemoteHost "mkdir -p $remoteDir"
    Get-ChildItem $localRel -File | ForEach-Object {
      scp -i $SshKey -o IdentitiesOnly=yes $_.FullName "${RemoteHost}:$remoteDir/"
    }
  }
}

Write-Host "Done."
