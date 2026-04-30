-- ============================================
-- GWFC DATABASE SCHEMA
-- PostgreSQL / Supabase
-- Version: 2.0 Clean
-- ============================================


-- ============================================
-- ENUMS
-- ============================================

CREATE TYPE company_type AS ENUM (
  'vendor',
  'customer',
  'water_authority'
);

CREATE TYPE company_level AS ENUM (
  'head_office',
  'branch'
);

CREATE TYPE application_type AS ENUM (
  'water', 'wastewater', 'sewer',
  'irrigation', 'gas', 'fire', 'oil', 'chemical'
);

CREATE TYPE user_role AS ENUM (
  'superuser',  -- platform owner, full access including billing
  'admin',      -- GWFC staff, full platform access
  'editor',     -- GWFC staff, can edit products but not manage users
  'vendor',     -- vendor company user
  'wa_user',    -- water authority user
  'customer'    -- end user / buyer
);

CREATE TYPE spec_field AS ENUM (
  'angle', 'barrel', 'bolts_nuts',
  'bypass', 'closure', 'coating',
  'condition', 'disc', 'end_type',
  'flange_type', 'flanges', 'gaskets',
  'liner', 'location', 'material', 'offset_type',
  'pressure', 'sale_type', 'seal', 'seat',
  'standard', 'stem', 'top_mount', 'wedge'
);


-- ============================================
-- PROFILES
-- Links Supabase Auth users to companies/roles
-- ============================================

CREATE TABLE profiles (
  id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  company_id      UUID,
  role            user_role NOT NULL DEFAULT 'customer',
  first_name      TEXT,
  last_name       TEXT,
  phone           TEXT,
  is_active       BOOLEAN DEFAULT true
);


-- ============================================
-- COMPANIES
-- ============================================

CREATE TABLE companies (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  company_name    TEXT NOT NULL,
  co_short_name   TEXT,
  company_types   company_type[],
  domain          TEXT,
  email           TEXT,
  phone           TEXT,
  index           INTEGER,
  address_line1   TEXT,
  address_line2   TEXT,
  city            TEXT,
  state           TEXT,
  postcode        TEXT,
  country         TEXT,
  latitude        DECIMAL(9,6),
  longitude       DECIMAL(9,6),
  logo_color_url  TEXT,
  logo_white_url  TEXT
);

ALTER TABLE profiles
  ADD CONSTRAINT profiles_company_fk
  FOREIGN KEY (company_id) REFERENCES companies(id);


-- ============================================
-- COMPANY BRANCHES
-- ============================================

CREATE TABLE company_branches (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  company_id      UUID NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  branch_name     TEXT NOT NULL,
  company_level   company_level NOT NULL DEFAULT 'branch',
  email           TEXT,
  phone           TEXT,
  address_line1   TEXT,
  address_line2   TEXT,
  city            TEXT,
  state           TEXT,
  postcode        TEXT,
  country         TEXT,
  latitude        DECIMAL(9,6),
  longitude       DECIMAL(9,6)
);


-- ============================================
-- PRODUCT TAXONOMY
-- type → category → group
-- ============================================

CREATE TABLE product_types (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display     TEXT NOT NULL UNIQUE
);

CREATE TABLE product_categories (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display     TEXT NOT NULL,
  type_id     UUID NOT NULL REFERENCES product_types(id),
  UNIQUE (display, type_id)
);

CREATE TABLE product_groups (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display     TEXT NOT NULL,
  category_id UUID NOT NULL REFERENCES product_categories(id),
  UNIQUE (display, category_id)
);


-- ============================================
-- SPEC VALUES & APPLICABILITY
-- ============================================

CREATE TABLE spec_values (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  field       spec_field NOT NULL,
  value       TEXT NOT NULL,
  sort_order  INTEGER DEFAULT 0,
  UNIQUE (field, value)
);

CREATE TABLE spec_applicability (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  spec_value_id   UUID NOT NULL REFERENCES spec_values(id) ON DELETE CASCADE,
  type_id         UUID REFERENCES product_types(id),
  category_id     UUID REFERENCES product_categories(id),
  group_id        UUID REFERENCES product_groups(id)
);


-- ============================================
-- WA CODES
-- ============================================

