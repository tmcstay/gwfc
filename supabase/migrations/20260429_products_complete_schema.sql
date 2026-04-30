-- ============================================================
-- PRODUCTS TABLE — Unified schema from Bubble.io PRODUCT type
-- GW Products: gw_id = NULL (originals from Grange West)
-- Vendor Products: gw_id = UUID of the GW product they copied
-- ============================================================

BEGIN;

CREATE TABLE products (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at            TIMESTAMPTZ DEFAULT now(),
  updated_at            TIMESTAMPTZ DEFAULT now(),

  -- -------------------------------------------------------
  -- Ownership & linkage
  -- -------------------------------------------------------
  vendor_id             UUID NOT NULL REFERENCES companies(id),
  gw_id                 UUID REFERENCES products(id),   -- NULL = this IS the GW original
  source                TEXT NOT NULL DEFAULT 'csv',    -- 'csv' | 'supabase'

  -- -------------------------------------------------------
  -- Bubble internal / migration tracking
  -- -------------------------------------------------------
  unique_id             TEXT,          -- Bubble unique id
  slug                  TEXT,          -- Bubble slug
  zz_orig_uid           TEXT,          -- zzOrig-UID (original Bubble UUID of GW product)
  zz_orig_listing       INTEGER,       -- zzOrig-Listing
  zz_orig_vendor_code   TEXT,          -- zzOrig-Vendor-Code
  zz_gw_code            TEXT,          -- zz-GWCode
  zz_clearance          BOOLEAN,       -- zzClearance
  zz_distrib_appr       TEXT,          -- zzDistrib_Appr
  zz_distrib_sub        TEXT,          -- zzDistrib_Sub
  zz_id_cat             TEXT,          -- zzID-cat
  zz_id_grp             TEXT,          -- zzID-grp
  zz_id_key             TEXT,          -- zzID-key
  zz_id_ty              TEXT,          -- zzID-ty
  is_archived           BOOLEAN DEFAULT false,  -- zz-archive

  -- -------------------------------------------------------
  -- Classification (taxonomy — FK to taxonomy tables)
  -- -------------------------------------------------------
  type_id               UUID REFERENCES product_types(id),
  category_id           UUID REFERENCES product_categories(id),
  group_id              UUID REFERENCES product_groups(id),

  -- -------------------------------------------------------
  -- Product identification
  -- -------------------------------------------------------
  vendor_code           TEXT,
  listing               INTEGER,
  name                  TEXT,
  description           TEXT,
  brand                 TEXT,
  family                TEXT,
  manufacturer          TEXT,
  sort                  TEXT,

  -- -------------------------------------------------------
  -- Sizing — DN (option set in Bubble, stored as text)
  -- -------------------------------------------------------
  dn_primary            INTEGER,       -- e.g. 100
  dn_secondary          INTEGER,       -- e.g. 150 for compound fittings

  -- -------------------------------------------------------
  -- Sizing — OD (option set in Bubble, stored as decimal)
  -- -------------------------------------------------------
  od_mm                 INTEGER,
  od_start              DECIMAL(10,2),
  od_end                DECIMAL(10,2),
  od_start2             DECIMAL(10,2),
  od_end2               DECIMAL(10,2),

  -- -------------------------------------------------------
  -- Offtake / branch outlet
  -- -------------------------------------------------------
  offtake_dn            INTEGER,
  offtake_mm            INTEGER,

  -- -------------------------------------------------------
  -- Dimensions
  -- -------------------------------------------------------
  length_mm             DECIMAL(10,2),
  weight_kg             DECIMAL(10,2),
  turns_to_close        DECIMAL(10,2),

  -- -------------------------------------------------------
  -- Range (Bubble: RANGE = text, RANGE1 = numeric range)
  -- -------------------------------------------------------
  range_text            TEXT,
  range1_min            DECIMAL(10,2),
  range1_max            DECIMAL(10,2),

  -- -------------------------------------------------------
  -- Spec fields — single value option sets
  -- -------------------------------------------------------
  angle                 TEXT,
  barrel                TEXT,
  bypass                TEXT,
  closure               TEXT,
  coating               TEXT,
  condition             TEXT,
  disc                  TEXT,
  end_type              TEXT,
  flange_type           TEXT,
  flanges               TEXT,
  gaskets               TEXT,
  liner                 TEXT,
  location              TEXT,
  offset_type           TEXT,
  offtake               TEXT,
  pressure              TEXT,
  sale_type             TEXT,
  seal                  TEXT,
  seat                  TEXT,
  stem                  TEXT,
  top_mount             TEXT,
  wedge                 TEXT,

  -- -------------------------------------------------------
  -- Spec fields — multi-value (Bubble: List of X)
  -- -------------------------------------------------------
  material              TEXT[],        -- List of Materials
  standard              TEXT[],        -- List of Standards
  approvals             TEXT[],        -- List of Approvals
  application           TEXT[],        -- List of Applications (water, gas, etc.)

  -- -------------------------------------------------------
  -- Bolts
  -- -------------------------------------------------------
  bolts_qty             INTEGER,       -- option set 1-11
  bolts_nuts            TEXT,

  -- -------------------------------------------------------
  -- Pricing & sales
  -- -------------------------------------------------------
  sale_price_per_unit   DECIMAL(10,2),
  sale_qty              INTEGER,
  moq                   INTEGER,
  qty_split             BOOLEAN DEFAULT false,
  hide_vendor           BOOLEAN DEFAULT true,
  clearance             BOOLEAN DEFAULT false,

  -- -------------------------------------------------------
  -- Sourcing
  -- -------------------------------------------------------
  country_of_origin     TEXT,
  contact_user_id       UUID REFERENCES auth.users(id),

  -- -------------------------------------------------------
  -- WA linkage (Bubble: zzWA_Customer_Code, zzWA_Vendor_Code)
  -- -------------------------------------------------------
  wa_customer_codes     TEXT[],
  wa_vendor_codes       TEXT[],

  -- -------------------------------------------------------
  -- Files / Images (stored as Supabase Storage URLs)
  -- -------------------------------------------------------
  file_urls             TEXT[],
  image_urls            TEXT[],

  -- -------------------------------------------------------
  -- Comments / notes
  -- -------------------------------------------------------
  comments              TEXT,

  -- -------------------------------------------------------
  -- Constraints
  -- -------------------------------------------------------
  UNIQUE (vendor_id, gw_id, vendor_code),
  CHECK (gw_id != id)
);

