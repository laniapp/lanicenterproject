# Lani Center Ops (Admin)

Platform marketplace ops app for **Android / Windows / macOS / Linux**.

Talks only to platform Operator APIs on the shared Node server (`/api/platform/*`).
The staff web host (`staff.lanicenter.com`) is a **login + download portal** only — use this app for day-to-day ops.

Does not use Supporter (org) or storefront auth.

## Setup

1. Copy `.env.example` to `.env` and set `API_BASE`.
2. Create a platform owner on the server: `npm run create-platform-owner` in `server/`.
3. Run (pick a device):

```bash
flutter pub get
flutter run -d linux
# or: flutter run -d windows | macos | <android-device>
```

## Publish (only when asked)

```bash
flutter build apk --release
./scripts/publish-apk.sh
# Desktop:
# ./scripts/publish-desktop.sh windows|macos|linux /path/to/artifact
```

Artifacts land in `server/public/staff/releases/` as `lanicenter-admin-<version>.apk` (and desktop names).

## Features

- Staff login / logout / change password
- Dashboard
- Supporters (organizations): create, edit, suspend/activate, add store owners
- Platform owners/operators (OWNER-gated create/activate/reset password)
- Search
- Audit logs
- Security audit (URL / self-check / schedule / history / PDF / diff)

## Naming

| Product | Surfaces |
|---------|----------|
| **Ops / Staff** | this app + `admin.*` download portal |
| **Supporter** | seller portal + `lanicenter_supplier` |
