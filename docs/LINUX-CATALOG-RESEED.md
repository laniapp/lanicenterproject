# Linux RDP — diverse catalog re-seed

**When:** PC Tailscale SSH is blocked; prod catalog has only **11** image ASIN buckets.

**Pack on PC:** `D:\lanicenterproject\_catalog_repair_pack.tgz`  
Or stage to Desktop:

```powershell
powershell -ExecutionPolicy Bypass -File server/scripts/stage-catalog-pack-for-rdp.ps1
```

## On Linux (RDP terminal)

**Option A — one command (PC pack server must be running):**

```bash
cd /opt/lanicenter/server
bash scripts/fetch-and-run-reseed-from-pc.sh
```

**Option B — manual pack copy:**

```bash
cd /opt/lanicenter/server
curl -fsSL -o /tmp/lani-catalog-reseed-pack.tgz http://100.88.218.37:8765/lani-catalog-reseed-pack.tgz
tar xzf /tmp/lani-catalog-reseed-pack.tgz
bash RUN-RESEED-DIVERSE-CATALOG.sh
```

**Option C — after `git pull` on Linux (pool already in repo):**

```bash
cd /opt/lanicenter/server
bash RUN-RESEED-DIVERSE-CATALOG.sh
```

**Runtime:** ~20–45 min (5000 Amazon seed + remirror + localize + 500 marketplace URLs).

**Success looks like:** audit prints `dropship` ~5500, `_audit-upload-coverage` shows `missingDisk=0`.

**Title-only interim** (no wipe/reseed — if you need quick title fix before full reseed):

```bash
bash RUN-CATALOG-REPAIR.sh
```

## Verify from PC (after reseed + ~10 min cooldown)

Use **Tailscale LAN** when `api.lanicenter.com` returns 429:

```powershell
$LAN = 'http://100.109.172.92:3010'
powershell -ExecutionPolicy Bypass -File server/scripts/verify-diversity-gate.ps1 -ApiBase $LAN
powershell -ExecutionPolicy Bypass -File server/scripts/verify-catalog-repair.ps1 -ApiBase $LAN
```

Or prod when not rate-limited:

```powershell
powershell -ExecutionPolicy Bypass -File server/scripts/verify-catalog-repair.ps1
powershell -ExecutionPolicy Bypass -File server/scripts/verify-diversity-gate.ps1
```

**Ship gate:** `uniqueImageAsins >= 40` (was 11).

## SSH for deploy

Use classic OpenSSH (`ssh lanicenter` / `ssh lanicenter-admin`) — **not** Tailscale SSH checkauth. See [`DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md) § SSH.

```powershell
powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1
```
