-- ============================================================
-- Add 4 missing GW products (not in products CSV export)
-- and link the 5 WA codes that were previously unlinked
-- All 4 are Fitting > Ductile Iron > Tee
-- ============================================================

BEGIN;

-- Insert the 4 missing GW product stubs
WITH
  gw_co  AS (SELECT id FROM companies WHERE company_name = 'Grange West Flow Control'),
  ty     AS (SELECT id FROM product_types WHERE display = 'Fitting'),
  ca     AS (SELECT pc.id FROM product_categories pc
             JOIN product_types pt ON pc.type_id = pt.id
             WHERE pc.display = 'Ductile Iron' AND pt.display = 'Fitting'),
  gr     AS (SELECT pg.id FROM product_groups pg
             JOIN product_categories pc ON pg.category_id = pc.id
             JOIN product_types pt ON pc.type_id = pt.id
             WHERE pg.display = 'Tee' AND pc.display = 'Ductile Iron' AND pt.display = 'Fitting')
INSERT INTO products (
  vendor_id, gw_id, source,
  unique_id, listing, name,
  type_id, category_id, group_id,
  dn_primary, dn_secondary,
  pressure, end_type,
  created_at, updated_at
)
SELECT
  (SELECT id FROM gw_co),
  NULL,
  'csv',
  v.unique_id, v.listing::integer, v.name,
  (SELECT id FROM ty),
  (SELECT id FROM ca),
  (SELECT id FROM gr),
  v.dn_primary::integer,
  v.dn_secondary::integer,
  'PN16', 'SP-SP-FL',
  now(), now()
FROM (VALUES
  ('1760671942842x745378764105711600', '501058', '100x80 FITTING, DI, TEE, SP-SP-FL, PN16',  '100', '80'),
  ('1760673180845x131296554647552000', '501062', '150x100 FITTING, DI, TEE, SP-SP-FL, PN16', '150', '100'),
  ('1760674080142x635290881851916300', '501064', '150x150 FITTING, DI, TEE, SP-SP-FL, PN16', '150', '150'),
  ('1764126534452x710979272336212000', '501147', '150x100 FITTING, DI, TEE, SP-SP-FL, PN16', '150', '100')
) AS v(unique_id, listing, name, dn_primary, dn_secondary);

-- Now link the 5 WA codes using the same uid-matching logic
UPDATE wa_codes wc
SET product_id = p.id
FROM (VALUES
  ('SBW-501058', '1760671942842x745378764105711600'),
  ('SBW-501062', '1760673180845x131296554647552000'),
  ('SBW-501060', '1760673180845x131296554647552000'),
  ('SBW-501064', '1760674080142x635290881851916300'),
  ('WCW-501147', '1764126534452x710979272336212000')
) AS mapping(wa_code, orig_gw_uid)
JOIN products p ON p.unique_id = mapping.orig_gw_uid AND p.gw_id IS NULL
WHERE wc.wa_code = mapping.wa_code;

-- Summary
SELECT 'GW products total' AS status, COUNT(*) AS n FROM products WHERE gw_id IS NULL;
SELECT 'WA codes linked' AS status, COUNT(*) AS n FROM wa_codes WHERE product_id IS NOT NULL;
SELECT 'WA codes still unlinked' AS status, COUNT(*) AS n FROM wa_codes WHERE product_id IS NULL;

COMMIT;
