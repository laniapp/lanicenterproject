---
name: architect-and-build
description: End-to-end Lani Center feature workflow (Scout -> Architect -> Build -> Verify)
---
1. Confirm area branch + allowlist (`docs/AREA_WORKERS.md`, `scripts/area-allowlist.sh`).
2. Discovery (`codebase-scout`): locate existing models, routes, or UI.
3. Blueprint (`principal-architect`): migrations, API, Flutter state — read `server/docs/db.md` when schema/money.
4. Build (`precision-builder`): backend first when API/schema, then Flutter; Design Pack for chrome.
5. Verify: types/lints + DoD gate (`job-definition-of-done` / playbook).
6. Commit + push (`always-save-everywhere`); update `docs/agent/SESSION_BRIEF.md`.

Do not cross areas without asking. No auto APK unless user explicitly asks.
