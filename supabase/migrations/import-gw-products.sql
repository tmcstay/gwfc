-- Import GWFC Products from Bubble.io Products CSV
-- This imports only products where VENDOR = "Grange West Flow Control"
-- and populates gw_products.unique_id with the CSV's "unique id" column

BEGIN;

-- Step 1: Create temp table structure matching the Products CSV
CREATE TEMP TABLE products_import (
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
  condition_field TEXT,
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
  group_field TEXT,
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
  offset_field TEXT,
  offtake TEXT,
  pressure TEXT,
  qty_split TEXT,
  range_field TEXT,
  range1 TEXT,
  sale_price_unit TEXT,
  sale_qty TEXT,
  sale_type TEXT,
  seal TEXT,
  seat TEXT,
  sort_field TEXT,
  standard TEXT,
  stem TEXT,
  top_mount TEXT,
  turns_to_close TEXT,
  type_field TEXT,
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

-- Step 2: Load CSV data
-- Note: This uses COPY which may need to run from a file:// path or via Supabase's import UI
-- Alternative: You may need to upload the CSV via Supabase's table import feature

-- Step 3: For now, show how many GWFC products we have in the CSV
-- (requires CSV to be in a readable format)

-- Placeholder: When CSV is loaded, run this query:
-- SELECT COUNT(*) FROM products_import WHERE vendor = 'Grange West Flow Control';

-- Step 4: Insert GWFC products into gw_products
-- This will be run AFTER the CSV is loaded into products_import
INSERT INTO gw_products (
  name,
  description,
  brand,
  family,
  manufacturer,
  sort,
  comments,
  type_id,
  category_id,
  group_id,
  dn_primary,
  dn_secondary,
  od_mm,
  offtake_dn,
  offtake_mm,
  unique_id
)
SELECT
  COALESCE(vendor_code, listing) as name,
  description,
  brand,
  family,
  manufacturer,
  sort_field as sort,
  comments,
  (SELECT id FROM product_types WHERE display = type_field LIMIT 1) as type_id,
  (SELECT id FROM product_categories WHERE display = category LIMIT 1) as category_id,
  (SELECT id FROM product_groups WHERE display = group_field LIMIT 1) as group_id,
  CASE WHEN dn ~ '^\d+$' THEN CAST(dn AS INTEGER) ELSE NULL END as dn_primary,
  NULL as dn_secondary,
  CASE WHEN od ~ '^\d+$' THEN CAST(od AS INTEGER) ELSE NULL END as od_mm,
  CASE WHEN offtake ~ '^\d+$' THEN CAST(offtake AS INTEGER) ELSE NULL END as offtake_dn,
  NULL as offtake_mm,
  unique_id
FROM products_import
WHERE vendor = 'Grange West Flow Control'
  AND unique_id IS NOT NULL
  AND unique_id != ''
ON CONFLICT DO NOTHING;

-- Step 5: Verify import
SELECT
  'gw_products' as table_name,
  COUNT(*) as total_rows,
  SUM(CASE WHEN unique_id IS NOT NULL THEN 1 ELSE 0 END) as with_unique_id
FROM gw_products;

COMMIT;
