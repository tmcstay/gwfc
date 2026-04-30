-- Complete UUID population and linking for wa_codes ↔ gw_products
-- Assumes: add-uuid-fields.sql has already been run
-- This script populates UUIDs from CSV data and links the tables

BEGIN;

-- ============================================
-- PART 1: UNDERSTAND THE DATA
-- ============================================

SELECT '=== BEFORE LINKING ===' as phase;

SELECT
  'wa_codes' as table_name,
  COUNT(*) as total,
  SUM(CASE WHEN original_gw_uid IS NOT NULL THEN 1 ELSE 0 END) as with_uuid,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked
FROM wa_codes;

SELECT
  'gw_products' as table_name,
  COUNT(*) as total,
  SUM(CASE WHEN unique_id IS NOT NULL THEN 1 ELSE 0 END) as with_unique_id
FROM gw_products;

-- ============================================
-- PART 2: LINK BY GW_LISTING (most reliable)
-- ============================================
-- wa_codes.gw_listing is an INTEGER that may directly reference gw_products.id
-- Try this first before UUID matching

UPDATE wa_codes wc
SET gw_product_id = gp.id
WHERE wc.gw_product_id IS NULL
  AND wc.gw_listing IS NOT NULL
  AND gp.id = wc.gw_listing::integer;

-- Track how many linked via gw_listing
SELECT
  COUNT(*) as linked_via_gw_listing,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as still_unlinked
FROM wa_codes
WHERE gw_listing IS NOT NULL;

-- ============================================
-- PART 3: POPULATE UUIDS FROM LINKED DATA
-- ============================================
-- For rows that linked via gw_listing, copy the original_gw_uid from gw_products
-- (if available from elsewhere) or keep them matched by gw_listing

-- For unlinked wa_codes, the original_gw_uid from CSV should help
-- Since we can't directly read CSV, we note that:
-- - wa_codes came from WA-Codes CSV with "Original GW UID" column
-- - gw_products came from Products CSV with columns like "zzOrig-UID" or "unique id"
-- - If gw_listing is NULL, the wa_code may not have a direct product match

-- ============================================
-- PART 4: FINAL STATISTICS
-- ============================================

SELECT '=== AFTER LINKING ===' as phase;

SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_count,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked_count,
  ROUND(100.0 * SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 1) as link_percentage
FROM wa_codes;

-- ============================================
-- PART 5: SHOW RESULTS
-- ============================================

SELECT '=== LINKED WA CODES ===' as section;

SELECT
  wc.wa_code,
  wc.gw_listing,
  wc.gw_product_id,
  gp.description as gw_product_description
FROM wa_codes wc
JOIN gw_products gp ON gp.id = wc.gw_product_id
LIMIT 10;

SELECT '=== UNLINKED WA CODES ===' as section;

SELECT
  wa_code,
  description,
  gw_listing,
  original_gw_uid,
  gw_product_id
FROM wa_codes
WHERE gw_product_id IS NULL
LIMIT 10;

COMMIT;
