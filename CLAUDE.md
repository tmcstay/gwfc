# GWFC Platform — Project Brief for Claude Code
## Version 2.0 — Single source of truth

---

## What is GWFC?

GWFC is a B2B web platform that connects **water industry product vendors** with **water authorities (WA)** and **customers**. It is a product matching platform, not a direct e-commerce store.

**Stack:**
- Next.js 14 (App Router)
- TypeScript
- Tailwind CSS
- shadcn/ui
- Supabase (PostgreSQL + Auth + RLS + Storage)
- Hosted on Vercel

**Primary users:** Desktop office users (desktop-first design)

---

## The Core Business Concept — Blind Matching Engine

This is the most important concept in the platform. Read carefully before writing any code.

### How it works

1. **GWFC admin** creates a **GW Product** — a generic, hidden product record representing a water industry product (e.g. "DN100 Resilient Seat Gate Valve FL-FL"). This record lives in the `products` table with `gw_id IS NULL` and `vendor_id = Grange West Flow Control`. It is **never visible to vendors**.

2. **Vendors** log in and map their own products to a GW Product. Their product records also live in the `products` table, with `gw_id` pointing to the GW Product's `id`. They can only see their own rows — they cannot see other vendors mapped to the same GW Product.

3. **Water authorities** create **WA Codes** — their own internal product codes from their asset management systems. Each WA Code is linked to a GW Product by the GWFC admin via `wa_codes.product_id`.

4. When a water authority searches for a WA Code, the platform returns **all vendor products matched via the GW Product** — without revealing competing vendors to each other.

### Privacy rules — enforced by Supabase RLS
- GW Products (`products` rows where `gw_id IS NULL AND vendor_id = Grange West`) — visible to superuser, admin, editor only. Never to vendors.
- Vendor Products (`products` rows where `gw_id IS NOT NULL`) — vendors see only their own rows (filtered by vendor_id = their company)
- `price_table` — vendors see only their own rows
- `wa_stock_availability` — WAs see their own stock plus permitted others via `wa_stock_visibility`
- Admins and superusers can see all rows across all tables

---

## User Roles

Six roles stored in `profiles.role` (user_role enum):

| Role | Description | Access |
|---|---|---|
| `superuser` | Platform owner — single user (Tony) | Full access including billing, platform settings, can create/delete admins, cannot be demoted or deleted |
| `admin` | GWFC platform staff | Full platform access except billing and superuser functions |
| `editor` | GWFC staff | Can edit products and content, cannot create or manage users |
| `vendor` | Product supplier company user | Own products and pricing only |
| `wa_user` | Water authority staff | Search WA codes, view matched products, manage stock |
| `customer` | End user / buyer | Browse products, initiate contact |

Each user belongs to a **company** via `profiles.company_id → companies.id`.

---

## Database — Key Tables

### Core tables
- `profiles` — links auth.users to companies and roles
- `companies` — vendors, customers, water authorities
- `company_branches` — branch offices linked to parent company

### Product tables
- `products` — **unified table** holding both GW Products and Vendor Products
  - GW Product rows: `gw_id IS NULL`, `vendor_id = Grange West Flow Control company UUID`, `source = 'csv'`
  - Vendor Product rows (linked): `gw_id = UUID of the matching GW product`, `vendor_id = vendor company UUID`
  - Vendor Product rows (unmatched/pending): `gw_id IS NULL`, `vendor_id = vendor company UUID` — **CRITICAL: `gw_id IS NULL` alone does NOT mean GW product; must also check vendor_id**
- `vendor_product_materials` — materials for a vendor product (many-to-many)
- `vendor_distributors` — distributor relationships per vendor product
- `product_applications` — applications (water, gas, sewer etc) per gw product
- `product_files` — files attached to gw product
- `product_images` — images attached to gw product
- `product_approvals` — approval certifications per gw product
- `product_standards` — standards per gw product

**Legacy tables (still present, no longer primary):**
- `gw_products` — superseded by `products` table; do not query for new features
- `vendor_products` — superseded by `products` table; do not query for new features

