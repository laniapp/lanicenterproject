# Lani POS — Phone ↔ Windows parity contract

This is the product contract for `packages/lani_pos` + `lanicenter_pos`.

## Source of truth

| Data | Source of truth | Notes |
|------|-----------------|--------|
| Products, categories, prices, barcodes, photos | **Live cloud sync** when enabled; else **Drive Bridge** zip | Keep sync ON on every till that sells |
| Sales, returns, stock movements | **Live cloud sync** | Do not rely on Drive Bridge for sales |
| Open cart / unfinished sale | Device-local | Expected |
| Sticker printer selection | Device-local (Windows) | Hardware |
| Cash drawer session | Device-local | Expected |

**Rule:** Prefer live cloud sync for multi-device shops. Drive Bridge is for phone↔PC catalog/photo handoff and emergency backup — not a second sales ledger.

### Live sync ↔ Drive conflict rules

1. **Enabling live sync** while Drive is signed in shows a confirmation: sync becomes SoT; Drive stays for catalog/photo handoff only.
2. **Publish / safe import / counts import** while live sync is ON ask for confirmation (catalog handoff only — not a sales ledger).
3. **Emergency full Drive restore** is blocked until live sync is turned OFF.
4. Phone publishes `Lani_POS_Bridge_phone.zip`; PC publishes `Lani_POS_Bridge_pc.zip`. Import prefers the peer zip.

## Feature matrix

| Feature | Phone | Windows | Notes |
|---------|-------|---------|-------|
| Login / roles | ✓ | ✓ | Same |
| Dashboard | ✓ | ✓ | Same |
| Products CRUD | ✓ | ✓ | Camera capture phone-only; gallery both |
| Categories | ✓ | ✓ | Same |
| Cashier | ✓ | ✓ | Optional “data entry mode” hides Cashier on either device |
| Customers / debt | ✓ | ✓ | Same |
| Inventory | ✓ | ✓ | Same |
| Reports / PDF | ✓ | ✓ | Same |
| Barcodes | ✓ PDF | ✓ PDF + stickers | Stickers = desktop printers |
| Price labels | ✓ PDF | ✓ PDF + stickers | Same |
| Drive Bridge | ✓ | ✓ | `Lani_POS_Bridge_phone.zip` ↔ `…_pc.zip` |
| Live cloud sync | ✓ | ✓ | Register as Phone or PC by OS class |
| Device security | ✓ | ✓ | Needs cloud sync |
| Server Manager | — | ✓ | Desktop ops only |
| Window fullscreen | — | ✓ | Desktop chrome |

## Intentional hardware gaps (not bugs)

1. **Camera** — phone only.
2. **TSPL / Win32 sticker printers** — Windows/desktop only; phone uses PDF.
3. **Server Manager** — desktop only (Linux `systemctl` today).

## Device modes

- **Data entry mode** (optional on phone *and* PC): hides Cashier; use for catalog/counts/reports.
- **Till mode** (default on Windows): Cashier visible.
- Either device can switch modes in Settings → Appearance.

## Packaging

Windows POS installer is defined in `packaging/apps.json` as app id `pos` (`lanicenter_pos`).
