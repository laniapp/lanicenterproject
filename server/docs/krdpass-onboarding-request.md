# KRDPASS onboarding request

**To:** integration@pass.krd  
**From:** lanicenter1@gmail.com (Gmail — preferred for trust/deliverability)  
**Also contact:** contact@lanicenter.com  
**Subject:** KRDPASS onboarding request - Lani Center - Supplier / POS  

**Sent:**
- 2026-08-31 — Resend from `noreply@lanicenter.com` (id `9cd405cd-e694-4c41-990c-649c185ef82c`) — may not have landed
- 2026-08-31 — Gmail resend from `lanicenter1@gmail.com` (thread `1a0571bc4a728081`)

---

Hello KRDPASS Integration Team,

Please onboard our application:

- Organization: Lani Center
- Application name: Lani Center Supplier (embedded POS / cashier)
- Access stage: development / both (prefer development first, then production)
- Preferred clientId (optional): lanicenter-supplier-pos-bff
- Use case summary: Marketplace supplier Android app with in-app POS/cashier for store staff in Kurdistan Region. Optional Sign in with KRDPASS for verified citizen identity; local POS PIN remains available for cashiers. Backend-for-Frontend on api.lanicenter.com; Flutter SDK krdpass-auth-sdk-flutter v1.6.0.
- Scopes: openid profile citizen_identity offline_access
- Redirect URI(s):
  - https://api.lanicenter.com/_krdpass/oauth/callback
- Android apps (package + SHA-256 + tester emails):
  - package: com.lanicenter.supplier
  - SHA-256 (upload keystore lanicenter_upload): D2:03:1D:C0:84:EF:69:A2:1A:A2:79:8E:C6:25:F0:30:6D:46:D4:F9:87:74:E9:F7:B1:BA:ED:67:5C:D8:FD:23
  - tester emails: lanicenter1@gmail.com, contact@lanicenter.com
- iOS apps: not in this first request (Android first)
- Security contact: lanicenter1@gmail.com / contact@lanicenter.com
- Technical contact: lanicenter1@gmail.com / contact@lanicenter.com

Public RSA key (for onboarding):

```
-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA7gcDnTtF+bToydeviuAe
nsWzlIiKqJkl3jIUyq5QivUYMIkjFT18D7Qr282aPe21bI5EaHot7rPaP9dNNM8f
KD0XkUEdHmHbpzPmvW4ZpgQzVMN5ADgHOchS+Y+Vrmt5VJH5pjDPyB7UxUjHUtmB
+utQC73m2YHH0aLEYVu6gcr+PLu65JAnbDk52w680JVOoYueK/HtGJzvofoBz26i
pmNjQSqEDdp+L6S2TlT+9Oa6ut0wo0+qnCSeW7n5yjXrvJwmztG3c+PW2JY4fj3R
xFdCnytYWFGKcaFN+30T2MBo3pUQ6qbNg42OjBcK4Gmdr6VRDYcishgBy2gQpwNW
XwIDAQAB
-----END PUBLIC KEY-----
```

Thanks,  
Lani Center engineering

---

## Related: Qi Card merchant (same day)

Also emailed from `lanicenter1@gmail.com` to:
- `merchant@qi.iq` + `support@qi.iq` (thread `1a0571c1becbd219`)
- `qicard@qi.iq` (follow-up)

— production merchant / gateway onboarding for Lani Center.

---

## Local secrets (do not email)

- Private key: `secrets/krdpass/private-key.pem` (chmod 600)
- After DIT replies, put CLIENT_ID / CLIENT_SECRET in server env (never in the app)
