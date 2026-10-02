# Lani Buyer — Android (Kotlin Compose)

Native buyer storefront wired to the live Lani Center API. Ocean primary `#2563EB`.

## Requirements

- Android Studio Ladybug+ / AGP 8.x
- **minSdk 26**, target/compile SDK 35+
- JDK 17

## API

Base URL: `https://api.lanicenter.com`  
Storefront: `/api/storefront/...`  
Support BFF: `https://support.lanicenter.com/api/support/chat/...`

`ApiClient` (OkHttp + coroutines) calls:

| Method | Endpoint |
|--------|----------|
| `discovery` | `GET /discovery` |
| `listProducts` | `GET /products?page&pageSize&discounts&categoryId&q&sellerId` |
| `listCategories` | `GET /categories` |
| `product` | `GET /products/:id` (variants + priceTiers) |
| `listSuppliers` / `supplier` | `GET /suppliers`, `GET /suppliers/:id` (+ products; fallback `?sellerId=`) |
| `cart` / `upsertCart` | `GET/PUT /cart` (`variantId` optional) |
| `wishlist` / `toggleWishlist` | wishlist endpoints |
| `listOrders` / `order` / `orderTracking` | orders + tracking |
| `listAddresses` / `upsertAddress` / `deleteAddress` | addresses CRUD |
| `checkout` / `paymentStatus` | checkout + wallet poll |
| `login` / OTP / `register` / `loginWithGoogle` | auth (`/auth/google` with ID token) |
| `updateMe` | `PATCH /auth/me` (name / phone / email) |
| `listSavedSuppliers` | `GET /suppliers/saved` (Following) |
| `openSupportSession` / messages | support BFF (3s poll) |
| `checkAppUpdate` | `GET /api/health` → storefront health → `app-version.json` |

Access token: SharedPreferences `lani_buyer_access`.

## Nav routes

Tabs: `home`, `categories`, `deals`, `cart`, `profile`

Stack: `search`, `wishlist`, `orders`, `order/{id}`, `notifications`, `suppliers`, `supplier/{id}`, `addresses`, `edit-profile`, `following`, `settings`, `checkout`, `support`, `product/{id}`

## Parity highlights

1. Auth sheet: password + phone OTP + register OTP + **Google Sign-In** (`play-services-auth` → ID token → `loginWithGoogle`)
2. Home: discovery banners / categories / deals / featured / **suppliers rail** + product grid; **notifications** bell
3. **NotificationsScreen** — order-status inbox (same as Flutter); Profile + Home entry points
4. **ForceUpdateGate** on first composition — force blocking / soft dismissible vs `minAppVersion` / `softMinAppVersion`
4b. **OnboardingScreen** once before tabs — shop / local wallets / support; SharedPreferences `lani_onboarding_done`
5. **SuppliersListScreen** + **SupplierScreen** — live supplier catalog + products
6. **EditProfileScreen** — `PATCH /auth/me`; **FollowingScreen** — `GET /suppliers/saved`
7. Product detail: variants, qty, MOQ tiers, cart with `variantId`
8. Order detail + tracking timeline
9. Addresses CRUD
10. Support chat BFF polling (3s)
11. Settings: language, **biometric lock** (`lani_biometric_lock`), update check, **privacy/terms** → `https://lanicenter.com/privacy` / `…/terms`
12. **BiometricLockGate** — lock overlay on background→foreground when enabled (BiometricPrompt API 28+)

## Google Sign-In setup

- Web client ID: `res/values/strings.xml` → `google_server_client_id` (same as Flutter `GOOGLE_SERVER_CLIENT_ID`)
- Android OAuth client in Cloud Console must match package `com.lanicenter.buyer` + this build’s SHA-1
- Misconfiguration (missing client ID / API exception 10) shows a clear error — never a fake success

## Localization

`LaniL10n` loads `assets/l10n/buyer-{lang}.json`. Sync with `node native/tools/sync-l10n.mjs`.

## Open

Open this folder in Android Studio (Gradle sync). Uses OkHttp, Coil, Navigation Compose, coroutines, Play Services Auth.
