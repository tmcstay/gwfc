# Bubble to Supabase Import Runbook

This project includes a staged import migration at:

- `supabase/migrations/003_bubble_staging_import.sql`

## 1) Apply migration

```bash
npx supabase db push
```

This creates:

- `staging` schema
- helper conversion functions
- `*_raw` staging tables
- transform/upsert SQL blocks

## 2) Export CSV from Bubble

Export each Bubble data type as CSV and map to these raw tables:

- `staging.companies_raw`
- `staging.company_branches_raw`
- `staging.product_types_raw`
- `staging.product_categories_raw`
- `staging.product_groups_raw`
- `staging.gw_products_raw`
- `staging.wa_codes_raw`
- `staging.price_table_raw`

Use the exact column names from each `CREATE TABLE` block in the migration.

## 3) Import CSVs into staging

In Supabase dashboard:

1. Open Table Editor
2. Switch schema to `staging`
3. Open each `*_raw` table
4. Use Import Data (CSV)

## 4) Run transform section

In SQL Editor, run the transform/upsert section from:

- `supabase/migrations/003_bubble_staging_import.sql`

The loader uses deterministic IDs derived from Bubble IDs to preserve relationships.

## 5) Validate

Run the validation SQL at the bottom of:

- `supabase/migrations/003_bubble_staging_import.sql`

## Notes

- Bubble IDs are not UUIDs; this migration converts them deterministically.
- Re-running is safe due to `ON CONFLICT` upserts.
- Keep staging tables until data verification is complete.
- Expand the same pattern for additional tables (e.g., `vendor_products`, files, images) once base entities are confirmed.