-- -------------------------------------------------------
-- Migrate GW Products from gw_products table
-- -------------------------------------------------------
INSERT INTO products (
  id, vendor_id, gw_id, source, unique_id,
  name, description, brand, family, manufacturer, sort,
  type_id, category_id, group_id,
  dn_primary, dn_secondary,
  od_mm, od_start, od_end, od_start2, od_end2,
  offtake_dn, offtake_mm,
  length_mm, weight_kg, turns_to_close,
  range_text, range1_min, range1_max,
  angle, barrel, bypass, closure, coating, condition, disc, end_type,
  flange_type, flanges, liner, location, offset_type,
  pressure, seal, seat, stem, top_mount, wedge,
  sale_type, comments, is_archived,
  created_at, updated_at
)
SELECT
  gw.id,
  c.id,
  NULL,   -- GW products have no gw_id
  'csv',
  gw.unique_id,
  gw.name, gw.description, gw.brand, gw.family, gw.manufacturer, gw.sort,
  gw.type_id, gw.category_id, gw.group_id,
  gw.dn_primary, gw.dn_secondary,
  gw.od_mm, gw.od_start, gw.od_end, gw.od_start2, gw.od_end2,
  gw.offtake_dn, gw.offtake_mm,
  gw.length_mm, gw.weight_kg, gw.turns_to_close,
  gw.range, gw.range1_min, gw.range1_max,
  gw.angle, gw.barrel, gw.bypass, gw.closure, gw.coating, gw.condition, gw.disc, gw.end_type,
  gw.flange_type, gw.flanges, gw.liner, gw.location, gw.offset_type,
  gw.pressure, gw.seal, gw.seat, gw.stem, gw.top_mount, gw.wedge,
  gw.sale_type, gw.comments, gw.is_archived,
  gw.created_at, gw.updated_at
FROM gw_products gw
JOIN companies c ON c.company_name = 'Grange West Flow Control';

-- -------------------------------------------------------
-- Migrate Vendor Products from vendor_products table
-- -------------------------------------------------------
INSERT INTO products (
  id, vendor_id, gw_id, source, contact_user_id,
  vendor_code, listing,
  sale_price_per_unit, sale_qty, sale_type, moq, qty_split,
  hide_vendor, clearance,
  bolts_qty, bolts_nuts,
  country_of_origin, comments,
  created_at, updated_at
)
SELECT
  vp.id,
  vp.vendor_id,
  vp.gw_product_id,
  'csv',
  vp.contact_user_id,
  vp.vendor_code, vp.listing,
  vp.sale_price_per_unit, vp.sale_qty, vp.sale_type, vp.moq, vp.qty_split,
  vp.hide_vendor, vp.clearance,
  vp.bolts_qty, vp.bolts_nuts,
  vp.country_of_origin, vp.comments,
  vp.created_at, vp.updated_at
FROM vendor_products vp;

-- -------------------------------------------------------
-- Update wa_codes to link to products by UUID
-- -------------------------------------------------------
ALTER TABLE wa_codes DROP CONSTRAINT IF EXISTS wa_codes_gw_product_fk;
ALTER TABLE wa_codes ADD COLUMN IF NOT EXISTS product_id UUID REFERENCES products(id);

UPDATE wa_codes wc
SET product_id = p.id
FROM products p
WHERE p.gw_id IS NULL
  AND p.listing = wc.gw_listing;

-- -------------------------------------------------------
-- RLS & grants
-- -------------------------------------------------------
ALTER TABLE products ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON products TO authenticated;
CREATE POLICY products_select ON products
  FOR SELECT USING (auth.uid() IS NOT NULL);

-- -------------------------------------------------------
-- Summary
-- -------------------------------------------------------
SELECT '=== PRODUCTS TABLE MIGRATION ===' as status;
SELECT COUNT(*) as total_products FROM products;
SELECT COUNT(*) as gw_originals FROM products WHERE gw_id IS NULL;
SELECT COUNT(*) as vendor_copies FROM products WHERE gw_id IS NOT NULL;
SELECT COUNT(*) as wa_codes_linked FROM wa_codes WHERE product_id IS NOT NULL;

COMMIT;
