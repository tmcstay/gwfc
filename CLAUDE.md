# GWFC Platform — Project Brief for Claude Code

## What is GWFC?

GWFC is a B2B web platform that connects **water industry product vendors** with **water authorities (WA)** and **customers**. It is a product matching platform, not a direct e-commerce store.

The platform is built with **Next.js 14 (App Router)**, **TypeScript**, **Tailwind CSS**, **shadcn/ui**, and **Supabase** (PostgreSQL + Auth + Storage).

---

## The Core Business Concept — Blind Matching Engine

This is the most important concept in the entire platform. Read carefully.

### How it works

1. **GWFC admin** creates a **GW Product** — a generic, hidden product record that represents a water industry product category (e.g. "DN100 Resilient Seat Gate Valve FL-FL").

2. **Vendors** log in and map their own products to a GW Product. They upload their product details, specs, pricing and vendor code. They can only see their own mappings — they cannot see other vendors who have mapped to the same GW Product.

3. **Water authorities** create **WA Codes** — their own internal product codes from their asset management systems. Each WA Code is linked to a GW Product by the GWFC admin.

4. When a water authority searches for a WA Code, the platform shows them **all vendor products that match** via the GW Product link — without revealing which other vendors are also matched.

### Privacy rules (enforced by Supabase Row Level Security)
- `gw_products` is admin/superuser managed; vendors must not directly browse or manage `gw_products`
- `vendor_products` currently has authenticated read for matched catalog visibility flows; write/manage remains vendor owner or admin/superuser
- Water authorities can see matched vendor products, but vendor pricing must be hidden in WA/customer UX until negotiation is initiated
- The `HIDE VENDOR` flag on vendor products controls whether a vendor's identity is visible in the clearance module

### Key tables involved
- `gw_products` — the hidden generic product (admin only)
- `vendor_products` — vendor's product mapped to a gw_product (vendor sees own rows only)
- `wa_codes` — water authority's internal product code (linked to gw_product)
- `price_table` — vendor's price for a specific WA code (vendor sees own rows only)

---

## User Roles

Current app role model (effective actor role) uses five roles:

| Role | Description | What they can do |
|---|---|---|
| `superuser` | Platform super-admin | Global visibility + override controls, maintenance, and security settings access |
| `admin` | Company/platform admin actor | Administrative operations scoped by company/access policies |
| `editor` | Vendor-operational actor | Upload products, map to GW Products, set prices, manage vendor-side data by policy |
| `wa_user` | Water authority staff | Search WA Codes, view matched products, manage WA stock visibility |
| `user` | General end user | Basic browse and customer-level interactions |

Legacy DB roles may still exist in `profiles.role` and are mapped in app code:
- `vendor -> editor`
- `customer -> user`

Superuser can apply a global test override from Dashboard (role + company) that is stored in a cookie (`gwfc_override`) and affects data/nav/page access across the app.

Each user belongs to a **company** via `profiles.company_id → companies.id`. Companies have a `company_types` array field using the `company_type` enum: `vendor`, `customer`, `water_authority`.

---

## Product Taxonomy — Three Level Hierarchy

Products are classified in three levels. This drives cascading dropdowns throughout the UI.

```
product_types (e.g. Valve, Fitting, Pipe, Coupling, Clamp)
  └── product_categories (e.g. Gate Valve, Butterfly Valve, Ductile Iron)
        └── product_groups (e.g. Resilient Seat, Metal Seat, Bend, Tee)
```

### Examples
- Valve → Gate Valve → Resilient Seat
- Valve → Butterfly Valve → Flanged
- Fitting → Ductile Iron → Bend
- Pipe → PE 100 → Blue Stripe
- Clamp → Tapping Saddle → Gunmetal

---

## Cascading Spec Dropdowns

When a vendor enters a product, the spec fields shown are determined by what type/category/group they have selected. This is powered by two tables:

- `spec_values` — all valid values for every spec field (angle, pressure, end_type, coating etc.)
- `spec_applicability` — rules linking each spec value to valid type/category/group combinations

### How to query valid specs for a selected product
```sql
SELECT sv.value
FROM spec_values sv
JOIN spec_applicability sa ON sa.spec_value_id = sv.id
WHERE sv.field = 'end_type'
  AND sa.type_id = :selected_type_id
  AND sa.category_id = :selected_category_id
  AND sa.group_id = :selected_group_id
ORDER BY sv.sort_order;
```

