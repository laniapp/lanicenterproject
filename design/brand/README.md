# Lani Center product logos

Local brand source of truth. All three products share the **same white connected L** on a rounded tile; only the tile fill changes. Launcher icons must use the same non-adaptive mipmap path so home-screen size matches across buyer / supplier / admin.

```bash
node design/brand/scripts/build-logos.mjs
```

Export production PNGs / launchers:

```bash
python3 design/brand/scripts/export-customer-production.py
python3 design/brand/scripts/export-supplier-production.py
python3 design/brand/scripts/export-admin-production.py
python3 design/brand/scripts/export-pos-production.py
```

## Products

| Product | Tile fill | Glyph | Master |
|---|---|---|---|
| **Customer** | Ocean `#2563EB` | White connected L | `logos/customer/mark-v1-exact.svg` |
| **Supplier** | Teal `#0F766E` | Same L | `logos/supplier/mark-v1-exact.svg` |
| **Admin** | Rose `#E11D48` | Same L | `logos/admin/mark-v1-exact.svg` |
| **POS** | Indigo `#4F46E5` | Same L | `logos/pos/mark-v1-exact.svg` |

UI chrome (buttons, fields, etc.) stays Ocean everywhere — see Design Pack. Role colors are for **logo tiles / launchers / lockups only**.

## Files

```
design/brand/
  scripts/build-logos.mjs
  scripts/export-customer-production.py
  scripts/export-supplier-production.py
  scripts/export-admin-production.py
  brand.css
  logos/
    customer/  mark-v1-exact.svg · mark.svg · mark-mono.svg · mark-micro.svg · lockup.svg
    supplier/  mark-v1-exact.svg · mark.svg · mark-mono.svg · mark-micro.svg · lockup.svg · lockup-on-dark.svg
    admin/     mark-v1-exact.svg · mark.svg · mark-mono.svg · mark-micro.svg · lockup.svg · lockup-on-dark.svg
```

Open the gallery: http://127.0.0.1:8785/design/brand/index.html