CREATE TABLE wa_codes (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now(),
  water_authority_id  UUID NOT NULL REFERENCES companies(id),
  branch_id           UUID REFERENCES company_branches(id),
  branch_contact_id   UUID REFERENCES auth.users(id),
  wa_code             TEXT NOT NULL,
  wa_description      TEXT,
  type_id             UUID REFERENCES product_types(id),
  category_id         UUID REFERENCES product_categories(id),
  group_id            UUID REFERENCES product_groups(id),
  is_critical         BOOLEAN DEFAULT false,
  gw_product_id       UUID,
  gw_listing          INTEGER,
  UNIQUE (water_authority_id, wa_code)
);


-- ============================================
-- WA CODE ALTERNATIVES
-- ============================================

CREATE TABLE wa_code_alternatives (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at  TIMESTAMPTZ DEFAULT now(),
  wa_code_id  UUID NOT NULL REFERENCES wa_codes(id) ON DELETE CASCADE,
  alt_code    TEXT NOT NULL,
  notes       TEXT
);


-- ============================================
-- WA STOCK AVAILABILITY
-- ============================================

CREATE TABLE wa_stock_availability (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now(),
  wa_code_id          UUID NOT NULL REFERENCES wa_codes(id) ON DELETE CASCADE,
  reported_by_wa_id   UUID NOT NULL REFERENCES companies(id),
  branch_id           UUID REFERENCES company_branches(id),
  is_available        BOOLEAN DEFAULT false,
  quantity            INTEGER,
  UNIQUE (wa_code_id, reported_by_wa_id)
);


-- ============================================
-- WA STOCK VISIBILITY
-- ============================================

CREATE TABLE wa_stock_visibility (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sharing_wa_id       UUID NOT NULL REFERENCES companies(id),
  visible_to_wa_id    UUID NOT NULL REFERENCES companies(id),
  UNIQUE (sharing_wa_id, visible_to_wa_id)
);


-- ============================================
-- GW PRODUCTS (hidden generic product)
-- Admin only — never exposed to vendors
-- ============================================

CREATE TABLE gw_products (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  name            TEXT NOT NULL,
  description     TEXT,
  brand           TEXT,
  family          TEXT,
  manufacturer    TEXT,
  sort            TEXT,
  comments        TEXT,

  -- Classification
  type_id         UUID REFERENCES product_types(id),
  category_id     UUID REFERENCES product_categories(id),
  group_id        UUID REFERENCES product_groups(id),

  -- DN sizing
  dn_primary      INTEGER,
  dn_secondary    INTEGER,

  -- OD sizing
  od_mm           INTEGER,
  od_start        DECIMAL(10,2),
  od_end          DECIMAL(10,2),
  od_start2       DECIMAL(10,2),
  od_end2         DECIMAL(10,2),

  -- Offtake (branch outlet)
  offtake_dn      INTEGER,
  offtake_mm      INTEGER,

  -- Dimensions
  length_mm       DECIMAL(10,2),
  weight_kg       DECIMAL(10,2),
  turns_to_close  DECIMAL(10,2),
  range           TEXT,
  range1_min      DECIMAL(10,2),
  range1_max      DECIMAL(10,2),

  -- Spec values (reference spec_values.value for given field)
  end_type        TEXT,
  pressure        TEXT,
  flange_type     TEXT,
  flanges         TEXT,
  coating         TEXT,
  liner           TEXT,
  seat            TEXT,
  stem            TEXT,
  disc            TEXT,
  wedge           TEXT,
  seal            TEXT,
  closure         TEXT,
  bypass          TEXT,
  barrel          TEXT,
  offset_type     TEXT,
  top_mount       TEXT,
  angle           TEXT,
  condition       TEXT,
  location        TEXT,
  sale_type       TEXT,

  -- WA code link
  wa_code_id      UUID REFERENCES wa_codes(id),
  is_archived     BOOLEAN DEFAULT false
);

ALTER TABLE wa_codes
  ADD CONSTRAINT wa_codes_gw_product_fk
  FOREIGN KEY (gw_product_id) REFERENCES gw_products(id);


-- ============================================
-- PRODUCT APPLICATIONS
-- ============================================

CREATE TABLE product_applications (
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  application     application_type NOT NULL,
  PRIMARY KEY (gw_product_id, application)
);


-- ============================================
-- PRODUCT FILES
-- ============================================

CREATE TABLE product_files (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  storage_url     TEXT NOT NULL,
  file_name       TEXT,
  file_type       TEXT
);