### Spec fields available
`angle`, `barrel`, `bolts_nuts`, `bypass`, `closure`, `coating`, `condition`, `disc`, `end_type`, `flange_type`, `flanges`, `gaskets`, `liner`, `location`, `material`, `offset`, `pressure`, `sale_type`, `seal`, `seat`, `standard`, `stem`, `top_mount`, `wedge`

### Sizing fields (stored as integers, not spec lookups)
- `dn_primary` / `dn_secondary` — DN pipe size in mm (e.g. 100, 150). Secondary used for compound fittings like Tees (DN150-100)
- `od_mm` — OD pipe size in mm
- `offtake_dn` / `offtake_mm` — branch outlet size for Tees and saddles

---

## Company Structure

Companies can have multiple branches via `company_branches`. Each branch links back to a parent company.

```
companies (head office)
  └── company_branches (branch offices)
```

WA Codes are linked to a specific branch and branch contact, not just the parent company.

---

## WA Stock Sharing

Water authorities can share stock availability for critical spares with selected other water authorities. This is controlled by:

- `wa_stock_availability` — the actual stock record (qty or just available yes/no)
- `wa_stock_visibility` — which WAs can see each other's stock

A WA can choose to share exact quantity or just signal availability without revealing the number.

---

## Implemented Pages & Routes

All authenticated pages live inside the `app/(app)/` route group and require a signed-in session.

### Public Routes
| Route | File | Description |
|---|---|---|
| `/` | `app/page.tsx` | Landing page — login/signup links, or dashboard button if already authenticated |
| `/login` | `app/login/page.tsx` | Email/password sign-in form |
| `/signup` | `app/signup/page.tsx` | Account creation form |
| `/protected` | `app/protected/page.tsx` | Redirect stub → `/dashboard` |

### Authenticated Routes (`app/(app)/`)
| Route | File | Description |
|---|---|---|
| `/dashboard` | `app/(app)/dashboard/page.tsx` | Operations overview: platform stats (companies, GW products, WA codes, price rows), quick actions, superuser test mode override panel |
| `/companies` | `app/(app)/companies/page.tsx` | Company master data — expandable list of all visible companies with branches; toggles between business view and all-system-fields view |
| `/products` | `app/(app)/products/page.tsx` | GW product catalog — server-rendered list with vendor count badge per product; expandable vendor list showing all mapped vendors, prices, and codes; filtered client-side by type/category/group (multi-select) |
| `/vendor-products` | `app/(app)/vendor-products/page.tsx` | Vendor product catalog — server-rendered list of all vendor products linked to GW products; filterable by vendor name and clearance status; columns show vendor, vendor code, GW product name, taxonomy (type/category/group), sale price, and clearance flag |
| `/wa-codes` | `app/(app)/wa-codes/page.tsx` | WA Code matching — table of WA codes linked to GW products with toggles to show linked vendor codes and WA codes sharing the same GW product; restricted to superuser or water authority actors |
| `/pricing` | `app/(app)/pricing/page.tsx` | Price table — vendor codes, customer codes, and prices; scoped by actor role |
| `/settings/security` | `app/(app)/settings/security/page.tsx` | Security settings — superuser-only page; explains WA access policies, vendor visibility, and restricted settings |

### Auth & System Routes
| Route | File | Description |
|---|---|---|
| `/auth/callback` | `app/auth/callback/route.ts` | Supabase email confirmation handler; exchanges code for session |
| `/auth/override` | `app/auth/override/route.ts` | GET endpoint to set/clear `gwfc_override` cookie for superuser impersonation |
| `/auth/actor` | `app/auth/actor/route.ts` | Legacy persona cookie endpoint (kept for compatibility) |

### Layouts
| File | Description |
|---|---|
| `app/layout.tsx` | Root layout — Geist fonts, global metadata |
| `app/(app)/layout.tsx` | Authenticated shell — enforces session, renders header with navigation, user email, and sign-out |

---

## API Routes

All routes return JSON with appropriate status codes.

