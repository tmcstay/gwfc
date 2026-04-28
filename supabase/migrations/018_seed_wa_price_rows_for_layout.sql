BEGIN;

INSERT INTO public.price_table (vendor_id, wa_code_id, vendor_code, price, updated_at)
SELECT
  v.id,
  w.id,
  x.vendor_code,
  x.price,
  now()
FROM (
  VALUES
    ('MAT-00684', 'Derwent Industries', 'VFF100ACC', 180.00),
    ('MAT-00684', 'Daemco', 'RSV010016FLFL', 180.00),
    ('MAT-00695', 'Derwent Industries', 'VFF80ACC', 150.00),
    ('MAT-00695', 'Iplex', 'IPLDN080', 165.00),
    ('MAT-00695', 'Daemco', 'RSV008016FLFL', 165.00),
    ('MAT-00687', 'Derwent Industries', 'VFF150ACC', 220.00),
    ('MAT-00687', 'Daemco', 'RSV015016FLFL', 220.00)
) AS x(wa_code, vendor_name, vendor_code, price)
JOIN public.wa_codes w ON w.wa_code = x.wa_code
JOIN public.companies v ON v.company_name = x.vendor_name
ON CONFLICT (vendor_id, wa_code_id)
DO UPDATE SET
  vendor_code = EXCLUDED.vendor_code,
  price = EXCLUDED.price,
  updated_at = now();

COMMIT;
