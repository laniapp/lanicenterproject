---
name: app-ship-checks
description: >-
  Checks named in three Instagram reels before an app is shipped. Login
  rejection risks, a pre-deploy security scan, and lawsuit risks. Use when
  shipping login, privacy, uploads, billing, or the shopping assistant.
---

# App ship checks

From the reels only. Do not add steps they did not state.

## Login (Lincoln Devine, Dg7plFwRzOm)

1. Do not let bots sign up freely.
2. If Google sign-in is offered, offer Apple sign-in too. Apple requires that protection.
3. Cap password resets per email.
4. Do not put secret keys in the app.
5. Put a delete-account button inside the app.

## Before deploy (Zach, DgmI0MnufuV)

Run a security scanner (the reel names Strix) on the app before deploy. It opens findings. Fix those findings. Do not ship the scan as an attack guide.

## Lawsuit risks (Pierre, DgK4AoEI0KG)

1. Have a privacy policy.
2. Disclose what data is collected.
3. Delete uploads when the account is deleted.
4. Do not leave storage buckets public.
5. Do not use fake testimonials.
6. Cancelling must not be harder than signing up.
7. If there is a trial, remind the person before it charges.
8. If the app can receive a self-harm message, it needs a self-harm response.