-- ============================================
-- PRODUCT IMAGES
-- ============================================

CREATE TABLE product_images (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  storage_url     TEXT NOT NULL,
  sort_order      INTEGER DEFAULT 0
);


-- ============================================
-- PRODUCT APPROVALS
-- ============================================

CREATE TABLE product_approvals (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  approval_name   TEXT NOT NULL
);


-- ============================================
-- PRODUCT STANDARDS
-- ============================================

CREATE TABLE product_standards (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  standard        TEXT NOT NULL
);


-- ============================================
-- VENDOR PRODUCTS
-- RLS: vendors see only their own rows
-- ============================================

CREATE TABLE vendor_products (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now(),
  gw_product_id       UUID NOT NULL REFERENCES gw_products(id),
  vendor_id           UUID NOT NULL REFERENCES companies(id),
  contact_user_id     UUID REFERENCES auth.users(id),
  vendor_code         TEXT,
  listing             INTEGER,
  sale_price_per_unit DECIMAL(10,2),
  sale_qty            INTEGER,
  sale_type           TEXT,
  moq                 INTEGER,
  qty_split           BOOLEAN DEFAULT false,
  hide_vendor         BOOLEAN DEFAULT true,
  clearance           BOOLEAN DEFAULT false,
  bolts_qty           INTEGER,
  bolts_nuts          TEXT,
  country_of_origin   TEXT,
  comments            TEXT,
  UNIQUE (vendor_id, gw_product_id)
);


-- ============================================
-- VENDOR PRODUCT MATERIALS
-- ============================================

CREATE TABLE vendor_product_materials (
  vendor_product_id   UUID NOT NULL REFERENCES vendor_products(id) ON DELETE CASCADE,
  material            TEXT NOT NULL,
  PRIMARY KEY (vendor_product_id, material)
);


-- ============================================
-- VENDOR DISTRIBUTOR RELATIONSHIPS
-- ============================================

CREATE TABLE vendor_distributors (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  vendor_product_id   UUID NOT NULL REFERENCES vendor_products(id) ON DELETE CASCADE,
  distributor_id      UUID NOT NULL REFERENCES companies(id),
  is_approved         BOOLEAN DEFAULT false,
  is_sub_distributor  BOOLEAN DEFAULT false
);


-- ============================================
-- PRICE TABLE
-- ============================================

CREATE TABLE price_table (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  vendor_id       UUID NOT NULL REFERENCES companies(id),
  customer_id     UUID REFERENCES companies(id),
  wa_code_id      UUID NOT NULL REFERENCES wa_codes(id),
  vendor_code     TEXT,
  customer_code   TEXT,
  price           DECIMAL(10,2) NOT NULL,
  UNIQUE (vendor_id, wa_code_id)
);


-- ============================================
-- ROW LEVEL SECURITY
-- ============================================

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY profiles_own ON profiles
  USING (id = auth.uid());

ALTER TABLE gw_products ENABLE ROW LEVEL SECURITY;
CREATE POLICY gw_products_admin_only ON gw_products
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin', 'editor')
    )
  );

ALTER TABLE vendor_products ENABLE ROW LEVEL SECURITY;
CREATE POLICY vendor_own_products ON vendor_products
  USING (
    vendor_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin', 'editor')
    )
  );

ALTER TABLE price_table ENABLE ROW LEVEL SECURITY;
CREATE POLICY vendor_own_prices ON price_table
  USING (
    vendor_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin')
    )
  );

ALTER TABLE wa_stock_availability ENABLE ROW LEVEL SECURITY;
CREATE POLICY wa_stock_policy ON wa_stock_availability
  USING (
    reported_by_wa_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM wa_stock_visibility wsv
      WHERE wsv.sharing_wa_id = reported_by_wa_id
      AND wsv.visible_to_wa_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    )
    OR EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid()
      AND role IN ('superuser', 'admin')
    )
  );


-- ============================================
-- SEED: Product taxonomy
-- 9 types, 25 categories, 66 groups
-- ============================================

INSERT INTO product_types (display) VALUES
  ('Valve'), ('Fitting'), ('Pipe'),
  ('Coupling'), ('Clamp'), ('Brassware'),
  ('Service Connection'), ('Pump'), ('Streetware');

