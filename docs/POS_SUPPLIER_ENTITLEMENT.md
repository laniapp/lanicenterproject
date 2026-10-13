# POS supplier entitlement

Ops-gated access so a LaniCenter **Seller** can use **Lani POS**.

## Rules

- Platform setting `seller:{sellerId}:posEnabled` (ops only; not tenant-writable).
- Marketplace login: `POST /api/auth/pos-login` — same password + MFA path as supplier (`MFA_LOGIN` with `meta.posLogin`).
- Only active **`SUPER_ADMIN`** staff may finish into Nest JWTs.
- Nest cloud rows are scoped by `seller_id` (legacy → `platform_internal`).
- Offline till grace: **`POS_ENTITLEMENT_GRACE_DAYS = 7`** after last successful online entitlement refresh.
- POS-local cashiers are not `SellerStaff`. Catalog bridge remains separate/queued.

## Key code

| Area | Path |
|------|------|
| Entitlement | `server/src/services/posEntitlement.ts` |
| POS finish | `server/src/services/posLoginService.ts` |
| Auth | `AuthController.loginForPos` + `verify2fa` (`meta.posLogin`) |
| Nest tenancy | `server/pos-api/db/migrations/002_seller_tenancy.sql` |
| Nest bootstrap | `POST /auth/seller-bootstrap` |
| Miss-proof CI | `server/pos-api/scripts/check-seller-id-columns.mjs` |
| Admin toggle | seller detail → POS access |
| POS UI | Supplier tab on auth screen |
