# Schema Decisions

This document summarizes the key database design decisions made for the GWFC catalog and pricing platform.

## Decision Log (Executive Summary)

| Decision | Status | Primary Migrations | Owner Scope |
|---|---|---|---|
| Staging-first ETL with deterministic UUID generation | Implemented | 003, 009 | Data platform |
| Normalized taxonomy (type -> category -> group) | Implemented | 001, 009 | Data model |
| `spec_values` + `spec_applicability` for controlled spec vocab | Implemented | 001 | Catalog schema |
| Blind UID linkage engine for WA <-> GW <-> Vendor | Implemented + reconciled | 019 (plus reconciliation scripts) | Data integration |
| `product_vendor_map` as provenance/mapping bridge | Implemented | 012, 013 | Catalog integration |
| Description source split (WA vs vendor) | Implemented | 020, 021 | Product content |
| Storage-backed product images + unique sort order | Implemented | 022, 023 | Media pipeline |
| RLS evolution from strict ownership to controlled authenticated read | Implemented | 001, 010, 011, 017, 019 | Security + app access |
| WA staging import with safe FK resolution and null-safe branch/contact handling | Implemented | 014, 016 | WA ingestion |
| UUID FKs as relational truth; listing numbers informational only | Implemented principle | 019 (enforced in linkage/backfill logic) | Platform principle |

## 1) Staging-First ETL and Deterministic IDs

Decision:
- Use a staging schema and staged raw tables for Bubble CSV imports before writing to normalized public tables.
- Generate deterministic UUIDs using `staging.uuid_from_text(entity, source)` so cross-table links are reproducible across re-imports.

Why:
- Bubble exports contain text IDs and inconsistent typing.
- Deterministic UUID generation avoids link drift and allows safe reprocessing.

Where implemented:
- `supabase/migrations/003_bubble_staging_import.sql`
- `supabase/migrations/009_transform_products_to_public.sql`

Implications:
- Import jobs are idempotent-friendly.
- Foreign key chains remain stable when source records are reloaded.

## 2) Product Taxonomy is Normalized (Type -> Category -> Group)

Decision:
- Keep taxonomy as first-class normalized lookup tables:
  - `product_types`
  - `product_categories` (scoped to type)
  - `product_groups` (scoped to category)

Why:
- Enforces consistent classification.
- Supports constrained matching from raw display strings.

Where implemented:
- `supabase/migrations/001_initial_schema.sql`
- taxonomy mapping logic in `supabase/migrations/009_transform_products_to_public.sql`

Implications:
- CSV text values are mapped to canonical FK IDs.
- Ambiguity is reduced by type/category scoping in joins.

## 3) Spec Values Approach (Controlled Vocabulary + Applicability)

Decision:
- Store spec values in a generic dictionary table `spec_values(field, value)`.
- Store allowed context in `spec_applicability` (value can be constrained by type/category/group).

Why:
- New spec values can be added without schema changes.
- Field-level validation and UI picklists are centralized.
- Applicability rules prevent invalid combinations by taxonomy context.

Where implemented:
- `supabase/migrations/001_initial_schema.sql`

Implications:
- Product spec options are data-driven, not hard-coded.
- Governance happens by data updates rather than DDL changes.

## 4) Blind Matching / Linkage Engine for WA <-> GW <-> Vendor

Decision:
- Use source UID linkage chain as primary matching mechanism:
  - WA `Original GW UID`
  - Products `zzOrig-UID`
  - `product_vendor_map.source_bubble_id`
- Use deterministic UUID fallback (`uuid_from_text`) when explicit map rows are missing.
- Treat listing numbers as informational, not relational keys.

Why:
- Source exports are not fully relational and include gaps.
- UID-based linking is more stable than matching by text or listing values.

Where implemented:
- Structural linkage model and backfill: `supabase/migrations/019_link_gw_products_and_populate_vendor_products.sql`
- Supporting operational reconciliation scripts:
  - `scripts/reconcile-original-uids.js`
  - `scripts/link-remaining-wa-codes.js`

Implications:
- FK chain now follows UUID relations:
  - `wa_codes.gw_product_id -> gw_products.id`
  - `gw_products.wa_code_id -> wa_codes.id`
  - `vendor_products.gw_product_id -> gw_products.id`
- Data repair can be rerun without rebuilding schema.

## 5) Vendor Mapping as a Dedicated Bridge Table

