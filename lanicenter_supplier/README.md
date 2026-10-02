# Lani Center Supplier

Flutter app for **seller staff** (suppliers). Uses the same Node API and database as the customer app and seller web — no separate server.

## Setup

1. Copy `.env.example` → `.env` and set `API_BASE` (same host as customer app).
2. `flutter pub get`
3. `flutter run`

## Auth

Seller-staff JWT via `/api/auth/login-pass` (and authenticator 2FA when enrolled). Do not use storefront buyer tokens.

## Structure

- Customer app: `../lanicenter/`
- This app: `lanicenter_supplier/`
- Shared API: `../lanicenter/server/`