### Taxonomy (`/api/taxonomy/`)
| Endpoint | Parameters | Response |
|---|---|---|
| `GET /api/taxonomy/types` | — | All product types (`id`, `display`, `sort_order`) |
| `GET /api/taxonomy/categories` | `?typeId=X` or `?typeIds=X,Y,Z` | Categories for single or multiple types |
| `GET /api/taxonomy/groups` | `?categoryId=X` or `?categoryIds=X,Y,Z` | Groups for single or multiple categories |
| `GET /api/taxonomy/spec-fields` | `?typeId=X&categoryId=Y&groupId=Z` | Applicable spec field values for an exact type/category/group combination |

### Data (`/api/`)
| Endpoint | Parameters | Response |
|---|---|---|
| `GET /api/companies` | — | All companies (`id`, `company_name`) |

---

## Components

### App Components (`components/app/`)
| File | Description |
|---|---|
| `app-nav.tsx` | Client-side navigation — 7 links with role-based visibility: Dashboard, Companies, Products, Vendor Products (all authenticated users), WA Codes (superuser/wa_user only), Pricing, Security (superuser only); guards `canAccessWaProducts` and `canAccessSecuritySettings` |

### UI Components (`components/ui/`)
| File | Description |
|---|---|
| `button.tsx` | Base button using `@base-ui/react` + CVA; variants: default, outline, secondary, ghost, destructive, link; sizes: xs, sm, default, lg, icon variants |
| `product-taxonomy-buttons.tsx` | Filterable button-row selectors for Type → Category → Group; progressive disclosure (categories hidden until type selected, groups hidden until category selected); includes clear-all per level |
| `product-taxonomy-selects.tsx` | Three cascading select dropdowns for the same taxonomy; supports inline layout mode; integrates with `useProductTaxonomy` hook |

### Utility Components (`components/`)
| File | Description |
|---|---|
| `superuser-test-mode.tsx` | Collapsible amber panel (shown to users where `actor.canImpersonate`); lets superusers select a company + role to impersonate; sets `gwfc_override` cookie; shows current override summary when collapsed |

---

## Hooks

| File | Description |
|---|---|
| `hooks/use-product-taxonomy.ts` | **Single-select** cascading state — fetches types/categories/groups from API; cascading resets on parent change; returns selections, options, loading states, and setters. Used on product entry forms. |
| `hooks/use-product-taxonomy-filter.ts` | **Multi-select** filter state — fetches available options, tracks multiple selections per level; smart filtering (removing a type deselects invalid children); returns toggle/clear helpers and an `isFiltered` flag. Used on `/products` page. |

---

## Library Utilities

### Auth (`lib/auth/`)
| File | Description |
|---|---|
| `actor-shared.ts` | Type definitions (`ActorRole`, `SuperuserOverrideRole`, `CompanyType`, `ActorContext`) and pure helper guards: `isWaterAuthorityActor()`, `canAccessSecuritySettings()`, `canAccessWaProducts()` |
| `actor.ts` | `getActorContext()` — async server function; reads Supabase auth user, fetches profile + company from DB, checks `gwfc_override` cookie, normalises legacy roles (`vendor→editor`, `customer→user`), returns merged `ActorContext` |

### Data (`lib/data/`)
| File | Description |
|---|---|
| `taxonomy.ts` | Taxonomy queries: `getProductTypes()`, `getProductCategories(typeId)`, `getProductCategoriesByTypes(typeIds[])`, `getProductGroups(categoryId)`, `getProductGroupsByCategories(categoryIds[])`, `getApplicableSpecFields(typeId, categoryId, groupId)` |
| `catalog.ts` | Primary data access module. Key types: `VendorProductRow` (vendor product with taxonomy names and pricing), `VendorMapping` (vendor details per product), `GwProductWithVendors` (GW product with vendor count and mappings). Key functions: `listCompanies`, `listActiveGwProducts`, `listWaCodes`, `listWaCodesWithPricing`, `listPriceRows`, `listCompaniesWithBranches`, `listCatalogProductsForActor`, `listVendorProducts(limit, actor)`, `listGwProductsWithVendors(actor, limit)`. Complex joins across 15+ tables with RLS-aware queries and actor-scoped data access. |

