# Session brief (rolling)

- Lawsuit clip from Daily Dev Drops is now an explicit rule: no stock or Google Images product photos, no unlicensed music, no fake "as seen in" logos, no fake reviews, no pasted GPL source, no copied brand logos. `server/scripts/rehost-product-images.ts` no longer substitutes an Unsplash photo when a product image is missing.
- Direct server dependencies have no GPL package. `sharp` pulls in libvips under LGPL-3.0 as a library, not as source pasted into Lani files. No audio files are in the repo.
- Store image and media sources are limited to Lani hosts. Staff, seller, and download hosts no longer allow `https:` or inline scripts. Wallet frames on the shop stay allowed. Ocean buttons and stored IQD were not changed.
