# Catalog ship gate — buyer storefront

**Status (2026-09-04):** ship-ready for demo — **5366** storefront products, images + video present, **0** `cost*` keys in storefront JSON, search diversity OK (phone/shoes/laptop/bag), checkout smoke **9/9**.

## Current evidence

| Item | State |
|------|-------|
| Storefront total | **5366** |
| Sample media | image + video on listing payloads |
| Cost leakage | none (`cost*` keys empty on storefront) |
| Locales | en / ckb / ar names on seeded rows |
| Checkout | COD + QI + Zain payment-status paths green |

## Historical blockers (resolved)

| Item | Was | Now |
|------|-----|-----|
| Title↔image alignment | ~711 mismatched | repaired via Linux bulk scripts |
| ASIN diversity | 11 buckets | expanded seed + re-seed |
| ckb/ar localization | English-only titles | `localize-demo-titles.mjs` |

## Re-verify (optional)

```powershell
powershell -ExecutionPolicy Bypass -File server/scripts/verify-catalog-repair.ps1
```

```bash
# Linux API
curl -sS 'http://127.0.0.1:3010/api/storefront/products?limit=1' | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d.get("total"))'
```

Ship apps only after explicit **publish** (APK release gate separate from this catalog doc).
