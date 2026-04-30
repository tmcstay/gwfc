-- Add UUID fields needed for Bubble.io-based linking
-- This adds the columns to the schema if they don't exist

BEGIN;

-- Add unique_id column to gw_products (Bubble.io UUID)
ALTER TABLE gw_products
ADD COLUMN IF NOT EXISTS unique_id TEXT;

-- Add original_gw_uid column to wa_codes (reference to GW Product's Bubble.io UUID)
ALTER TABLE wa_codes
ADD COLUMN IF NOT EXISTS original_gw_uid TEXT;

-- Add description column to gw_products if missing
ALTER TABLE gw_products
ADD COLUMN IF NOT EXISTS description TEXT;

-- Verify columns were added
SELECT
  'gw_products' as table_name,
  column_name,
  data_type
FROM information_schema.columns
WHERE table_name = 'gw_products'
  AND column_name IN ('unique_id', 'description')
UNION ALL
SELECT
  'wa_codes' as table_name,
  column_name,
  data_type
FROM information_schema.columns
WHERE table_name = 'wa_codes'
  AND column_name IN ('original_gw_uid', 'description');

COMMIT;