### Taxonomy tables
- `product_types` — top level (Valve, Fitting, Pipe, Coupling, Clamp etc)
- `product_categories` — second level (Gate Valve, Butterfly Valve, Ductile Iron etc)
- `product_groups` — third level (Resilient Seat, Metal Seat, Bend, Tee etc)

### Spec tables
- `spec_values` — all valid values for every spec field
- `spec_applicability` — rules linking spec values to type/category/group combinations

### WA tables
- `wa_codes` — water authority internal product codes
- `wa_code_alternatives` — unlimited alternative codes per WA code
- `wa_stock_availability` — stock levels for critical spares
- `wa_stock_visibility` — controls which WAs can see each other's stock

### Pricing
- `price_table` — vendor price per WA code (one price per vendor per WA code)

---

## Product Taxonomy — Three Level Hierarchy

```
product_types     (e.g. Valve, Fitting, Pipe, Coupling, Clamp)
  └── product_categories  (e.g. Gate Valve, Butterfly Valve, Ductile Iron)
        └── product_groups  (e.g. Resilient Seat, Metal Seat, Bend, Tee)
```

**9 product types:** Valve, Fitting, Pipe, Coupling, Clamp, Brassware, Service Connection, Pump, Streetware

**25 product categories** and **86 product groups** — all seeded in the database.

---

## Cascading Spec Dropdowns — Critical requirement

When a vendor enters or edits a product, ALL dropdowns must cascade from the database. Never hardcode any values in the frontend.

### Step 1 — Load product types
```sql
SELECT id, display FROM product_types ORDER BY display;
```

### Step 2 — When type selected, load categories
```sql
SELECT id, display FROM product_categories
WHERE type_id = :selected_type_id
ORDER BY display;
```

### Step 3 — When category selected, load groups
```sql
SELECT id, display FROM product_groups
WHERE category_id = :selected_category_id
ORDER BY display;
```

### Step 4 — When group selected, load applicable spec fields and values
```sql
SELECT DISTINCT sv.field, sv.value, sv.sort_order
FROM spec_values sv
JOIN spec_applicability sa ON sa.spec_value_id = sv.id
WHERE sa.type_id = :selected_type_id
  AND sa.category_id = :selected_category_id
  AND sa.group_id = :selected_group_id
ORDER BY sv.field, sv.sort_order;
```

### Cascade reset rules
- When Type changes → reset Category, Group, and all spec fields
- When Category changes → reset Group and all spec fields
- When Group changes → reload spec fields
- Only show spec fields that have values for the current selection
- Hide spec fields with no applicable values

### Spec fields (24 total)
`angle`, `barrel`, `bolts_nuts`, `bypass`, `closure`, `coating`, `condition`, `disc`, `end_type`, `flange_type`, `flanges`, `gaskets`, `liner`, `location`, `material`, `offset_type`, `pressure`, `sale_type`, `seal`, `seat`, `standard`, `stem`, `top_mount`, `wedge`

### Sizing fields (stored as integers — NOT spec lookups)
- `dn_primary` / `dn_secondary` — DN pipe size as integer mm (e.g. 100, 150). Secondary used for compound fittings e.g. Tees (DN150-100 → dn_primary=150, dn_secondary=100)
- `od_mm` — OD pipe size as integer mm
- `offtake_dn` / `offtake_mm` — branch outlet size for Tees and saddles

---

## Pricing — Two canonical flows

| Field | Purpose |
|---|---|
| `products.sale_price_per_unit` | Vendor's general list price for their product (on vendor product rows) |
| `price_table.price` | Vendor's specific negotiated price for a WA code |

Both are required. They serve different purposes and must both be maintained.

---

## Key UI Flows

### Vendor Portal (build first)

**Dashboard**
- Summary cards: total products, active, pending match, unpriced WA codes
- Recent activity feed
- Quick actions: Add Product, View Price Table, View Matched WA Codes

**Product List**
- Table of all vendor products — query `products` WHERE `vendor_id = current_vendor AND gw_id IS NOT NULL`
- Columns: vendor code, GW product name, DN/OD, type/category/group, price, status
- Filter by type, category, status
- Actions: Edit, Archive, View Matches