### Supabase (`lib/supabase/`)
| File | Description |
|---|---|
| `client.ts` | Browser-side Supabase client (`@supabase/ssr`) |
| `server.ts` | Server-side client with cookie-based session management |
| `admin.ts` | Service-role admin client for privileged operations (no auth persistence) |
| `middleware.ts` | `updateSession(request)` — refreshes auth token in middleware |
| `database.types.ts` | Generated TypeScript types for all DB tables and enums |

### Utils (`lib/`)
| File | Description |
|---|---|
| `env.ts` | Public env: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` |
| `env.server.ts` | Server-only env: `SUPABASE_SERVICE_ROLE_KEY` |
| `utils.ts` | `cn()` — clsx + tailwind-merge for safe class merging |

---

## Auth Flows

### Session Management
- `middleware.ts` calls `updateSession()` on every request (except static assets) to keep tokens fresh
- `app/auth/actions.ts` — server actions: `signInWithPassword`, `signUpWithPassword`, `signOut`
- `app/auth/callback/route.ts` — handles Supabase email confirmation code exchange

### Superuser Override
- `app/auth/override/route.ts` — GET endpoint; params: `companyId`, `role`, `clear=1`, `next`
- Sets `gwfc_override` cookie (httpOnly, 24-hour expiry)
- `getActorContext()` reads this cookie and merges the override into the effective actor context
- The `SuperuserTestMode` component renders a UI for setting/clearing the override from the dashboard

### Actor Context Resolution (every protected page)
1. Get auth user from Supabase
2. Fetch `profiles` row (role, company_id)
3. Read `gwfc_override` cookie (if present, merge override role + company)
4. Load `companies` row for effective company
5. Return `ActorContext` with base role, effective role, company types, and impersonation flags

---

## Database Schema

### Core Tables
| Table | Description |
|---|---|
| `companies` | Vendors, customers, and water authorities. Has `company_types` array using `company_type` enum |
| `company_branches` | Branch offices linked to parent company |
| `profiles` | Auth user → company mapping; stores `role` and `company_id` |
| `gw_products` | Hidden generic products — the matching layer (admin-managed) |
| `vendor_products` | Vendor's products mapped to a `gw_product`; includes pricing, specs, images, vendor code, and clearance fields (clearance flag, location, contact, moq, sale_type) |
| `locations` | Lookup table for clearance stock locations (Australian cities/regions); RLS restricted to superuser/admin management |
| `price_table` | Vendor pricing per WA code; UNIQUE(vendor_id, wa_code_id) |
| `wa_codes` | Water authority internal codes linked to `gw_products`; UNIQUE(water_authority_id, wa_code) |
| `wa_code_alternatives` | Alternate codes for a WA code |

### Taxonomy Tables
| Table | Description |
|---|---|
| `product_types` | Top-level product classification (Valve, Fitting, Pipe, etc.) with `sort_order` |
| `product_categories` | Mid-level classification (Gate Valve, Butterfly Valve, etc.) with `sort_order` |
| `product_groups` | Leaf-level classification (Resilient Seat, Metal Seat, etc.) with `sort_order` |
| `spec_values` | All valid values for every spec field; has `field` (spec_field enum) and `sort_order` |
| `spec_applicability` | Rules linking spec values to valid type/category/group combos |

### Stock & Images
| Table | Description |
|---|---|
| `wa_stock_availability` | Inventory per WA code; can store exact qty or availability flag only |
| `wa_stock_visibility` | Controls which WAs can see each other's stock |
| `product_images` | Supabase Storage references for product images; UNIQUE constraint on (product_id, storage_path) |
| `product_applications` | Use-case tags per product (water, wastewater, sewer, irrigation, gas, fire, oil, chemical) |

### Enums
| Enum | Values |
|---|---|
| `company_type` | `vendor`, `customer`, `water_authority` |
| `user_role` | `admin`, `vendor`, `customer`, `wa_user`, `superuser` |
| `company_level` | `head_office`, `branch` |
| `application_type` | `water`, `wastewater`, `sewer`, `irrigation`, `gas`, `fire`, `oil`, `chemical` |
| `spec_field` | `angle`, `barrel`, `bolts_nuts`, `bypass`, `closure`, `coating`, `condition`, `disc`, `end_type`, `flange_type`, `flanges`, `gaskets`, `liner`, `location`, `material`, `offset`, `pressure`, `sale_type`, `seal`, `seat`, `standard`, `stem`, `top_mount`, `wedge` |

### Migrations (28 total in `supabase/migrations/`)
001 — Initial schema (all tables, enums, auth triggers)
002 — Auth profile auto-create trigger
003–007 — Bubble/legacy data import staging and transform (companies, branches)
008–009 — GW product import and transform
010–011 — Superuser role and RLS policy setup
012–018 — WA codes (staging, seed, production import, visibility, pricing seed)
019–021 — Link GW→vendor products, vendor descriptions, price table descriptions
022 — Product images storage table
023 — Unique constraint on product images
024–029 — `sort_order` columns + seeds for taxonomy tables (types, categories, groups)

---

## File Structure

```
app/
  (app)/
    companies/page.tsx        — Company master data explorer
    dashboard/page.tsx        — Operations dashboard + superuser override
    pricing/page.tsx          — Price table viewer
    products/
      page.tsx                — GW product catalog with vendor count badges + expandable vendor lists
      products-client.tsx     — Client component for filtering and rendering vendor-mapped cards
    vendor-products/
      page.tsx                — Vendor product catalog (server component)
      vendor-products-client.tsx — Client component with filtering by vendor + clearance
    wa-codes/
      page.tsx                — WA code listing (server component)
      wa-codes-table.tsx      — Client table with toggles for vendor codes and shared GW products
    settings/security/page.tsx — Superuser-only security policy page
    layout.tsx                — Authenticated shell layout
  api/
    companies/route.ts        — GET /api/companies
    taxonomy/
      categories/route.ts     — GET /api/taxonomy/categories
      groups/route.ts         — GET /api/taxonomy/groups
      spec-fields/route.ts    — GET /api/taxonomy/spec-fields
      types/route.ts          — GET /api/taxonomy/types
  auth/
    actions.ts                — signIn / signUp / signOut server actions
    actor/route.ts            — Legacy persona cookie (compatibility)
    callback/route.ts         — Supabase email confirmation callback
    override/route.ts         — Superuser gwfc_override cookie setter
  login/page.tsx
  signup/page.tsx
  protected/page.tsx          — Redirect stub → /dashboard
  layout.tsx                  — Root layout (fonts, metadata)
  page.tsx                    — Public landing page
