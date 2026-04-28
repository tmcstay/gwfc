BEGIN;

-- Ensure authenticated users can read WA codes.
ALTER TABLE public.wa_codes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS wa_codes_read_authenticated ON public.wa_codes;
CREATE POLICY wa_codes_read_authenticated
  ON public.wa_codes
  FOR SELECT
  USING (auth.role() = 'authenticated');

-- Admin/superuser manage policy (safe default for app admin flows).
DROP POLICY IF EXISTS wa_codes_write_admin ON public.wa_codes;
CREATE POLICY wa_codes_write_admin
  ON public.wa_codes
  FOR ALL
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = auth.uid()
        AND p.role::text IN ('admin', 'superuser')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = auth.uid()
        AND p.role::text IN ('admin', 'superuser')
    )
  );

-- Seed a starter set directly into normalized wa_codes.
INSERT INTO public.wa_codes (
  water_authority_id,
  wa_code,
  wa_description,
  type_id,
  category_id,
  group_id,
  is_critical,
  gw_listing,
  created_at,
  updated_at
)
SELECT
  c.id,
  v.wa_code,
  v.wa_description,
  pt.id,
  pc.id,
  pg.id,
  v.is_critical,
  v.gw_listing,
  now(),
  now()
FROM (
  VALUES
    ('South East Water', '60400', '80 FITTING DI BEND FL-FL 90 PN16', 'Fitting', 'Ductile Iron', 'Bend', false, 500751),
    ('South East Water', '68851', '80 GATE VALVE RESILIENT SEAT FL-FL PN16 ACC', 'Valve', 'Gate Valve', 'Resilient Seat', false, 500038),
    ('Greater Western Water', '63785', '100 COUPLING STRAIGHT SS/DI 109-133 SHORT', 'Coupling', 'Straight', 'Stainless Steel', false, 501042),
    ('Greater Western Water', 'MAT-00565', '100 PIPE DWV SWJ SN6 6M', 'Pipe', 'DWV', 'SWJ', false, 501069),
    ('Service Stream', 'A300-0082', '200x150 FITTING DI TEE SP-SP-FL PN16', 'Fitting', 'Ductile Iron', 'Tee', false, 501153)
) AS v(water_authority, wa_code, wa_description, type_display, category_display, group_display, is_critical, gw_listing)
JOIN public.companies c ON c.company_name = v.water_authority
LEFT JOIN public.product_types pt ON pt.display = v.type_display
LEFT JOIN public.product_categories pc
  ON pc.display = v.category_display
  AND (pt.id IS NULL OR pc.type_id = pt.id)
LEFT JOIN public.product_groups pg
  ON pg.display = v.group_display
  AND (pc.id IS NULL OR pg.category_id = pc.id)
ON CONFLICT (water_authority_id, wa_code) DO UPDATE SET
  wa_description = EXCLUDED.wa_description,
  type_id = EXCLUDED.type_id,
  category_id = EXCLUDED.category_id,
  group_id = EXCLUDED.group_id,
  is_critical = EXCLUDED.is_critical,
  gw_listing = EXCLUDED.gw_listing,
  updated_at = now();

-- Seed one alternative code example.
INSERT INTO public.wa_code_alternatives (wa_code_id, alt_code, notes)
SELECT wc.id, 'SAW03000082N', 'Bubble WA Code Alt 1 import'
FROM public.wa_codes wc
JOIN public.companies c ON c.id = wc.water_authority_id
WHERE c.company_name = 'Service Stream'
  AND wc.wa_code = 'A300-0082'
  AND NOT EXISTS (
    SELECT 1
    FROM public.wa_code_alternatives a
    WHERE a.wa_code_id = wc.id
      AND a.alt_code = 'SAW03000082N'
  );

COMMIT;
