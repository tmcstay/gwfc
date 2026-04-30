-- Pricing Import from Bubble.io
-- Total rows: 14
-- Generated: 2026-04-28T04:49:36.965Z

BEGIN;

WITH vendors AS (
  SELECT id, company_name FROM companies
  WHERE 'vendor'::company_type = ANY(company_types)
),
water_authorities AS (
  SELECT id, company_name FROM companies
  WHERE 'water_authority'::company_type = ANY(company_types)
),
pricing_data AS (
  SELECT * FROM (VALUES
    ('Derwent Industries', 'South East Water', 'SBW-500751', 111, '', 'SBW-500751'),
    ('Derwent Industries', 'South East Water', 'SBW-500651', 115, '', 'SBW-500651'),
    ('Derwent Industries', 'South East Water', 'SBW-500682', 112, '', 'SBW-500682'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-500039', 180, '', 'WCW-500039'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-500038', 150, '', 'WCW-500038'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-500040', 220, '', 'WCW-500040'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-501042', 120, '', 'WCW-501042'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-500986', 140, '', 'WCW-500986'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-501044', 210, '', 'WCW-501044'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-501046', 260, '', 'WCW-501046'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-501048', 322, '', 'WCW-501048'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-501050', 490, '', 'WCW-501050'),
    ('Derwent Industries', 'Greater Western Water', 'WCW-500653', 130, '', 'WCW-500653'),
    ('Iplex', 'Greater Western Water', 'WCW-500038', 165, '', 'WCW-500038')
  ) AS t(vendor_name, customer_name, wa_code, price, vendor_code, customer_code)
)
INSERT INTO price_table (
  vendor_id, wa_code_id, vendor_code, customer_code, price,
  created_at, updated_at
)
SELECT
  v.id,
  wc.id,
  NULLIF(pd.vendor_code, ''),
  NULLIF(pd.customer_code, ''),
  pd.price,
  now(),
  now()
FROM pricing_data pd
LEFT JOIN vendors v ON v.company_name = pd.vendor_name
LEFT JOIN water_authorities wa ON wa.company_name = pd.customer_name
LEFT JOIN wa_codes wc ON wc.water_authority_id = wa.id AND wc.wa_code = pd.wa_code
WHERE v.id IS NOT NULL AND wc.id IS NOT NULL
ON CONFLICT (vendor_id, wa_code_id) DO UPDATE SET
  vendor_code = EXCLUDED.vendor_code,
  customer_code = EXCLUDED.customer_code,
  price = EXCLUDED.price,
  updated_at = now();

COMMIT;