components/
  app/
    app-nav.tsx               — Role-aware navigation
  ui/
    button.tsx                — Base button (variants + sizes)
    product-taxonomy-buttons.tsx — Button-row taxonomy selectors
    product-taxonomy-selects.tsx — Dropdown taxonomy selectors
  superuser-test-mode.tsx     — Override panel for impersonation
hooks/
  use-product-taxonomy.ts     — Single-select cascading taxonomy state
  use-product-taxonomy-filter.ts — Multi-select taxonomy filter state
lib/
  auth/
    actor-shared.ts           — ActorContext types + pure guards
    actor.ts                  — getActorContext() server function
  data/
    catalog.ts                — Primary data access
    taxonomy.ts               — Taxonomy query helpers
  supabase/
    admin.ts                  — Service-role client
    client.ts                 — Browser client
    database.types.ts         — Generated DB types
    middleware.ts             — updateSession()
    server.ts                 — Server/cookie client
  env.ts                      — Public env vars
  env.server.ts               — Server-only env vars
  utils.ts                    — cn() class merge helper
middleware.ts                 — Session refresh on all requests
scripts/                      — 30+ data import, audit, fix, and debug scripts
supabase/
  migrations/                 — 28 SQL migration files (001–029)
```

---

## Current Status — Catalog Display Views Complete ✅ (Session 2026-04-16 Part 4)

**Build & Compilation**
- ✅ TypeScript types regenerated from Supabase database
- ✅ App compiles with `npm run build` — no TypeScript or ESLint errors
- ✅ All routes and API endpoints accessible: 23 total routes (19 dynamic + 1 middleware)

**Database Schema:** Fully applied to Supabase with CSV data loaded
- ✅ Migrations 001-002 + clearance module (20260416120000) successfully applied
- ✅ All core tables created: companies, profiles, gw_products, vendor_products, wa_codes, price_table, locations
- ✅ Taxonomy tables seeded: product_types (9 types), product_categories, product_groups
- ✅ Spec tables seeded: spec_values, spec_applicability rules
- ✅ Locations table created with Australian cities
- ✅ RLS policies in place for multi-tenant isolation
- ✅ CSV data loaded: 12 companies, 23 branches, 1,205 products, 125 WA codes populated
- ✅ Catch-all GW product ("UNMATCHED_PRODUCTS") created for unmapped vendor products

**Catalog Display Views Completed This Session** 🎉
1. ✅ **Vendor Products Page** (`/vendor-products`) — Server-rendered list of vendor products linked to GW products. Filterable by vendor name (dropdown) and clearance status (checkbox). Table columns: Vendor | Vendor Code | GW Product | Type/Category/Group | Price | Clearance. Row count display. All clearance filtering here only (not on other pages).

2. ✅ **GW Products Enhanced** (`/products`) — Fixed dead code that referenced non-existent vendor fields. Added vendor count badge per product ("2 vendors" in emerald, "0 vendors" in muted). Expandable vendor list showing vendor name (or "Vendor hidden"), vendor code, and sale price when clicked.

3. ✅ **WA Codes Enhanced** (`/wa-codes`) — Added two checkbox toggles in table header:
   - "Show vendor codes that are linked" — displays vendor codes below each WA code
   - "Show WA codes that share a GW product" — expands detail rows to show all related authorities sharing the same GW product

4. ✅ **Navigation Updated** (`components/app/app-nav.tsx`) — Added `/vendor-products` link with Layers icon, positioned after Products and before WA Codes. All links are role-gated: WA Codes and Security links only visible to superusers/wa_users and superusers respectively.

**Data Layer Enhancements** (`lib/data/catalog.ts`)
- ✅ Added `VendorProductRow` type: vendor product with all joining data (vendor name/code, GW product name, taxonomy names, price, clearance flag, hideVendor flag)
- ✅ Added `VendorMapping` type: vendor identity + code + price for inclusion in product cards
- ✅ Added `GwProductWithVendors` type: extends `CatalogProductCard` with `vendors[]` array and `vendorCount`
- ✅ Added `listVendorProducts(limit, actor)` function: queries vendor_products with joins to companies and gw_products; actor-scoped (editors see own vendor only, superusers see all); excludes catch-all "UNMATCHED_PRODUCTS" from results
- ✅ Added `listGwProductsWithVendors(actor, limit)` function: fetches GW products, batch-fetches vendor mappings, groups vendors by product, returns enriched products with vendor arrays

**Superuser Setup & Data Management**
- ✅ Created `scripts/make-superuser.mjs` — Node script to upgrade user (tmcstay@gmail.com) to superuser role via Supabase admin client
- ✅ Created data load script (`scripts/load-data.ts`) — CSV parser to load companies, branches, products, and WA codes into Supabase from local CSVs

**Architectural Decisions Confirmed**
- ✅ **product_vendor_map table:** Removed entirely — GW Products are vendor-neutral matching hubs. Vendor assignments tracked via `vendor_products.gw_product_id + vendor_id` links directly.
- ✅ **Clearance filtering location:** Only visible on `/vendor-products` page, not on other catalog views. Aligns with original requirement.
- ✅ **Role-based nav visibility:** WA Codes and Security settings only appear to superusers/wa_users. Vendor Products visible to all authenticated users.

**Data Status:** CSV data successfully loaded
- ✅ 12 companies (vendors, customers, water authorities) populated
- ✅ 23 company branches created
- ✅ 1,205 vendor products linked to GW products or catch-all
- ✅ 125 WA codes linked to GW products

---

## Implemented in This Session ✅

1. ✅ **Catalog Display Views** — All 4 catalog views now built and working:
   - Vendor Products List (`/vendor-products`)
   - GW Products with Vendor Mappings (`/products` enhanced)
   - WA Codes with Vendor Match Display (`/wa-codes` enhanced with toggles)
   - WA Code Match Results (visible when "Show WA codes that share a GW product" toggle enabled)

2. ✅ **Data Layer Functions** — Type-safe queries with actor scoping:
   - `listVendorProducts()` — fetches vendor products with all display data
   - `listGwProductsWithVendors()` — fetches GW products with grouped vendor mappings

3. ✅ **CSV Data Import** — 1,205 products and 125 WA codes loaded into Supabase

4. ✅ **Navigation** — Added `/vendor-products` link with proper role gating

## Planned / Not Yet Built

The following features are described in the original brief but do not yet have corresponding pages or components:

**Vendor Features** (in priority order for next phase)
- **Vendor Portal** (`/vendor`) — product list, add/edit product form (multi-step with spec fields), clearance product management, price table CRUD and CSV bulk upload
- **Clearance Products Page** (`/vendor/clearance`) — vendor view of their clearance stock inventory
- **Clearance Product Form** — add/edit clearance products with location and contact as required fields
- **Price Management UI** — vendor-facing price table editor with CSV bulk upload

**Admin Features**
- **Admin GW Product Management** — create/edit GW products, link WA codes, view all vendor mappings
- **Admin Spec Value Management** — UI for managing spec_values and spec_applicability
- **Admin Company Management** — approve registrations, manage branches, assign users
- **WA Code Management** — manage WA codes list, link GW products, add alternative codes, set critical flag
- **WA Stock Management** — stock level entry, share qty vs availability toggle, visibility controls

---

## Documentation Canonical Source

- `CLAUDE.md` is the canonical project brief and should be kept in sync with implemented schema and policies.
- Supporting docs (e.g. `docs/SCHEMA_DECISIONS.md`) should align to this file.

---

## Supabase Setup

All database access goes through the Supabase client. Use server-side client for server components and API routes, browser client for client components.

```typescript
// Server component / API route
import { createServerClient } from '@/lib/supabase/server'

