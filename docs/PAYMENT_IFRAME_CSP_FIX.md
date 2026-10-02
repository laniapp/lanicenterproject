# Payment iframe blocked on checkout (FIB)

## Symptom
Brave/Chrome modal shows: **"This content is blocked. Contact the site owner to fix the issue."** while waiting for FIB (or other wallet) confirmation.

## Cause
Storefront CSP used `default-src 'self'` **without** `frame-src`, so external payment pages could not load in the checkout iframe.

## Fix (shipped)
1. `server/src/middleware/hostSurface.ts` — app host CSP now allows wallet `frame-src` / `child-src` / `form-action` for FIB, FastPay, ZainCash, QI, AsiaPay.
2. `server/public/site/js/checkout-page.js` — primary **Open payment page** button (`target=_blank`) + iframe fallback copy if embed still fails (provider `X-Frame-Options` or Brave shields).

## Deploy
Restart/redeploy the API/edge that serves `lanicenter.com` so the new CSP header is live. Hard-refresh checkout (`Ctrl+Shift+R`).

## If still blocked after deploy
- FIB (or the wallet host) may send `X-Frame-Options: DENY` — iframe cannot work; use **Open payment page** / QR / app deep link.
- Temporarily lower Brave Shields on `lanicenter.com` to confirm.
- Prefer QR when FIB returns `qrCode` (already preferred over iframe when present).
