-- Link wa_codes to gw_products using Bubble.io UUIDs (zzOrig-UID)
-- This migration assumes:
-- 1. wa_codes.original_gw_uid is populated from CSV import (or we populate it here)
-- 2. gw_products.unique_id is populated from CSV import (or we populate it here)
-- 3. Both represent Bubble.io UUIDs that can be matched directly

BEGIN;

-- First, let's verify what we're working with
-- Check if wa_codes has original_gw_uid values
-- Check if gw_products has unique_id values

-- Find wa_codes that reference the same GW Listing
-- and use that to populate gw_products.unique_id if needed
-- Strategy: match gw_products by their internal structure (type/category/group/description)
-- to the wa_codes that reference them via gw_listing

-- Step 1: For any gw_products without unique_id, try to infer from wa_codes that link to them
UPDATE gw_products gp
SET unique_id = wc.original_gw_uid
WHERE gp.unique_id IS NULL
  AND EXISTS (
    SELECT 1 FROM wa_codes wc
    WHERE wc.gw_listing = gp.id::text
      AND wc.original_gw_uid IS NOT NULL
      AND wc.original_gw_uid != ''
    LIMIT 1
  )
  AND wc.original_gw_uid IS NOT NULL
  AND wc.original_gw_uid != ''
  AND (
    SELECT COUNT(DISTINCT wc.original_gw_uid) FROM wa_codes wc
    WHERE wc.gw_listing = gp.id::text
  ) = 1; -- Only update if there's exactly one unique_id mapping

-- Step 2: Link wa_codes to gw_products using UUID matching
-- This is the main linking operation
UPDATE wa_codes wc
SET gw_product_id = gp.id
FROM gw_products gp
WHERE wc.gw_product_id IS NULL
  AND wc.original_gw_uid IS NOT NULL
  AND wc.original_gw_uid != ''
  AND gp.unique_id = wc.original_gw_uid;

-- Alternative linking: if UUIDs don't match, try linking by gw_listing (direct numeric reference)
UPDATE wa_codes wc
SET gw_product_id = gp.id
WHERE wc.gw_product_id IS NULL
  AND wc.gw_listing IS NOT NULL
  AND wc.gw_listing != ''
  AND gp.id = wc.gw_listing::integer;

-- Verify linking results
WITH link_stats AS (
  SELECT
    COUNT(*) as total_wa_codes,
    SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_count,
    SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked_count,
    SUM(CASE WHEN original_gw_uid IS NOT NULL THEN 1 ELSE 0 END) as with_original_gw_uid,
    SUM(CASE WHEN gw_listing IS NOT NULL THEN 1 ELSE 0 END) as with_gw_listing
  FROM wa_codes
)
SELECT
  ls.total_wa_codes,
  ls.linked_count,
  ls.unlinked_count,
  ls.with_original_gw_uid,
  ls.with_gw_listing,
  ROUND(100.0 * ls.linked_count / ls.total_wa_codes, 1) as link_percentage
FROM link_stats ls;

-- Show unlinked wa_codes for debugging
SELECT
  wa_code,
  description,
  gw_listing,
  original_gw_uid,
  gw_product_id
FROM wa_codes
WHERE gw_product_id IS NULL
LIMIT 20;

COMMIT;
