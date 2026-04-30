-- Populate wa_codes.original_gw_uid and gw_products.unique_id from CSV files
-- This reads the CSV data and populates the UUID fields

BEGIN;

-- Create temp table for WA Codes CSV data
CREATE TEMP TABLE wa_codes_csv (
  available TEXT,
  branch TEXT,
  branch_contact TEXT,
  category TEXT,
  critical TEXT,
  "group" TEXT,
  gw_listing TEXT,
  original_gw_uid TEXT,
  type TEXT,
  wa_code TEXT,
  wa_code_alt_1 TEXT,
  wa_code_alt_2 TEXT,
  wa_description TEXT,
  water_authority TEXT,
  zz_sort TEXT,
  creation_date TEXT,
  modified_date TEXT,
  slug TEXT,
  creator TEXT,
  unique_id TEXT
);

-- Load WA Codes CSV
COPY wa_codes_csv FROM 'supabase/migrations/bubble/export_All-WA-Codes-modified--_2026-04-28_04-22-54.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', QUOTE '"', ESCAPE '"');

-- Populate wa_codes.original_gw_uid by matching wa_code
UPDATE wa_codes wc
SET original_gw_uid = csv.original_gw_uid
FROM wa_codes_csv csv
WHERE wc.wa_code = csv.wa_code
  AND csv.original_gw_uid IS NOT NULL
  AND csv.original_gw_uid != '';

-- Create temp table for Products CSV data
CREATE TEMP TABLE products_csv (
  angle TEXT,
  application TEXT,
  approvals TEXT,
  barrel TEXT,
  bolts_qty TEXT,
  bolts_nuts TEXT,
  brand TEXT,
  bypass TEXT,
  category TEXT,
  closure TEXT,
  coating TEXT,
  comments TEXT,
  "condition" TEXT,
  contact TEXT,
  country_of_origin TEXT,
  description TEXT,
  disc TEXT,
  dn TEXT,
  end_type TEXT,
  family TEXT,
  files TEXT,
  flange_type TEXT,
  flanges TEXT,
  gaskets TEXT,
  "group" TEXT,
  hide_vendor TEXT,
  images TEXT,
  length_mm TEXT,
  liner TEXT,
  listing TEXT,
  location TEXT,
  manufacturer TEXT,
  material TEXT,
  moq TEXT,
  od TEXT,
  od_end TEXT,
  od_end2 TEXT,
  od_start TEXT,
  od_start2 TEXT,
  offset TEXT,
  offtake TEXT,
  pressure TEXT,
  qty_split TEXT,
  range TEXT,
  range1 TEXT,
  sale_price_unit TEXT,
  sale_qty TEXT,
  sale_type TEXT,
  seal TEXT,
  seat TEXT,
  sort TEXT,
  standard TEXT,
  stem TEXT,
  top_mount TEXT,
  turns_to_close TEXT,
  type TEXT,
  vendor TEXT,
  vendor_code TEXT,
  wedge TEXT,
  weight_kg TEXT,
  zz_archive TEXT,
  zz_gw_code TEXT,
  zz_clearance TEXT,
  zz_distrib_appr TEXT,
  zz_distrib_sub TEXT,
  zz_id_cat TEXT,
  zz_id_grp TEXT,
  zz_id_key TEXT,
  zz_id_ty TEXT,
  zz_image_no TEXT,
  zz_orig_listing TEXT,
  zz_orig_uid TEXT,
  zz_orig_vendor TEXT,
  zz_orig_vendor_code TEXT,
  zz_wa_customer_code TEXT,
  zz_wa_vendor_code TEXT,
  creation_date TEXT,
  modified_date TEXT,
  slug TEXT,
  creator TEXT,
  unique_id TEXT
);

-- Load Products CSV
COPY products_csv FROM 'supabase/migrations/bubble/export_All-PRODUCTS--_2026-04-28_04-22-27.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', QUOTE '"', ESCAPE '"');

-- Populate gw_products.unique_id by matching on description or other fields
-- First try: match by listing number (if gw_products has this info stored)
-- Second try: match by description and type/category/group
UPDATE gw_products gp
SET unique_id = csv.unique_id
FROM products_csv csv
WHERE gp.description = csv.description
  AND csv.unique_id IS NOT NULL
  AND csv.unique_id != ''
  AND gp.unique_id IS NULL;

-- Show results
SELECT '=== WA CODES UUID POPULATION ===' as section;
SELECT
  COUNT(*) as total,
  SUM(CASE WHEN original_gw_uid IS NOT NULL THEN 1 ELSE 0 END) as with_original_gw_uid
FROM wa_codes;

SELECT '=== GW PRODUCTS UUID POPULATION ===' as section;
SELECT
  COUNT(*) as total,
  SUM(CASE WHEN unique_id IS NOT NULL THEN 1 ELSE 0 END) as with_unique_id
FROM gw_products;

COMMIT;
