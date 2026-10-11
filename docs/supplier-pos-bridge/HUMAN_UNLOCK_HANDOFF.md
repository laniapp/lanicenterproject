# Human unlock handoff (supplier ↔ POS)

Agent cannot redeploy production `lanicenter-api` until GitHub Actions secrets exist (see below). Origin has no workflow-run command. Do **not** mark supplier goal complete until these three steps pass.

**One-command unlock audit** (after each human step):

```bash
./scripts/check-parity-unlock.sh
# expect RESULT: PASS (automated gates) only after proxy redeploy + doc unlock markers;
# physical Android/Windows Phase E still listed as TODO and required before LIVE.
```

## 1) Redeploy main API (`lanicenter-api` / `:3010`)

**Preferred (once secrets exist):** GitHub → **Actions** → **Deploy lanicenter-api** → **Run workflow**  
(workflow: `.github/workflows/deploy-lanicenter-api.yml`, `workflow_dispatch`).

Required repository secrets: `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`.  
Optional: `DEPLOY_PATH` (absolute path to `lanicenterproject` on the host).  
Default ref input: `cursor/rename-sana-to-lani-f9e2`. Host must be SSH-reachable from the runner (or use a self-hosted runner on the builds-only box).

**Manual fallback** on the **production Linux host** (see `server/docs/builds-only-host.md`):

```bash
cd /path/to/lanicenterproject   # or ~/.local/share/lanicenter/current-server
git fetch origin && git checkout cursor/rename-sana-to-lani-f9e2
cd server && npm ci && npm run build
sudo systemctl restart lanicenter-api.service
```

Verify (Content-Type-only login must be **≠ 404**; expect **401**):

```bash
./scripts/verify-pos-api-proxy.sh
# or:
curl -sS -o /dev/null -w '%{http_code}\n' -X POST https://api.lanicenter.com/api/pos/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"x","password":"y"}'
```

## 2) Android debug APK (physical Phase E)

Reassemble agent artifact, then install:

```bash
# Prefer catalog-bridge debug APK when on supplier tip; else phase-e parts:
cat /opt/cursor/artifacts/lani-pos-debug-catalog-bridge.apk.part* > /tmp/lani-pos-debug.apk \
  || cat /opt/cursor/artifacts/lani-pos-debug-phase-e.apk.part* > /tmp/lani-pos-debug.apk
adb install -r /tmp/lani-pos-debug.apk
# Meta: /opt/cursor/artifacts/lani-pos-debug-catalog-bridge.txt (or *-phase-e.txt)
# Or CI: Actions → POS Android → artifact lanicenter-pos-android-debug
# Or local: adb install -r lanicenter_pos/build/app/outputs/flutter-apk/app-debug.apk
```

Run E1–E10 + E12 per `docs/POS_PHONE_PC_PARITY.md` → Physical QA handoff. Offline login: `admin` / `Lonaxan21`. Live sync URL: `https://api.lanicenter.com/api/pos`.

## 3) Windows Setup.exe QA — PR #12

Follow **[PR #12](https://cursor.com/codebase/sanacenter/lanicenterproject/pull/12)** (`cursor/pos-setup-exe-human-steps-fcff`):

```bash
# After gh auth login (or GH_TOKEN with actions:write):
gh workflow run pos-windows.yml --ref cursor/rename-sana-to-lani-f9e2
gh run watch
gh run download <run-id> -n lanicenter-pos-windows-setup
```

Or UI: **Actions → POS Windows → Run workflow** → download `lanicenter-pos-windows-setup` (`lanicenter-pos-windows.exe`) / `lanicenter-pos-windows-bundle`. Install Setup.exe; run E1/E2/E4–E11 (+ E12).
