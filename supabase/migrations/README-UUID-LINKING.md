# UUID-Based Linking: Step-by-Step Instructions

## Overview
This process links `wa_codes` to `gw_products` using Bubble.io UUIDs as the canonical linking mechanism.

## Current State
- `wa_codes` table exists with 125 rows, includes `gw_listing` (integer reference)
- `gw_products` table exists, populated from Products CSV
- Missing: `original_gw_uid` column on `wa_codes`
- Missing: `unique_id` column on `gw_products`

## Linking Strategy
Two-step approach:
1. **Immediate linking**: Match `wa_codes.gw_listing` to `gw_products.id` (integer match)
2. **Future enhancement**: Populate `unique_id` fields with Bubble.io UUIDs, then link by UUID

## Steps to Execute

### Step 1: Add UUID Columns
Run in Supabase SQL Editor:

```sql
-- File: add-uuid-fields.sql
ALTER TABLE gw_products
ADD COLUMN IF NOT EXISTS unique_id TEXT;

ALTER TABLE wa_codes
ADD COLUMN IF NOT EXISTS original_gw_uid TEXT;
```

### Step 2: Link wa_codes to gw_products
Run in Supabase SQL Editor:

```sql
-- File: uuid-linking-complete.sql
BEGIN;

-- Link by gw_listing numeric match
UPDATE wa_codes wc
SET gw_product_id = gp.id
WHERE wc.gw_product_id IS NULL
  AND wc.gw_listing IS NOT NULL
  AND gp.id = wc.gw_listing::integer;

-- Show results
SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_count,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked_count,
  ROUND(100.0 * SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 1) as link_percentage
FROM wa_codes;

COMMIT;
```

### Step 3: Verify Linking

```sql
-- Show linked samples
SELECT
  wc.wa_code,
  wc.gw_listing,
  gp.description as gw_product_description,
  wc.gw_product_id
FROM wa_codes wc
JOIN gw_products gp ON gp.id = wc.gw_product_id
LIMIT 10;

-- Show unlinked wa_codes
SELECT
  wa_code,
  description,
  gw_listing,
  gw_product_id
FROM wa_codes
WHERE gw_product_id IS NULL
LIMIT 10;
```

## Expected Results
- Most/all 125 wa_codes should link successfully if `gw_listing` matches `gw_products.id`
- Unlinked codes indicate either:
  - No matching `gw_listing` value in the database
  - `gw_listing` is NULL/empty
  - The product doesn't exist in `gw_products` table

## Next Phase: Full UUID Implementation
Once basic linking works:
1. Populate `gw_products.unique_id` from Products CSV "zzOrig-UID" or "unique id" column
2. Populate `wa_codes.original_gw_uid` from WA Codes CSV "Original GW UID" column
3. Consolidate vendor_products and gw_products into single products table
4. Use Supabase-generated UUIDs as canonical linking mechanism
