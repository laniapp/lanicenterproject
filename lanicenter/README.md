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

Public keys live in `.env` (API host, legal URLs, WhatsApp). Secrets stay on the server. Live support uses `/api/support/chat/*` (no Chatwoot website token in the APK).

## Store listing

Play Console / App Store publishing is separate from APK hosting. `PLAY_STORE_URL` currently points at the hosted APK until a store listing exists.
