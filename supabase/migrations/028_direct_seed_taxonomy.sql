-- Migration 028: Direct seed for product taxonomy into public schema
-- Bypasses staging. Safe to run on any environment (uses ON CONFLICT DO NOTHING).
-- Inserts types, categories and groups, then sets sort_order.

BEGIN;

-- Ensure sort_order columns exist (idempotent)
ALTER TABLE IF EXISTS public.product_types      ADD COLUMN IF NOT EXISTS sort_order integer;
ALTER TABLE IF EXISTS public.product_categories ADD COLUMN IF NOT EXISTS sort_order integer;
ALTER TABLE IF EXISTS public.product_groups      ADD COLUMN IF NOT EXISTS sort_order integer;

-- ============================================================
-- TYPES
-- ============================================================
INSERT INTO public.product_types (display) VALUES
  ('Valve'),
  ('Fitting'),
  ('Pipe'),
  ('Coupling'),
  ('Clamp'),
  ('Brassware'),
  ('Service Connection'),
  ('Pump'),
  ('Streetware')
ON CONFLICT (display) DO NOTHING;

-- ============================================================
-- CATEGORIES (joined to parent type by display name)
-- ============================================================
INSERT INTO public.product_categories (display, type_id)
SELECT c.display, pt.id
FROM public.product_types pt
CROSS JOIN (VALUES
  ('Gate Valve',         'Valve'),
  ('Butterfly Valve',    'Valve'),
  ('Hydrant',            'Valve'),
  ('Swing Check Valve',  'Valve'),
  ('Ball Check Valve',   'Valve'),
  ('Recoil Check Valve', 'Valve'),
  ('Accessories',        'Valve'),
  ('Ductile Iron',       'Fitting'),
  ('PE 100',             'Fitting'),
  ('DWV',                'Fitting'),
  ('Ductile Iron',       'Pipe'),
  ('PE 100',             'Pipe'),
  ('Mild Steel',         'Pipe'),
  ('DWV',                'Pipe'),
  ('Straight',           'Coupling'),
  ('Stepped',            'Coupling'),
  ('Flange Adapter',     'Coupling'),
  ('End Cap',            'Coupling'),
  ('High Pressure',      'Coupling'),
  ('Repair',             'Clamp'),
  ('Flanged',            'Clamp'),
  ('Tapped',             'Clamp'),
  ('Sewer OB',           'Clamp'),
  ('HDPE',               'Clamp'),
  ('Tapping Saddle',     'Clamp')
) AS c(display, type_display) WHERE pt.display = c.type_display
ON CONFLICT (display, type_id) DO NOTHING;