**Add / Edit Product Form**
- Step 1: Select Type → Category → Group (cascading dropdowns — database driven)
- Step 2: DN/OD sizing inputs
- Step 3: Spec fields — show only fields applicable to selected type/category/group
- Step 4: Pricing — sale price, MOQ, sale type, qty split
- Step 5: Upload files and images to Supabase Storage
- Pending match status until admin links to a GW Product

**Price Table**
- Table of price_table rows for this vendor
- Columns: WA code, WA description, customer, price, vendor code
- Add/edit individual rows
- Bulk upload via CSV

### Water Authority Portal

**WA Code Search**
- Search by WA code or description
- Results show matched vendor products
- Vendor identity hidden by default (HIDE_VENDOR flag)
- Filter by type, category, DN, pressure

**WA Code Management**
- List of WA codes
- Add alternative codes
- Set critical flag

**Stock Management**
- Critical spares stock levels
- Toggle qty vs availability only
- Control WA visibility permissions

### Admin Portal

**GW Product Management**
- Create/edit GW products
- Link to WA codes
- View all vendor mappings (full visibility)

**Spec Value Management**
- Add/edit values in any spec field
- Add applicability rules
- No code deployment needed

**Company Management**
- Approve vendor registrations
- Manage branches
- Assign users to companies

---

## File Structure

```
src/
  app/
    layout.tsx                    — root layout (imports globals.css)
    page.tsx                      — root redirect or landing
    login/page.tsx                — login page
    signup/page.tsx               — signup page
    products/
      page.tsx                    — PUBLIC product catalogue (server component, no auth)
      products-client.tsx         — catalogue client: cards, filters, modal (991 GW products)
    vendor/
      layout.tsx                  — vendor portal layout + auth gate
      dashboard/page.tsx          — vendor dashboard (summary cards, quick actions)
      products/
        page.tsx                  — vendor product list (queries legacy vendor_products — TODO migrate)
        products-client.tsx       — vendor product cards + detail modal
      pricing/page.tsx            — vendor price table
    wa/
      layout.tsx                  — WA portal layout + auth gate (wa_user, superuser, admin, editor)
      page.tsx                    — redirects to /wa/wa-codes
      wa-codes/
        page.tsx                  — WA codes server component (fetches codes + linked product details)
        wa-codes-client.tsx       — WA codes table: search, filters, row click → product modal
  styles/
    globals.css                   — Tailwind base + utilities
  lib/
    supabase/
      server.ts                   — createClient() for server components (uses cookies())
      client.ts                   — createBrowserClient() for client components
  types/
    database.ts                   — full TypeScript types for all Supabase tables
scripts/
  generate_products_migration.py  — Python: CSV → SQL migration (Part 1 GW + Part 2 vendors)
  generate_missing_products.py    — Python: unmatched + stub-linked vendor products
supabase/
  migrations/
    001_initial_schema.sql                                    — base schema
    20260429120000_link_wa_codes_to_products.sql              — add product_id to wa_codes + link 125 codes
    20260429130000_import_products_from_csv.sql               — full CSV import: 991 GW + 218 vendor products
    20260429140000_add_missing_gw_products_and_link_wa.sql    — 4 GW stubs + link 5 remaining WA codes
    20260429150000_import_missing_vendor_products.sql         — 67 vendor products missed in main import
    20260430100000_add_rls_policies.sql                       — RLS on products + wa_codes; anon/auth GRANTs
```

---

## Supabase Client Setup

```typescript
// Server components and API routes
import { createServerClient } from '@supabase/ssr'

// Client components
import { createBrowserClient } from '@supabase/ssr'
```

---

## Environment Variables

```
NEXT_PUBLIC_SUPABASE_URL=
NEXT_PUBLIC_SUPABASE_ANON_KEY=
SUPABASE_SERVICE_ROLE_KEY=
```

---

## Important Rules — Never Violate These