// Client component
import { createBrowserClient } from '@/lib/supabase/client'
```

Row Level Security is enabled on these tables — always use the authenticated client:
- `gw_products` — admin/superuser managed
- `vendor_products` — authenticated read for catalog visibility, restricted write/manage by policy
- `price_table` — restricted by policy (owner/admin/superuser)
- `wa_stock_availability` — WA sees own + permitted others

---

## Environment Variables

```
NEXT_PUBLIC_SUPABASE_URL=
NEXT_PUBLIC_SUPABASE_ANON_KEY=
SUPABASE_SERVICE_ROLE_KEY=
```

---

## Tech Stack

| Layer | Tech |
|---|---|
| Framework | Next.js 14 (App Router) |
| Language | TypeScript 5 |
| Styling | Tailwind CSS 3, tw-animate-css |
| UI primitives | `@base-ui/react`, CVA, shadcn/ui (base-nova style) |
| Icons | Lucide React |
| Database / Auth / Storage | Supabase (PostgreSQL + Row Level Security + SSR auth) |
| Supabase client | `@supabase/ssr` ^0.10 |

---

## Important Business Rules

1. **Vendors must not directly browse/manage gw_products** — the GW product remains the hidden matching layer behind mediated catalog flows
2. **Vendors cannot see each other** — RLS enforces this at the database level
3. **GW Products are vendor-neutral** — multiple vendors can map to the same GW Product without revealing each other's existence
4. **HIDE_VENDOR defaults to true** — vendor identity is hidden in clearance module until negotiation starts
5. **WA codes are unique per water authority** — enforced by UNIQUE(water_authority_id, wa_code)
6. **One price per vendor per WA code** — enforced by UNIQUE(vendor_id, wa_code_id) on price_table
7. **Price visibility in WA/customer UX is negotiation-gated** — store price data but hide it until negotiation flow allows display
8. **Both `vendor_products.sale_price_per_unit` and `price_table` are valid pricing sources** depending on workflow context
9. **Spec values are admin-managed** — never hardcode spec options in the frontend, always query spec_values table
10. **Cascading dropdowns must use spec_applicability** — never hardcode which specs apply to which products
11. **DN and OD are integers** — stored as numbers (80, 100, 150) not strings ("DN100"), formatted in the UI
12. **WA product page access is company-type scoped** — non-superuser actors must belong to a company with `water_authority` in `companies.company_types`
13. **Superuser override is global and cookie-backed** — effective actor context is resolved from auth profile + optional `gwfc_override`
14. **Security settings are superuser-only** — the settings security page is not available to non-superuser actors
