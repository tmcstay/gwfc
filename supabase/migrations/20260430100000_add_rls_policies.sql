-- ============================================================
-- RLS policies: products (public GW catalogue) + wa_codes (WA portal)
-- Run NOTIFY at end to refresh PostgREST schema cache
-- ============================================================

BEGIN;

-- ============================================================
-- PRODUCTS
-- ============================================================

ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- Grants needed for PostgREST to expose the table at all
GRANT SELECT ON products TO anon, authenticated;

-- Taxonomy tables also need anon access for the public products page
GRANT SELECT ON product_types    TO anon, authenticated;
GRANT SELECT ON product_categories TO anon, authenticated;
GRANT SELECT ON product_groups   TO anon, authenticated;

-- Policy: anonymous visitors read GW Products (public catalogue)
DROP POLICY IF EXISTS products_anon_gw_read ON products;
CREATE POLICY products_anon_gw_read ON products
  FOR SELECT
  TO anon
  USING (
    gw_id IS NULL
    AND vendor_id = (
      SELECT id FROM companies
      WHERE company_name = 'Grange West Flow Control'
      LIMIT 1
    )
  );

-- Policy: authenticated non-vendors read GW Products (WA users, customers, editors)
DROP POLICY IF EXISTS products_non_vendor_gw_read ON products;
CREATE POLICY products_non_vendor_gw_read ON products
  FOR SELECT
  TO authenticated
  USING (
    gw_id IS NULL
    AND vendor_id = (
      SELECT id FROM companies
      WHERE company_name = 'Grange West Flow Control'
      LIMIT 1
    )
    AND EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role NOT IN ('vendor')
    )
  );

-- Policy: vendors read only their own vendor product rows (never GW Products)
DROP POLICY IF EXISTS products_vendor_own_read ON products;
CREATE POLICY products_vendor_own_read ON products
  FOR SELECT
  TO authenticated
  USING (
    gw_id IS NOT NULL
    AND vendor_id = (
      SELECT company_id FROM profiles WHERE id = auth.uid()
    )
    AND EXISTS (
      SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'vendor'
    )
  );

-- Policy: admin / superuser / editor read all rows
DROP POLICY IF EXISTS products_admin_read ON products;
CREATE POLICY products_admin_read ON products
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin', 'editor')
    )
  );

-- ============================================================
-- WA_CODES
-- ============================================================

ALTER TABLE wa_codes ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON wa_codes TO authenticated;

-- Policy: wa_user reads codes for their own water authority company
DROP POLICY IF EXISTS wa_codes_wa_user_read ON wa_codes;
CREATE POLICY wa_codes_wa_user_read ON wa_codes
  FOR SELECT
  TO authenticated
  USING (
    water_authority_id = (
      SELECT company_id FROM profiles WHERE id = auth.uid()
    )
    AND EXISTS (
      SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'wa_user'
    )
  );

-- Policy: superuser / admin / editor read all wa_codes
DROP POLICY IF EXISTS wa_codes_admin_read ON wa_codes;
CREATE POLICY wa_codes_admin_read ON wa_codes
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin', 'editor')
    )
  );

-- ============================================================
-- Refresh PostgREST schema cache
-- Required when tables are added via SQL migration (not dashboard)
-- ============================================================
NOTIFY pgrst, 'reload schema';

COMMIT;
