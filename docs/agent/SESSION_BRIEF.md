# Session brief (rolling)

- Closed-app push: buyer daily, weekly, and inactive notes arrived on the Honor with the app in the background. The buyer Firebase API key had expired, so no Android token was ever stored. Kurdish ntfy titles now go in the JSON body. Supplier closed-app FCM also arrived. Admin and POS have no push client, so nothing can reach them while they are closed. `area/buyer` @ `3053258`.
- Google Sign-In: debug buyer installs now use the upload key, the same certificate Firebase already trusts. A debug-keystore install was replacing the working app and Google returned error 10. `area/buyer` @ `fa56b10`.
- Quantity sheet: OK and Cancel stay above the keyboard. Scrolling no longer closes the keyboard. `area/buyer` @ `a099458`.
- API hide: `api.lanicenter.com/ntfy` and bare `/api/health` return an empty 404 in a browser. Unsigned `/uploads` images return nothing. The app still gets health and its push stream. Shop site stays public. `area/buyer` @ `a9d8531`.
- Buyer **1.0.159+1793888099**: daily (11:05), weekly Friday, and inactive (17:05) shop notes over FCM and ntfy. One marketing note per buyer per Baghdad day. Order alerts unchanged. `area/buyer` @ `86b3813`.
- Buyer **1.0.158+1793888098**: white controls on the product sheet use a deeper shadow so they stay visible. Installed on the Honor. `area/buyer` @ `cfc80b3`.
- Buyer **1.0.154**: product sheet no longer leaves a grey strip above the cart button.
- Project skills `from-video` and `minimum-change` plus always-on rule `from-video-and-minimum`. Public packs stay in ~/.agents/skills (Taste, Impeccable, Emil, video-effects, PostZen). No monorepo rewrite. `area/buyer`.
- Buyer **1.0.153** white buy bar; **1.0.152** honest delivery tile. `area/buyer`.
- Prior: **1.0.150** iBazar home lift; **1.0.149** nested surface law.
- Admin app matches the supplier shell (white rail, glass phone dock, light theme) and keeps the rose brand. Every active operator sees and can run every desk: hide products, send a WhatsApp code, edit operators, and open finance, security, and settings.
- Buyer 1.0.139 (1789711403) is on Play closed testing and sent for review. Live support retries the session before it shows the unavailable screen. Testers stay on 1.0.138 until Play publishes 1.0.139.
- Login codes stay on OTPIQ WhatsApp, then SMS.
- Forgejo work is on area/admin. Server operator access is in the same session on area/server.
