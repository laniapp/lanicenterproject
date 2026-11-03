# Session brief (rolling)

- Login codes go through OTPIQ WhatsApp first. If the number has no WhatsApp or WhatsApp fails, OTPIQ sends SMS. The sign-in sheet does not ask the shopper to pick a channel. The live API key stays in the server env only. One live send was accepted.
- Product quantity is no longer capped at the on-hand count. Wholesale tiers such as 200 and 1000 can be added from the product page, the cart, and checkout.
- Buyer version for the next Play build is 1.0.137+1789711401. That build is not uploaded.
- Login-code code is on `main` `a742a12`. Forgejo and GitHub have that commit. The live API is running it. The OTPIQ key is only in the server env.
