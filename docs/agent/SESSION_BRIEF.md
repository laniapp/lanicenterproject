# Session brief (rolling)

- Supplier pages show the 5-character account id with a copy button. Buyer and supplier search also match a phone number. Live API. `area/admin` @ `3c2bf75`.
- Pro and Plus checkout no longer adds a delivery fee. Buyer and seller wallets can be topped up on FIB, FastPay, ZainCash, Qi, or AsiaPay, and ops can post money on the Lani Bank desk. Live API. `area/admin` @ `df36627`.
- Buyer detail shows the 5-character account id and a Copy id button. The long internal id stays off that card. Live buyer lookup returns `publicId`. `area/admin` @ `44bb85f`.
- Account ids are 5 characters and have a Copy button on the people desk. `area/admin`.
- Services desk: Kurdish labels, full phone numbers, and a manual WhatsApp or SMS send that skips the daily limit. Live API returns the number. `area/admin` @ `8b1399e`.
- People desk: paste a locked public id to see the account, devices, orders, wallet, and reviews. Operators can send one note or a new-version note. A missing delivery is flagged, not refunded. IMEI is not available. Version note arrived on the Honor. `area/admin` @ `ee9b7a6`.
- Admin push: closed app receives new order, seller application, identity review, and shop question. Token table is live. Four notes arrived on the Honor. `area/admin` @ `343388f`.
- Homeserver DB: `20261104230000_ops_services_tickets` applied; `ops_tickets` / `ops_service_events` live; `lanicenter-api` restarted.
- OPS Services + tickets live: `area/server` @ `6d13eda`, Services desk on `area/admin`; buyer/supplier Report bug → English OPS inbox. Apply migration `20261104230000_ops_services_tickets`.
- Dashboard charts: roomy padding + 640ms grow-in + soft rose touch dots on `area/admin` @ `4d6cf2f`.
- OPS actions are optimistic (UI first, then API sync; revert on fail) on `area/admin`.
- Lani OPS bug pass (spacing, equal pills, contrast, richer buyer/seller/finance ops, l10n, wordmark) on `area/admin`.
- Lani OPS chrome matches supplier soft lift: no hairline borders on cards/table/pills — `LaniSurfaces` fill + `elevationSoft` + spring tap. Branch `area/admin` @ `0ae2d49`.
- Desks share `AdminPage` + `AdminToolbar` + hug `AdminPillButton`. Sidebar stays. Staff rose brand.
- Admin app matches the supplier shell (white rail, glass phone dock, light theme) and keeps the rose brand. Every active operator sees and can run every desk: hide products, send a WhatsApp code, edit operators, and open finance, security, and settings.
- Buyer 1.0.139 (1789711403) is on Play closed testing and sent for review. Live support retries the session before it shows the unavailable screen. Testers stay on 1.0.138 until Play publishes 1.0.139.
- Login codes stay on OTPIQ WhatsApp, then SMS.
- Forgejo work is on area/admin. Server operator access is in the same session on area/server.
