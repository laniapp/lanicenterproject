# Ops owner door (live)

Only **Rand Bahadin** (`rand.bahadinpsn@gmail.com`) and **Shankar Mardan** (`shankarmardan2@gmail.com`) may sign in to platform ops (admin app and every `/api/platform` route, including APK downloads).

## Rules

- Active + role `OWNER` + allowlisted email.
- Either owner can deactivate the other immediately; neither can delete the other.
- Reactivating a deactivated ops owner needs **both** owners to approve after the latest deactivate. One approval stays `pending_approval` (HTTP 202) — the admin app must show that, not pretend login/reactivation succeeded.
- Staff has no ops permission and no ops navigation.

## Code

- `src/modules/opsPrincipals.ts`
- Wired in `platformController.ts`, `platformShared.ts`, `server.ts`
- Tests: `src/modules/opsPrincipals.test.ts`

## Host update line

Auto-updater `LANI_UPDATE_REF` must follow the door-only branch stacked on the host line (not the full support/map/search stack). See systemd `lanicenter-auto-update.service`.