INSERT INTO product_categories (display, type_id)
SELECT c.display, pt.id FROM product_types pt
CROSS JOIN (VALUES
  ('Gate Valve',        'Valve'),
  ('Butterfly Valve',   'Valve'),
  ('Hydrant',           'Valve'),
  ('Swing Check Valve', 'Valve'),
  ('Ball Check Valve',  'Valve'),
  ('Recoil Check Valve','Valve'),
  ('Accessories',       'Valve'),
  ('Ductile Iron',      'Fitting'),
  ('Ductile Iron',      'Pipe'),
  ('PE 100',            'Fitting'),
  ('PE 100',            'Pipe'),
  ('Mild Steel',        'Pipe'),
  ('DWV',               'Pipe'),
  ('DWV',               'Fitting'),
  ('Straight',          'Coupling'),
  ('Stepped',           'Coupling'),
  ('Flange Adapter',    'Coupling'),
  ('End Cap',           'Coupling'),
  ('High Pressure',     'Coupling'),
  ('Repair',            'Clamp'),
  ('Flanged',           'Clamp'),
  ('Tapped',            'Clamp'),
  ('Sewer OB',          'Clamp'),
  ('HDPE',              'Clamp'),
  ('Tapping Saddle',    'Clamp')
) AS c(display, type) WHERE pt.display = c.type;

INSERT INTO product_groups (display, category_id)
SELECT g.display, pc.id FROM product_categories pc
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
) AS g(display, category) WHERE pc.display = g.category;


-- ============================================
-- SEED: Spec values
-- ============================================

