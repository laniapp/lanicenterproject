# Qi Card Payment SDK (Android)

Drop the official binaries from Qi here (not redistributable by us):

- `payment-2.0.4.aar`
- `emv-3ds-sdk-1.1.6.aar`

Request them from Qi Payment Gateway support (`ali.sermad@qi.iq`) or your merchant portal.

Also set `QI_PUBLIC_KEY` on the API (gateway encryption public key from Qi docs).

Until these files exist, the app keeps Qi card entry inside a **full-screen in-app** surface (no external browser) and `QiPaymentSdk.isNativeAvailable` stays false.
