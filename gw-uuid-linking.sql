-- Link wa_codes to gw_products using Bubble.io UUIDs
-- Step 1: Add UUID fields if they don't exist
-- Step 2: Populate from CSV data
-- Step 3: Match and link

BEGIN;

-- Add unique_id column to gw_products (if not exists)
ALTER TABLE gw_products
ADD COLUMN IF NOT EXISTS unique_id TEXT;

-- Add original_gw_uid column to wa_codes (if not exists)
ALTER TABLE wa_codes
ADD COLUMN IF NOT EXISTS original_gw_uid TEXT;

-- Match wa_codes to gw_products using the UUID linkage
UPDATE wa_codes
SET gw_product_id = (
  SELECT id FROM gw_products
  WHERE gw_products.unique_id = wa_codes.original_gw_uid
  LIMIT 1
)
WHERE gw_product_id IS NULL
  AND original_gw_uid IS NOT NULL
  AND original_gw_uid != '';

-- Verify the linking
SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked_via_uuid,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked
FROM wa_codes
WHERE original_gw_uid IS NOT NULL AND original_gw_uid != '';

COMMIT;
