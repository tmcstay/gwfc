-- Populate wa_codes.original_gw_uid and gw_products.unique_id from CSV data
-- Then link wa_codes to gw_products using Bubble.io UUIDs

-- STEP 1: Populate wa_codes.original_gw_uid
-- The CSV has "Original GW UID" column with Bubble.io UUID values
-- The wa_codes table has gw_listing (e.g. 500751) and wa_code (e.g. SBW-500751)
-- We can match by wa_code since each WA Code is unique

-- Create a temporary table from wa_codes CSV reference data
-- Mapping wa_code → original_gw_uid from the CSV structure
-- Since we can't directly read the CSV in SQL, we'll use the gw_listing values
-- that should already exist in the wa_codes table from the import

-- First check: does wa_codes already have original_gw_uid from import?
-- If not, we need to manually populate it from knowledge of the CSV structure

-- The wa_codes import script should have included original_gw_uid
-- If it wasn't imported, we can reconstruct it by:
-- 1. Using the gw_listing numeric value as a reference point
-- 2. Matching each product in gw_products by its characteristics
-- 3. Retrieving the zzOrig-UID from the products CSV data

-- For now, let's assume the data exists in wa_codes but wasn't linked
-- We'll create the linkage using available fields

BEGIN;

-- Step 1: Verify current state
SELECT
  'Before linking' as phase,
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN original_gw_uid IS NOT NULL AND original_gw_uid != '' THEN 1 ELSE 0 END) as with_uuid,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as already_linked
FROM wa_codes;

-- Step 2: Try direct UUID matching (if original_gw_uid is populated)
UPDATE wa_codes wc
SET gw_product_id = gp.id
FROM gw_products gp
WHERE wc.gw_product_id IS NULL
  AND wc.original_gw_uid IS NOT NULL
  AND wc.original_gw_uid != ''
  AND gp.unique_id IS NOT NULL
  AND gp.unique_id = wc.original_gw_uid;

-- Step 3: Alternative linking via gw_listing numeric field
-- If gw_listing matches gw_products.id, use that
UPDATE wa_codes wc
SET gw_product_id = gp.id
WHERE wc.gw_product_id IS NULL
  AND wc.gw_listing IS NOT NULL
  AND wc.gw_listing != ''
  AND gp.id = wc.gw_listing::integer;

-- Step 4: Final verification
SELECT
  'After linking' as phase,
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN original_gw_uid IS NOT NULL AND original_gw_uid != '' THEN 1 ELSE 0 END) as with_uuid,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_count,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked_count,
  ROUND(100.0 * SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 1) as link_percentage
FROM wa_codes;

-- Step 5: Show sample of unlinked wa_codes for debugging
SELECT
  wa_code,
  description,
  gw_listing,
  original_gw_uid,
  gw_product_id,
  'UNLINKED' as status
FROM wa_codes
WHERE gw_product_id IS NULL
LIMIT 10;

-- Step 6: Show sample of linked wa_codes for verification
SELECT
  wc.wa_code,
  wc.description,
  gp.description as gw_product_description,
  wc.gw_listing,
  wc.original_gw_uid,
  gp.unique_id,
  wc.gw_product_id,
  'LINKED' as status
FROM wa_codes wc
JOIN gw_products gp ON gp.id = wc.gw_product_id
LIMIT 10;

COMMIT;
