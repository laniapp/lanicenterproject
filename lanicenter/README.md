# Lani Center — buyer app

Flutter storefront for [lanicenter.com](https://lanicenter.com). Talks to `https://api.lanicenter.com`.

## Run

```bash
flutter pub get
flutter run
```

Release APK:

```bash
flutter build apk --release
FORCE_UPDATE=1 ./scripts/publish-apk.sh
```

Download: `https://lanicenter.com/download/apk`

## Config

Public config is bundled from `.env.example` (API host, legal URLs, WhatsApp). That file is safe to commit. Secrets stay on the server. Do not add `.env` as a Flutter asset — it is gitignored, and a missing file fails the iOS simulator bundle step. No copy step is required for a fresh clone.

To point a debug run at another API:

```bash
flutter run --dart-define=API_BASE=http://127.0.0.1:3000
```

Live support uses `/api/support/chat/*` (no Chatwoot website token in the APK).

## Store listing

Play Console / App Store publishing is separate from APK hosting. `PLAY_STORE_URL` currently points at the hosted APK until a store listing exists.