INSERT INTO spec_values (field, value, sort_order) VALUES
  ('angle', '5 deg.',       1),
  ('angle', '6 deg.',       2),
  ('angle', '11.25 deg.',   3),
  ('angle', '15 deg.',      4),
  ('angle', '22.5 deg.',    5),
  ('angle', '30 deg.',      6),
  ('angle', '45 deg.',      7),
  ('angle', '60 deg.',      8),
  ('angle', '80 deg.',      9),
  ('angle', '88 deg.',      10),
  ('angle', '90 deg.',      11),
  ('barrel', 'SS316',       1),
  ('barrel', 'DI',          2),
  ('bolts_nuts', 'SS316 M16', 1),
  ('bolts_nuts', 'SS316 M12', 2),
  ('bolts_nuts', 'GAL M16',   3),
  ('bolts_nuts', 'GAL M12',   4),
  ('bypass', 'DN080',       1),
  ('bypass', 'DN100',       2),
  ('bypass', 'DN150',       3),
  ('bypass', 'DN200',       4),
  ('closure', 'CC',         1),
  ('closure', 'ACC',        2),
  ('coating', 'EPOXY AS4158',        1),
  ('coating', 'DIN30677-2',          2),
  ('coating', 'ZN/AL - Zinc Alloy',  3),
  ('disc', 'DI',            1),
  ('disc', 'EPDM',          2),
  ('disc', 'SS316',         3),
  ('end_type', 'FL-FL',     1),
  ('end_type', 'FL-SC',     2),
  ('end_type', 'FL-SP',     3),
  ('end_type', 'SC-SC',     4),
  ('end_type', 'SP-SP',     5),
  ('end_type', 'SP-SC',     6),
  ('end_type', 'SP-SC RRJ', 7),
  ('end_type', 'PE GRIP',   8),
  ('end_type', 'PE TAIL',   9),
  ('end_type', 'PE-PE',     10),
  ('end_type', 'FL-FL-FL',  11),
  ('end_type', 'SC-SC-FL',  12),
  ('end_type', 'SC-SC-SC',  13),
  ('end_type', 'SP-SP-FL',  14),
  ('end_type', 'F&F',       15),
  ('end_type', 'M&F',       16),
  ('flange_type', 'AS4087 B5',   1),
  ('flange_type', 'AS4087 B6',   2),
  ('flange_type', 'AS2129 D/E',  3),
  ('flange_type', 'AS2129 E',    4),
  ('flange_type', 'AS2129 F',    5),
  ('flange_type', 'AS2129 H',    6),
  ('flange_type', 'PN16',        7),
  ('flange_type', 'SDR11 PE100', 8),
  ('flange_type', 'ANSI 150',    9),
  ('flange_type', 'SERIES 13',   10),
  ('flanges', 'SS316',      1),
  ('flanges', 'DI',         2),
  ('gaskets', 'EPDM',       1),
  ('gaskets', 'NBR',        2),
  ('material', 'DI',        1),
  ('material', 'SS 316',    2),
  ('material', 'SS 304',    3),
  ('material', 'Gunmetal',  4),
  ('material', 'PE',        5),
  ('offset_type', 'Concentric',    1),
  ('offset_type', 'Single Offset', 2),
  ('offset_type', 'Double Offset', 3),
  ('offset_type', 'Triple Offset', 4),
  ('pressure', 'PN10',              1),
  ('pressure', 'PN14',              2),
  ('pressure', 'PN16',              3),
  ('pressure', 'PN20',              4),
  ('pressure', 'PN21',              5),
  ('pressure', 'PN25',              6),
  ('pressure', 'PN35',              7),
  ('pressure', 'SDR7.4 - PN25',    8),
  ('pressure', 'SDR9 - PN20',      9),
  ('pressure', 'SDR11 - PN16',     10),
  ('pressure', 'SDR13.6 - PN12.5', 11),
  ('pressure', 'SDR17 - PN10',     12),
  ('pressure', 'SDR21 - PN8',      13),
  ('pressure', 'SDR26 - PN6.3',    14),
  ('pressure', 'SDR41 - PN4',      15),
  ('pressure', 'SN4',              16),
  ('pressure', 'SN6',              17),
  ('pressure', 'SN8',              18),
  ('pressure', 'SN10',             19),
  ('seat',     'SS4401',           1),
  ('standard', 'None',             1),
  ('standard', 'AS2638.2',         2),
  ('standard', 'AS2638.1',         3),
  ('standard', 'AS2280',           4),
  ('standard', 'AS4130',           5),
  ('standard', 'AS4794',           6),
  ('standard', 'AS4795.2',         7),
  ('standard', 'BS750',            8),
  ('standard', 'WSAA',             9),
  ('standard', 'Watermark',        10),
  ('standard', 'EN558-2 Ser. 13',  11),
  ('standard', 'EN558-2 Ser. 48',  12),
  ('stem',     'SS316',            1),
  ('stem',     'DUPLEX',           2),
  ('top_mount', 'CAP',             1),
  ('top_mount', 'HANDWHEEL',       2),
  ('top_mount', 'BARE SHAFT',      3),
  ('top_mount', 'ISO MOUNT',       4),
  ('top_mount', 'ISO F10',         5),
  ('top_mount', 'ISO F10/F14',     6),
  ('top_mount', 'ISO F14',         7),
  ('top_mount', 'ISO F14/F16',     8),
  ('top_mount', 'ISO F16',         9),
  ('top_mount', 'ISO F25',         10),
  ('top_mount', 'OS&Y',            11),
  ('top_mount', 'GEARBOX',         12),
  ('top_mount', 'GEARBOX IP68',    13),
  ('top_mount', 'LEVER',           14),
  ('top_mount', 'LEVER & WEIGHT',  15),
  ('top_mount', 'FREE ACTING',     16),
  ('top_mount', 'CLOSED BUSH',     17),
  ('top_mount', 'ACTUATOR FLANGE', 18),
  ('wedge', 'EPDM',                1),
  ('wedge', 'DI',                  2);


-- ============================================
-- SEED: Spec applicability rules
-- ============================================

-- Angle → Fitting > any category > Bend only
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'angle'
  AND pt.display = 'Fitting'
  AND pg.display = 'Bend'
  AND pc.id = pg.category_id
  AND pt.id = pc.type_id;

-- Bypass → Valve > Gate Valve > Resilient Seat / Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'bypass'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat')
  AND pc.type_id = pt.id
  AND pg.category_id = pc.id;

-- Closure → Valve > Gate Valve > Resilient Seat / Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'closure'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat')
  AND pc.type_id = pt.id
  AND pg.category_id = pc.id;

-- Disc → Valve > Butterfly Valve > Resilient Seat / Metal Seat / Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'disc'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged')
  AND pc.type_id = pt.id
  AND pg.category_id = pc.id;

-- Seat → Valve > Butterfly Valve > Resilient Seat / Metal Seat / Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'seat'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged')
  AND pc.type_id = pt.id
  AND pg.category_id = pc.id;

-- Stem → Valve > Butterfly Valve > Resilient Seat / Metal Seat / Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'stem'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged')
  AND pc.type_id = pt.id
  AND pg.category_id = pc.id;

