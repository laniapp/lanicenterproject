# Lani Center Supplier Design Kit

Complete local HTML/CSS design reference for the supplier website and Flutter app. It contains **31 web pages**, **65 mobile frames**, a complete reusable component catalog, and a screen-level CKB / Arabic / English validation gallery.

## Run locally

Serve the directory so every relative link and fragment behaves like handoff:

```bash
# from the repository root
python3 -m http.server 8765 --directory design/supplier
```

Open:

- Kit home: <http://127.0.0.1:8765/>
- Complete component catalog: <http://127.0.0.1:8765/components.html>
- All prototype links: <http://127.0.0.1:8765/flows/prototypes.html>
- Localization QA: <http://127.0.0.1:8765/flows/locales.html>

Opening `design/supplier/index.html` directly also works for browsing, but the local server is preferred for link validation and review.

## Inventory

### Foundations and components

- `../brand/` — **product logo system**. Flutter chrome uses the **buyer Ocean** mark (`#2563EB`) via the Lani Design Pack (`packages/lani_design`). Legacy teal/indigo role marks in this folder are historical references only — do not use them for app chrome.
- `tokens.css` — Ocean light/dark semantic colors, typography, spacing, radii, elevation and motion values, plus the liquid-glass layer (`--glass-bg`, `--glass-bg-strong`, `--glass-bg-soft`, `--glass-border`, `--glass-sheen`, `--glass-bloom`, `--glass-blur`, `--glass-saturate`).
- `components/ui.css` — the shared implementation used by every reference page. Glass surfaces (panels, cards, chrome, overlays, menus) combine a sheen gradient, a corner bloom, a translucent fill and a `backdrop-filter`. Every native control is styled, including bare `input`, `select`, `textarea`, checkbox, radio, range, color, file, `button`, `kbd`, `hr`, `code`, `fieldset`, `details` and `progress`, so unclassed markup never falls back to browser defaults. Translucency degrades to opaque surfaces under `prefers-reduced-transparency`, `prefers-contrast: more`, and browsers without `backdrop-filter`.
- `components/liquid-glass.js` — the shared interaction layer loaded by all full HTML pages. It adds animated ambient color fields, pointer-responsive glass highlights, button sheen motion, and replaces single native selects with portaled glass listboxes. The original select remains synchronized for form state; the custom control supports labels, ARIA combobox/listbox semantics, arrows, Home/End, Enter/Space, Escape and type-ahead. This is a web approximation of Apple’s Liquid Glass behavior—Apple’s private native compositor/material cannot be embedded in HTML.
- Flutter supplier app chrome matches the **buyer Ocean** Design Pack. HTML prototypes may still show older role marks; treat `packages/lani_design` + buyer app as SoT.
- `components.html` — complete catalog covering:
  - typography, semantic color and icon placeholders;
  - buttons, links, loading and disabled actions;
  - text, number, date, time, phone, password, OTP, textarea, select, multi-select, autocomplete and search fields;
  - checkboxes, radios, switches, chips, tags and lifecycle statuses;
  - alerts, banners, toasts and tooltips;
  - breadcrumbs, tabs, pagination, steppers and menus;
  - metrics, cards, rows, avatars, charts and data tables;
  - skeleton, progress, empty, error and permission states;
  - dialogs, drawers, bottom sheets and popovers;
  - file, image, video, barcode and map placeholders;
  - web top bar/sidebar plus mobile bottom navigation and FAB.

### Web — 31 pages

- Entry and overview: sign in, dashboard, reports and 404.
- Catalog: products, full product editor, categories and UI state gallery.
- Orders and delivery: order list, detail, status dialog, manual order and shipping zones.
- Finance: earnings, settlements and ledger.
- Growth and buyer contact: coupons, reviews, inquiries, RFQs and notifications.
- Team and settings: staff, roles/permissions, settings hub, general settings, appearance, account/security.
- Security and audit: security overview, scanner, history and activity log.

`web/_snippet_sidebar.html` is an internal include/reference and is not counted as a page.

### Mobile — 65 frames

- Launch and authentication: 8.
- Dashboard and global alarm: 3.
- Product catalog: 4.
- Product editor: 7.
- Categories: 2.
- Orders and fulfillment: 6.
- More and sign out: 2.
- Account and security: 8.
- Team and store: 7.
- Business tools: 9.
- Async and system states: 9.

`mobile/index.html` is the master mobile inventory. Legacy `mobile/login.html` and `mobile/shell.html` redirect to their current gallery frames and are not additional frames.

### Validation and prototypes

- `flows/prototypes.html` links all 31 web pages and all 65 mobile frame fragments, plus six task journeys for click-through review.
- `flows/locales.html` contains 21 full-page/screen samples across CKB, Arabic and English: auth; dashboard/navigation; products/filter/table; product editor; order detail/status; settings/account/security; and empty/error/toast/dialog states. It also validates RTL/LTR mirroring, text expansion, phone numbers, localized numerals, dates and money.

## Figma status and limitation

| File | URL |
|---|---|
| Logo source (saved, unchanged) | <https://www.figma.com/design/SimZPDx35YDQmW0tIDuNJk> |
| Supplier design foundations | <https://www.figma.com/design/WjvDAvYGNnoE150SXSekHd> |

The Figma foundations file contains Ocean light/dark color collections, spacing, radius, text and elevation styles, a cover, and token documentation. The Figma Starter plan limits the project to three pages (`01 Foundations`, `10 Web`, `20 Mobile`) and the earlier MCP tool-call quota was exhausted. Therefore, the local HTML kit is the current complete source of design coverage; the Figma file is foundations-only, not the complete screen inventory.

State ledger: `/tmp/design-system-state-lani-supplier.json`

## Validation checklist

1. Start the local server and open `flows/prototypes.html`.
2. Follow each key journey; confirm every link opens the intended rendered page or exact mobile fragment.
3. Review all 31 web pages at desktop and narrow widths.
4. Review all 65 mobile frames at their designed 390 × 844 viewport.
5. Open `flows/locales.html`; compare each row across CKB, Arabic and English.
6. Confirm RTL navigation and directional icons mirror, while phone numbers, OTP values, SKUs and order IDs remain isolated LTR.
7. Check long labels at 200% browser zoom, keyboard focus order, visible focus states, contrast, empty/error recovery and destructive confirmations.
8. Record approved copy, unresolved truncation and implementation notes against the exact file and fragment URL.

## Handoff

- Treat `tokens.css` and `components/ui.css` as the visual contract; map them to web and Flutter theme/component primitives rather than copying page-specific CSS.
- Shared component classes must not collide with shell layout classes. `ui.css` scopes ambiguous names to their parent (`.pages .page`, `.swatches .swatch`) because `web/shell.css` uses `.page` for the content container and `.swatch` for the accent picker.
- Use `flows/prototypes.html` as the route and acceptance-coverage index.
- Use the locale gallery as the minimum translation QA fixture. Product and buyer data must remain dynamic and must not be translated.
- Preserve semantic status meaning and action hierarchy across web and mobile.
- Before implementation sign-off, have design, engineering and a native CKB/Arabic reviewer approve direction, terminology, expansion and local data formatting.

When the Figma quota is available again, port the reusable components first, then recreate approved web and mobile frames inside the existing three-page structure. Do not treat that future port as a prerequisite for implementing from this complete local reference.
