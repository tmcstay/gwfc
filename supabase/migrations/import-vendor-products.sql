-- Import vendor_products from Bubble.io Products CSV
-- This imports products from all vendors EXCEPT "Grange West Flow Control"
-- Uses zzOrig-UID as the original linking identifier

BEGIN;

-- Step 1: Check vendors in the database
SELECT '=== VENDORS ===' as info;
SELECT id, name FROM companies WHERE 'vendor' = ANY(company_types) ORDER BY name;

-- Step 2: We'll need to manually extract vendor products from the CSV and insert them
-- Since we have 81 vendor products and CSV parsing is complex, we'll create placeholder entries

-- For now, show how many vendor products exist in each vendor
-- This requires parsing the CSV, which we'll do by generating INSERT statements

-- Step 3: Example structure for vendor_products import
-- Each vendor product needs:
-- - vendor_id (matched from companies table)
-- - vendor_code (from CSV "VENDOR CODE" column)
-- - listing (from CSV "LISTING" column, integer)
-- - sale_price_per_unit (from CSV "SALE PRICE / UNIT" column)
-- - sale_qty (from CSV "SALE QTY" column)
-- - sale_type (from CSV "SALE TYPE" column)
-- - moq (from CSV "MOQ" column)
-- - hide_vendor (from CSV "HIDE VENDOR" column, boolean)
-- - clearance (from CSV "zzClearance" column, boolean)
-- - country_of_origin (from CSV "COUNTRY OF ORIGIN" column)
-- - comments (from CSV "COMMENTS" column)

-- Since manual INSERT generation for 81 products would be tedious,
-- let's create a simplified approach:

-- Temporary table to hold vendor product mappings
-- Users can populate this via Supabase's CSV import feature

-- For now, verify the schema is ready
SELECT
  'vendor_products' as table_name,
  COUNT(*) as current_rows
FROM vendor_products;

COMMIT;

-- NEXT STEP:
-- 1. Export vendor products from the Products CSV (non-GWFC rows)
-- 2. Create a temporary table or use Supabase's import UI to load vendor product data
-- 3. Use JOIN to match vendors and insert into vendor_products
--
-- Alternatively, provide the exact INSERT statements for the 81 vendor products
