# Session brief (rolling)

- Buyer 1.0.139 (1789711403) is on Play closed testing and sent for review. Live support retries the session before it shows the unavailable screen, and leaving the chat does not crash. Testers stay on 1.0.138 until Play publishes 1.0.139. The support API already returns a session, so Retry on the installed build can open the chat.
- Store listing device checks are off. This release keeps the same 12,613 phones as 1.0.138 and drops none.
- Login codes stay on OTPIQ WhatsApp, then SMS. Product quantity is not capped at the on-hand count, so wholesale tiers can be added from the product page, the cart, and checkout.
- App Links on lanicenter.com, www, app, and m use colon-separated certificate fingerprints. Google accepts all four domains.
- Forgejo main for the live-support fix is 6dcd9df on area/buyer.
