# Free FCM (killed-app push)

## Reality check

**Reliable Android/iOS push when the app is force-stopped requires FCM.**  
FCM messaging is **free** (no per-notification fee for normal app traffic).  
It uses a **minimal Firebase project** (Cloud Messaging only) — not Analytics/Crashlytics/Auth.

Lani also keeps **ntfy** for while-the-app-is-open delivery. ntfy alone cannot wake a force-stopped Android app the way FCM does.

## Split of keys

| Key | Role |
|-----|------|
| `Lani Center Gemini server` | AI chat / translate only |
| Firebase Android / Browser + `firebase-adminsdk` SA | **FCM send** from API server |
| First “39 APIs” GCP key | Other Google Cloud (Maps, etc.) — not FCM send |

## How Lani delivers killed-app notifications

1. Buyer opens app → grants notification permission → FCM token registered via `POST /api/storefront/push-token`
2. Server has `secrets/firebase-adminsdk.json` (project `lanicenter-com`)
3. Order status change → `notifyBuyerOrderUpdate` → FCM HTTP v1 with:
   - `notification` title/body (system tray when killed)
   - `android.priority: HIGH`
   - `channel_id: lani_orders_v2`
4. AndroidManifest default channel = `lani_orders_v2`

## Checklist

- [ ] `google-services.json` matches package `com.lanicenter.app` / project `lanicenter-com`
- [ ] Prod API has `FCM_SERVICE_ACCOUNT_FILE=secrets/firebase-adminsdk.json` (or JSON env)
- [ ] `GET /api/storefront/push-config` shows FCM enabled
- [ ] Phone: login once, allow notifications, force-stop app, change order status → tray appears

## Cost

FCM: **$0** for normal push.  
No Google Cloud $300 trial required for FCM alone.
