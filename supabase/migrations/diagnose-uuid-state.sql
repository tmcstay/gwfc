-- Diagnostic: Check the current state of UUID fields
-- Run this first to understand what we're working with

-- Check wa_codes table structure and content
SELECT 'wa_codes table info:' as info;

SELECT
  COUNT(*) as total_rows,
  COUNT(DISTINCT wa_code) as distinct_wa_codes,
  COUNT(DISTINCT gw_listing) as distinct_gw_listings,
  SUM(CASE WHEN gw_listing IS NOT NULL AND gw_listing != '' THEN 1 ELSE 0 END) as rows_with_gw_listing,
  SUM(CASE WHEN original_gw_uid IS NOT NULL AND original_gw_uid != '' THEN 1 ELSE 0 END) as rows_with_original_gw_uid,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as rows_with_gw_product_id
FROM wa_codes;

-- Show first 3 wa_codes rows with all relevant fields
SELECT
  wa_code,
  gw_listing,
  original_gw_uid,
  gw_product_id,
  description
FROM wa_codes
LIMIT 3;

-- Check gw_products table
SELECT 'gw_products table info:' as info;

SELECT
  COUNT(*) as total_rows,
  SUM(CASE WHEN unique_id IS NOT NULL AND unique_id != '' THEN 1 ELSE 0 END) as rows_with_unique_id,
  SUM(CASE WHEN unique_id IS NULL THEN 1 ELSE 0 END) as rows_without_unique_id
FROM gw_products;

-- Show first 3 gw_products rows with relevant fields
SELECT
  id,
  unique_id,
  description
FROM gw_products
LIMIT 3;

-- Check if gw_listing values in wa_codes exist as IDs in gw_products
SELECT 'Linking check:' as info;

SELECT
  SUM(CASE WHEN gp.id IS NOT NULL THEN 1 ELSE 0 END) as wa_codes_with_matching_gp_id,
  COUNT(DISTINCT wc.gw_listing) as distinct_gw_listing_values
FROM wa_codes wc
LEFT JOIN gw_products gp ON gp.id = wc.gw_listing::integer
WHERE wc.gw_listing IS NOT NULL AND wc.gw_listing != '';
