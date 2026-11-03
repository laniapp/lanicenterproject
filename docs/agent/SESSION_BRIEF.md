# Session brief (rolling)

- Login codes go through OTPIQ WhatsApp first. If the number has no WhatsApp or WhatsApp fails, OTPIQ sends SMS. The sign-in sheet does not ask the shopper to pick a channel. The live API key stays in the server env only.
- Product quantity is no longer capped at the on-hand count. Wholesale tiers such as 200 and 1000 can be added from the product page, the cart, and checkout.
- Buyer version for the next Play build is 1.0.137+1789711401. That build is not uploaded.
- Pushed: `area/server` `1b9cb2d`, `area/buyer` `678a784`. `main` is still `3c8f450` until those branches merge.