-- ============================================================
-- GROUPS (joined to parent category by display name)
-- Each row is (group_display, category_display)
-- ============================================================
INSERT INTO public.product_groups (display, category_id)
SELECT g.display, pc.id
FROM public.product_categories pc
CROSS JOIN (VALUES
  ('Resilient Seat',  'Gate Valve'),
  ('Metal Seat',      'Gate Valve'),
  ('Resilient Seat',  'Butterfly Valve'),
  ('Metal Seat',      'Butterfly Valve'),
  ('Wafer',           'Butterfly Valve'),
  ('Lugged',          'Butterfly Valve'),
  ('Flanged',         'Butterfly Valve'),
  ('Resilient Seat',  'Hydrant'),
  ('Metal Seat',      'Hydrant'),
  ('Isolation',       'Hydrant'),
  ('SA',              'Hydrant'),
  ('WA',              'Hydrant'),
  ('NT',              'Hydrant'),
  ('NZ Squat',        'Hydrant'),
  ('NZ Tall',         'Hydrant'),
  ('Spring',          'Hydrant'),
  ('Resilient Seat',  'Swing Check Valve'),
  ('Metal Seat',      'Swing Check Valve'),
  ('NBR Ball',        'Ball Check Valve'),
  ('SS Bush',         'Accessories'),
  ('Handwheel',       'Accessories'),
  ('Anchor Legs',     'Accessories'),
  ('Stem Cap',        'Accessories'),
  ('Bend',            'Ductile Iron'),
  ('Tee',             'Ductile Iron'),
  ('Washout Bend',    'Ductile Iron'),
  ('Connector',       'Ductile Iron'),
  ('Hydrant Riser',   'Ductile Iron'),
  ('Socket Cap',      'Ductile Iron'),
  ('Taper',           'Ductile Iron'),
  ('Blank Flange',    'Ductile Iron'),
  ('Seal Coat',       'Ductile Iron'),
  ('Bend',            'PE 100'),
  ('Tee',             'PE 100'),
  ('Washout Bend',    'PE 100'),
  ('Connector',       'PE 100'),
  ('Taper',           'PE 100'),
  ('Blue Stripe',     'PE 100'),
  ('Seal Coat',       'Mild Steel'),
  ('MDPE Coating',    'Mild Steel'),
  ('SWJ',             'DWV'),
  ('Bend',            'DWV'),
  ('Stainless Steel', 'Straight'),
  ('Ductile Iron',    'Straight'),
  ('Restrained',      'Straight'),
  ('Stainless Steel', 'Stepped'),
  ('Ductile Iron',    'Stepped'),
  ('Restrained',      'Stepped'),
  ('Stainless Steel', 'Flange Adapter'),
  ('Ductile Iron',    'Flange Adapter'),
  ('Restrained',      'Flange Adapter'),
  ('Stainless Steel', 'End Cap'),
  ('Ductile Iron',    'End Cap'),
  ('Stainless Steel', 'High Pressure'),
  ('Ductile Iron',    'High Pressure'),
  ('Restrained',      'High Pressure'),
  ('Stainless Steel', 'Repair'),
  ('Ductile Iron',    'Repair'),
  ('Stainless Steel', 'Flanged'),
  ('Ductile Iron',    'Flanged'),
  ('Stainless Steel', 'Tapped'),
  ('Ductile Iron',    'Tapped'),
  ('Stainless Steel', 'Sewer OB'),
  ('Ductile Iron',    'Sewer OB'),
  ('Stainless Steel', 'HDPE'),
  ('Ductile Iron',    'HDPE'),
  ('Stainless Steel', 'Tapping Saddle'),
  ('Ductile Iron',    'Tapping Saddle'),
  ('Gunmetal',        'Tapping Saddle')
) AS g(display, category_display) WHERE pc.display = g.category_display
ON CONFLICT (display, category_id) DO NOTHING;

-- ============================================================
-- SORT ORDER — types
-- ============================================================
WITH map(k, s) AS (VALUES
  ('valve',1),('fitting',2),('coupling',3),('clamp',4),('brassware',5),
  ('service connection',6),('pump',7),('pipe',8),('streetware',9)
)
UPDATE public.product_types t
SET sort_order = m.s
FROM map m
WHERE lower(trim(t.display)) = m.k;

-- ============================================================
-- SORT ORDER — categories
-- ============================================================
WITH map(k, s) AS (VALUES
  ('gate valve',1),('butterfly valve',2),('hydrant',3),('swing check valve',4),
  ('ball check valve',5),('recoil check valve',6),('accessories',7),
  ('ductile iron',8),('pe 100',9),('mild steel',10),('straight',11),
  ('stepped',12),('flange adapter',13),('end cap',14),('high pressure',15),
  ('repair',16),('flanged',17),('tapped',18),('sewer ob',19),('hdpe',20),
  ('tapping saddle',21),('dwv',22)
)
UPDATE public.product_categories c
SET sort_order = m.s
FROM map m
WHERE lower(trim(c.display)) = m.k;

-- ============================================================
-- SORT ORDER — groups
-- ============================================================
WITH map(k, s) AS (VALUES
  ('resilient seat',1),('metal seat',2),('flanged',3),('wafer',4),('lugged',5),
  ('isolation',6),('spring',7),('sa',8),('wa',9),('nt',10),
  ('nz squat',11),('nz tall',12),('ss bush',13),('handwheel',14),('anchor legs',15),
  ('stem cap',16),('nbr ball',17),('tee',18),('bend',19),('washout bend',20),
  ('connector',21),('hydrant riser',22),('socket cap',23),('taper',24),
  ('blank flange',25),('stainless steel',26),('ductile iron',27),('seal coat',28),
  ('mdpe coating',29),('restrained',30),('gunmetal',31),('blue stripe',32),('swj',33)
)
UPDATE public.product_groups g
SET sort_order = m.s
FROM map m
WHERE lower(trim(g.display)) = m.k;

COMMIT;