-- End Type: FL-FL, FL-SC, SC-SC, SP-SP, SP-SC, PE GRIP
-- → Valve > Gate Valve > Resilient Seat / Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-FL','FL-SC','SC-SC','SP-SP','SP-SC','PE GRIP')
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type → Fitting > Ductile Iron > Bend / Tee
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-FL','FL-SC','SC-SC','SP-SP','SP-SC','PE GRIP')
  AND pt.display = 'Fitting'
  AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Bend','Tee')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type FL-SC, FL-SP → Fitting > Ductile Iron > Washout Bend / Connector / Taper
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-SC','FL-SP')
  AND pt.display = 'Fitting'
  AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Washout Bend','Connector','Taper')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type SP-SC RRJ → Pipe > Ductile Iron / Mild Steel > Seal Coat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type' AND sv.value = 'SP-SC RRJ'
  AND pt.display = 'Pipe'
  AND pc.display IN ('Ductile Iron','Mild Steel')
  AND pg.display = 'Seal Coat'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type PE TAIL → Valve > Gate Valve > Resilient Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type' AND sv.value = 'PE TAIL'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display = 'Resilient Seat'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type FL-FL-FL, SP-SP-FL → Fitting > Ductile Iron / PE 100 > Tee
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-FL-FL','SP-SP-FL')
  AND pt.display = 'Fitting'
  AND pc.display IN ('Ductile Iron','PE 100')
  AND pg.display = 'Tee'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- End Type F&F, M&F → Fitting / Pipe > DWV > Bend
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('F&F','M&F')
  AND pt.display IN ('Fitting','Pipe')
  AND pc.display = 'DWV'
  AND pg.display = 'Bend'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Top Mount: most values → Valve > Gate/Butterfly/Swing Check > Resilient/Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount'
  AND sv.value IN (
    'CAP','HANDWHEEL','BARE SHAFT','ISO MOUNT',
    'ISO F10','ISO F10/F14','ISO F14','ISO F14/F16',
    'ISO F16','GEARBOX','GEARBOX IP68','ACTUATOR FLANGE'
  )
  AND pt.display = 'Valve'
  AND pc.display IN ('Gate Valve','Butterfly Valve','Swing Check Valve')
  AND pg.display IN ('Resilient Seat','Metal Seat')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Top Mount: GEARBOX, GEARBOX IP68, ACTUATOR FLANGE also → Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount'
  AND sv.value IN ('GEARBOX','GEARBOX IP68','ACTUATOR FLANGE')
  AND pt.display = 'Valve'
  AND pc.display IN ('Gate Valve','Butterfly Valve','Swing Check Valve')
  AND pg.display = 'Flanged'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Top Mount: OS&Y → Gate Valve only
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount' AND sv.value = 'OS&Y'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Top Mount: LEVER, LEVER & WEIGHT, FREE ACTING, CLOSED BUSH → Swing Check Valve
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount'
  AND sv.value IN ('LEVER','LEVER & WEIGHT','FREE ACTING','CLOSED BUSH')
  AND pt.display = 'Valve'
  AND pc.display = 'Swing Check Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat','Flanged')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: AS2638.2 → Gate Valve > Resilient Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2638.2'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display = 'Resilient Seat'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: AS2638.1 → Gate Valve > Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2638.1'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display = 'Metal Seat'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: AS2280 → Fitting > Ductile Iron > Bend / Tee
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2280'
  AND pt.display = 'Fitting' AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Bend','Tee')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: AS4794 → Swing Check Valve > Resilient Seat / Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS4794'
  AND pt.display = 'Valve' AND pc.display = 'Swing Check Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: AS4795.2, EN558-2 Ser. 13 → Butterfly Valve > Resilient/Metal/Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard'
  AND sv.value IN ('AS4795.2','EN558-2 Ser. 13')
  AND pt.display = 'Valve' AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat','Flanged')
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: BS750 → Hydrant > NT
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'BS750'
  AND pt.display = 'Valve' AND pc.display = 'Hydrant'
  AND pg.display = 'NT'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;

-- Standard: EN558-2 Ser. 48 → Swing Check Valve (all groups)
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'EN558-2 Ser. 48'
  AND pt.display = 'Valve' AND pc.display = 'Swing Check Valve'
  AND pc.type_id = pt.id AND pg.category_id = pc.id;