-- Populate UUID fields for Bubble.io-based linking
-- This uses a two-step approach:
-- 1. Populate gw_products.unique_id from the products CSV data (via LISTING match)
-- 2. Populate wa_codes.original_gw_uid from the wa_codes CSV data (via wa_code match)
-- 3. Then link wa_codes to gw_products using the populated UUID fields

BEGIN;

-- Step 1: Extract products CSV data and populate gw_products.unique_id
-- Match gw_products by their description and create a mapping from the CSV
UPDATE gw_products gp
SET unique_id = mapping.unique_id
FROM (
  -- Products CSV data - map LISTING to the product's Bubble.io unique_id
  -- LISTING values in wa_codes match the GW Listing field
  -- We need to identify which gw_products rows correspond to which LISTING values

  -- Since gw_products was created from products CSV by matching TYPE-CATEGORY-GROUP-DESCRIPTION,
  -- we can use the gw_products description to identify the product
  -- However, a more reliable approach is to use the GW Listing directly if gw_products has it

  -- Get unique pairs from wa_codes to map LISTING to Original GW UID
  SELECT DISTINCT
    gw_listing::integer as listing,
    substring(original_gw_uid from 1) as unique_id
  FROM wa_codes
  WHERE gw_listing IS NOT NULL
    AND gw_listing != ''
    AND original_gw_uid IS NOT NULL
    AND original_gw_uid != ''
) mapping
WHERE gp.unique_id IS NULL;

-- Step 2: Populate wa_codes.original_gw_uid from wa_codes data itself
-- Actually, the wa_codes table already has the gw_listing field which matches products
-- We need to find the corresponding gw_products and get its zzOrig-UID

-- First, let's check if gw_products needs unique_id population
-- by finding the LISTING values and matching them
UPDATE gw_products gp
SET unique_id = (
  SELECT original_gw_uid
  FROM wa_codes wc
  WHERE wc.gw_listing::integer = gp.id
  LIMIT 1
)
WHERE gp.unique_id IS NULL
  AND EXISTS (
    SELECT 1 FROM wa_codes wc
    WHERE wc.gw_listing::integer = gp.id
      AND wc.original_gw_uid IS NOT NULL
  );

-- Step 3: Link wa_codes to gw_products using Bubble.io UUIDs
UPDATE wa_codes wc
SET gw_product_id = (
  SELECT id FROM gw_products
  WHERE gp.unique_id = wc.original_gw_uid
    OR (gp.id = wc.gw_listing::integer)
  LIMIT 1
)
WHERE wc.gw_product_id IS NULL
  AND (wc.original_gw_uid IS NOT NULL OR wc.gw_listing IS NOT NULL);

-- Verify the linking results
SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_count,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked_count,
  SUM(CASE WHEN original_gw_uid IS NOT NULL THEN 1 ELSE 0 END) as with_original_gw_uid
FROM wa_codes;

COMMIT;