Decision:
- Introduce `product_vendor_map` to persist Bubble-origin vendor-to-GW relationships and source UID context.

Why:
- Bubble provenance data is needed beyond what normalized product tables hold.
- Enables deterministic re-linking and auditing.

Where implemented:
- `supabase/migrations/012_product_vendor_map_table.sql`
- seed/import in `supabase/migrations/013_import_product_vendor_map_seed.sql`

Implications:
- Link diagnostics and reconciliation are simpler.
- `vendor_products` can be rebuilt/backfilled from this bridge.

## 6) Description Source-of-Truth Split

Decision:
- Keep WA descriptions sourced from WA CSV into `wa_codes.wa_description`.
- Keep vendor-side descriptions sourced from Products CSV into `vendor_products.description`.
- Add `price_table.description` for legacy/parallel pricing display paths.

Why:
- WA authority description and vendor commercial description are not the same business meaning.
- UI requires consistent vendor description regardless of query path.

Where implemented:
- `supabase/migrations/020_add_description_to_vendor_products.sql`
- `supabase/migrations/021_add_description_to_price_table.sql`

Implications:
- Avoids accidental WA description leakage into vendor rows.
- Supports both vendor-product and price-table rendering strategies.

## 7) Product Images are Storage-Backed and Relationally Indexed

Decision:
- Store files in Supabase Storage bucket `product-images`.
- Reference images in `product_images` with `gw_product_id` and `sort_order`.
- Enforce unique `(gw_product_id, sort_order)`.

Why:
- Multiple images per product require ordered references.
- Unique ordering avoids duplicate sort collisions.

Where implemented:
- `supabase/migrations/022_create_product_images_storage.sql`
- `supabase/migrations/023_add_product_images_unique_constraint.sql`

Implications:
- First image can be selected deterministically.
- Re-imports can be made idempotent with upsert patterns.

## 8) RLS Policy Model (Evolved from Strict Ownership to Controlled Shared Read)

Decision:
- Start with strict ownership and admin controls.
- Evolve to support app read scenarios for authenticated users where required.

Baseline (initial):
- Profiles: self-read policy.
- GW products: admin-only.
- Vendor products and price table: vendor-own-company only.
- WA stock: own rows plus explicit visibility shares.

Policy expansions:
- Add `superuser` role and broaden key admin policies.
  - `supabase/migrations/010_superuser_role_and_policy_access.sql`
  - `supabase/migrations/011_superuser_profile_and_policy_updates.sql`
- Add authenticated read for WA codes.
  - `supabase/migrations/017_wa_codes_visibility_and_seed_fix.sql`
- Add authenticated read for vendor products to support WA/customer catalog views.
  - `supabase/migrations/019_link_gw_products_and_populate_vendor_products.sql`
- Keep admin/superuser write controls for managed tables.

Implications:
- UI pages can display cross-vendor catalog/pricing to logged-in users.
- Write access remains role-gated.
- Auditability and least-privilege are balanced against read-path usability.

## 9) WA Import Decisions and Constraints

Decision:
- Import WA codes through staging table (`staging.wa_codes_import`) and resolve FKs by text normalization.
- Keep unresolved branch and branch_contact as null unless explicit mapping exists.
- Import alternative codes into `wa_code_alternatives`.

Why:
- Source data quality for branches/users is inconsistent.
- Avoid unsafe guessed FK assignments.

Where implemented:
- `supabase/migrations/014_wa_codes_staging_table.sql`
- `supabase/migrations/016_import_wa_codes_to_production.sql`

Implications:
- Main WA code records are imported safely with deterministic constraints.
- Enrichment of branch/user relations can be added later as a separate mapping phase.

## 10) Practical Data Governance Principles Used

- UUID foreign keys are the relational source of truth; listing numbers are not used for joins.
- Idempotent import/backfill patterns are preferred (`ON CONFLICT ... DO UPDATE`).
- Staging preserves raw source fidelity; public schema remains normalized and constrained.
- RLS is treated as product behavior, not only security plumbing, and adjusted when UI requirements changed.

## Quick Reference: Core Relationship Chain

- `wa_codes.gw_product_id -> gw_products.id`
- `gw_products.wa_code_id -> wa_codes.id`
- `vendor_products.gw_product_id -> gw_products.id`
- `product_vendor_map.gw_product_id -> gw_products.id` (provenance/mapping bridge)