1. **Never expose GW Products to vendors** — filter by `gw_id IS NULL AND vendor_id = Grange West UUID`; admin/editor/superuser only
2. **Never show competing vendor data to vendors** — RLS enforces this; vendors query `products` WHERE `vendor_id = their own company`
3. **Never hardcode taxonomy or spec values** — always query the database
4. **Always use cascading dropdowns** for Type → Category → Group → Specs
5. **HIDE_VENDOR defaults to true** — vendor identity hidden until negotiation
6. **One price per vendor per WA code** — enforced by UNIQUE constraint
7. **DN and OD are integers** — stored as numbers, formatted as "DN100" in UI
8. **offset is stored as offset_type** — renamed to avoid PostgreSQL reserved word conflict
9. **`gw_id IS NULL` alone does NOT mean GW product** — unmatched vendor products also have `gw_id IS NULL`; always also check `vendor_id`
10. **Query `products` table, not `gw_products` or `vendor_products`** — legacy tables still exist but are superseded; all new code queries `products`
11. **Never modify existing migration files** — always create new migrations with new timestamps
12. **Do not create tables or columns** not defined in the schema migrations

---

## Session Status — 2026-04-30 (Session 3)

### ✅ Completed — RLS Policies + Public Catalogue + WA Portal

#### Session 2 (2026-04-29) — Database foundation
| Segment | Count |
|---|---|
| GW Products (`gw_id IS NULL`, Grange West vendor) | 991 |
| Vendor Products (linked, `gw_id IS NOT NULL`) | 155 |
| Vendor Products (unmatched/pending, `gw_id IS NULL`, non-GW vendor) | 62 |
| **Total products** | **1208** |
| WA codes linked to GW products | 125 / 125 (100%) |

#### Session 3 (2026-04-30) — UI pages + RLS

**Migration applied:**
- `20260430100000_add_rls_policies.sql` — enables RLS on `products` and `wa_codes`; grants SELECT to `anon` and `authenticated`; 4 policies on products (anon sees GW rows, non-vendor sees GW rows, vendors see only own rows, admin/superuser see all); 2 policies on wa_codes (wa_user sees own company codes, admin sees all); ends with `NOTIFY pgrst, 'reload schema'`

**New pages:**
- `/products` — public GW product catalogue (no auth); 991 products as cards with sidebar cascading filters (Type → Category → Group built client-side from product data), search, pagination (24/page), click-to-open detail modal covering all spec/sizing sections
- `/wa/wa-codes` — WA user codes management table; search + linked/unlinked/critical filters; row click opens modal with full linked product details; superuser sees all codes, wa_user sees own company only

**New layouts/routing:**
- `src/app/wa/layout.tsx` — WA portal auth gate (allows: wa_user, superuser, admin, editor); light sidebar with nav
- `src/app/wa/page.tsx` — redirects to `/wa/wa-codes`

**Types updated:**
- `src/types/database.ts` — added complete `products` table Row/Insert/Update types (~45 columns); added `product_id: string | null` to `wa_codes`

**Bugs fixed:**
- Tailwind `tailwind.config.ts` content paths were `./app/**` (missing `src/`); fixed to `./src/**/*.{js,ts,jsx,tsx,mdx}` — this was causing zero Tailwind classes on all new pages
- Vendor dashboard crash for superuser: `company_id` was `null`, `.eq('id', null)` sent string `"null"` to PostgreSQL UUID column; fixed with null guard before company query
- Removed all `console.log` debug statements from vendor dashboard

### ⏳ Next Steps

**Step 1 (BLOCKING TypeScript build error):** `src/app/vendor/dashboard/page.tsx:14` — `Property 'company_id' does not exist on type 'never'` — Supabase type inference returns `never` for the profiles select. Fix by adding explicit type annotation or updating the Database type to satisfy the TS inference.

**Step 2: Migrate vendor portal from legacy tables to `products` table**
- `src/app/vendor/products/page.tsx` — still queries `vendor_products` legacy table; update to `products WHERE vendor_id = current_vendor AND gw_id IS NOT NULL`
- `src/app/vendor/dashboard/page.tsx` — still queries `vendor_products`; update similarly

**Step 3: Admin portal — match unmatched vendor products to GW originals**
- 62 vendor products have `gw_id IS NULL` and `vendor_id != Grange West`
- Admin UI: list unmatched rows, search GW products, set `gw_id`

**Step 4: Verify RLS policies working for all roles**
- Test vendor can only see own rows; GW rows hidden from vendors; WA user sees own codes