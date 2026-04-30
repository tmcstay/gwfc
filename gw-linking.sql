-- Link gw_products to wa_codes by type/category/group matching
-- This works because water industry products are typically unique per type/category/group combo
-- Generated: 2026-04-28T04:54:40.666Z

BEGIN;

UPDATE wa_codes
SET gw_product_id = (
  SELECT id FROM gw_products
  WHERE gw_products.type_id = wa_codes.type_id
    AND gw_products.category_id = wa_codes.category_id
    AND gw_products.group_id = wa_codes.group_id
  LIMIT 1
)
WHERE gw_product_id IS NULL
  AND type_id IS NOT NULL
  AND category_id IS NOT NULL
  AND group_id IS NOT NULL;

-- Verify the linking worked
SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked
FROM wa_codes;

COMMIT;
