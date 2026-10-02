# Push (FCM + ntfy)

## FCM (primary for killed-app)

- Service account: `server/secrets/firebase-adminsdk.json`
- Env: `FCM_SERVICE_ACCOUNT_FILE=secrets/firebase-adminsdk.json`
- Apps register real FCM device tokens via `/api/storefront/push-token` / seller auth push-token.
- Custom Android sounds in `android/app/src/main/res/raw/`:
  - `lani_order.ogg` — buyer order updates
  - `lani_order_alarm.ogg` — seller new order
  - `lani_chat.ogg` — chat
- Channels: `lani_orders_v2` (buyer), `lani_seller_alarm_v2` (seller). New ids so Android picks up custom sounds.

## ntfy (optional, while app process alive)

See also self-hosted SSE for foreground. Still published alongside FCM.

## Test FCM

```bash
cd server && npx tsc
# After buyer/supplier app open once (registers token), trigger an order status change.
```
