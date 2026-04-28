-- ============================================
-- GWFC DATABASE RESET + MIGRATIONS
-- ============================================
-- This script:
-- 1. Drops all existing tables, types, and functions in public schema
-- 2. Applies all 30 migrations in order
--
-- WARNING: All data in public schema will be deleted
-- Run this in Supabase SQL Editor to initialize a fresh database
-- ============================================

-- Step 1: Drop all existing objects in public schema (cleanup)
DO $$
DECLARE
    r RECORD;
BEGIN
    -- Drop all tables (cascade will handle dependencies)
    FOR r IN (SELECT tablename FROM pg_tables WHERE schemaname = 'public') LOOP
        EXECUTE 'DROP TABLE IF EXISTS ' || quote_ident(r.tablename) || ' CASCADE';
    END LOOP;

    -- Drop all types (enums)
    FOR r IN (SELECT typname FROM pg_type WHERE typnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'public') AND typtype = 'e') LOOP
        EXECUTE 'DROP TYPE IF EXISTS ' || quote_ident(r.typname) || ' CASCADE';
    END LOOP;

    -- Drop all functions
    FOR r IN (SELECT p.proname, pg_catalog.pg_get_function_arguments(p.oid) as args FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') LOOP
        EXECUTE 'DROP FUNCTION IF EXISTS ' || quote_ident(r.proname) || '(' || r.args || ') CASCADE';
    END LOOP;
END $$;

COMMIT;

-- ============================================
-- MIGRATIONS START HERE
-- ============================================
-- ============================================
-- Migration: 001_initial_schema.sql
-- ============================================
-- ============================================
-- GWFC DATABASE SCHEMA
-- PostgreSQL / Supabase
-- Copy entire contents of this file into:
-- supabase/migrations/001_initial_schema.sql
-- ============================================


-- ============================================
-- ENUMS
-- Only used for truly fixed, code-level values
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
  'admin',      -- GWFC platform admin
  'vendor',     -- vendor company user
  'customer',   -- customer company user
  'wa_user'     -- water authority user
);

CREATE TYPE spec_field AS ENUM (
  'angle', 'barrel', 'bolts_nuts',
  'bypass', 'closure', 'coating',
  'condition', 'disc', 'end_type',
  'flange_type', 'flanges', 'gaskets',
  'liner', 'location', 'material', 'offset',
  'pressure', 'sale_type', 'seal', 'seat',
  'standard', 'stem', 'top_mount', 'wedge'
);


-- ============================================
-- PROFILES
-- Links Supabase Auth users to companies/roles
-- Required by all RLS policies
-- ============================================

CREATE TABLE profiles (
  id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  company_id      UUID,               -- FK added after companies table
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
  sort_index      INTEGER,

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
-- Three-level hierarchy: type â†’ category â†’ group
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
-- PRODUCT SPEC LOOKUP TABLES
-- spec_values: all valid values for every spec
-- spec_applicability: which values apply to
-- which type/category/group combinations
-- Add new values via admin UI at any time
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

  -- WA's own classification (FK to taxonomy)
  type_id             UUID REFERENCES product_types(id),
  category_id         UUID REFERENCES product_categories(id),
  group_id            UUID REFERENCES product_groups(id),

  is_critical         BOOLEAN DEFAULT false,
  gw_product_id       UUID,           -- FK added after gw_products
  gw_listing          INTEGER,

  UNIQUE (water_authority_id, wa_code)
);


-- ============================================
-- WA CODE ALTERNATIVES
-- Unlimited alternative codes per WA code
-- ============================================

CREATE TABLE wa_code_alternatives (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  wa_code_id      UUID NOT NULL REFERENCES wa_codes(id) ON DELETE CASCADE,
  alt_code        TEXT NOT NULL,
  notes           TEXT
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
-- Controls which WAs can see each other's stock
-- ============================================

CREATE TABLE wa_stock_visibility (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sharing_wa_id       UUID NOT NULL REFERENCES companies(id),
  visible_to_wa_id    UUID NOT NULL REFERENCES companies(id),
  UNIQUE (sharing_wa_id, visible_to_wa_id)
);


-- ============================================
-- GW PRODUCTS  (hidden generic product)
-- Created by GWFC admin only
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

  -- Classification (FK to taxonomy)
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

-- Add deferred FK from wa_codes back to gw_products
ALTER TABLE wa_codes
  ADD CONSTRAINT wa_codes_gw_product_fk
  FOREIGN KEY (gw_product_id) REFERENCES gw_products(id);


-- ============================================
-- PRODUCT APPLICATIONS  (many-to-many)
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
-- PRODUCT APPROVALS  (replaces List of Approvals)
-- ============================================

CREATE TABLE product_approvals (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  approval_name   TEXT NOT NULL
);


-- ============================================
-- PRODUCT STANDARDS  (replaces List of Standards)
-- ============================================

CREATE TABLE product_standards (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gw_product_id   UUID NOT NULL REFERENCES gw_products(id) ON DELETE CASCADE,
  standard        TEXT NOT NULL     -- references spec_values(field='standard')
);


-- ============================================
-- VENDOR PRODUCTS
-- Vendor maps their product to a GW product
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
-- VENDOR PRODUCT MATERIALS  (replaces List of Materials)
-- ============================================

CREATE TABLE vendor_product_materials (
  vendor_product_id   UUID NOT NULL REFERENCES vendor_products(id) ON DELETE CASCADE,
  material            TEXT NOT NULL,  -- references spec_values(field='material')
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
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now(),

  vendor_id           UUID NOT NULL REFERENCES companies(id),
  customer_id         UUID REFERENCES companies(id),
  wa_code_id          UUID NOT NULL REFERENCES wa_codes(id),
  vendor_code         TEXT,
  customer_code       TEXT,
  price               DECIMAL(10,2) NOT NULL,

  UNIQUE (vendor_id, wa_code_id)
);


-- ============================================
-- ROW LEVEL SECURITY
-- ============================================

-- Profiles: users see only their own profile
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY profiles_own ON profiles
  USING (id = auth.uid());

-- GW Products: admin only
ALTER TABLE gw_products ENABLE ROW LEVEL SECURITY;
CREATE POLICY gw_products_admin_only ON gw_products
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- Vendor products: vendors see only their own
ALTER TABLE vendor_products ENABLE ROW LEVEL SECURITY;
CREATE POLICY vendor_own_products ON vendor_products
  USING (
    vendor_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
  );

-- Price table: vendors see only their own rows
ALTER TABLE price_table ENABLE ROW LEVEL SECURITY;
CREATE POLICY vendor_own_prices ON price_table
  USING (
    vendor_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
  );

-- WA stock: WAs see only their own + permitted others
ALTER TABLE wa_stock_availability ENABLE ROW LEVEL SECURITY;
CREATE POLICY wa_stock_own ON wa_stock_availability
  USING (
    reported_by_wa_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM wa_stock_visibility wsv
      WHERE wsv.sharing_wa_id = reported_by_wa_id
        AND wsv.visible_to_wa_id = (SELECT company_id FROM profiles WHERE id = auth.uid())
    )
  );


-- ============================================
-- SEED: Product taxonomy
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
  ('angle', '5 deg.',      1),
  ('angle', '6 deg.',      2),
  ('angle', '11.25 deg.',  3),
  ('angle', '15 deg.',     4),
  ('angle', '22.5 deg.',   5),
  ('angle', '30 deg.',     6),
  ('angle', '45 deg.',     7),
  ('angle', '60 deg.',     8),
  ('angle', '80 deg.',     9),
  ('angle', '88 deg.',     10),
  ('angle', '90 deg.',     11),
  ('barrel', 'SS316',      1),
  ('barrel', 'DI',         2),
  ('bolts_nuts', 'SS316 M16', 1),
  ('bolts_nuts', 'SS316 M12', 2),
  ('bolts_nuts', 'GAL M16',   3),
  ('bolts_nuts', 'GAL M12',   4),
  ('bypass', 'DN080',      1),
  ('bypass', 'DN100',      2),
  ('bypass', 'DN150',      3),
  ('bypass', 'DN200',      4),
  ('closure', 'CC',        1),
  ('closure', 'ACC',       2),
  ('coating', 'EPOXY AS4158',       1),
  ('coating', 'DIN30677-2',         2),
  ('coating', 'ZN/AL - Zinc Alloy', 3),
  ('disc', 'DI',           1),
  ('disc', 'EPDM',         2),
  ('disc', 'SS316',        3),
  ('end_type', 'FL-FL',      1),
  ('end_type', 'FL-SC',      2),
  ('end_type', 'FL-SP',      3),
  ('end_type', 'SC-SC',      4),
  ('end_type', 'SP-SP',      5),
  ('end_type', 'SP-SC',      6),
  ('end_type', 'SP-SC RRJ',  7),
  ('end_type', 'PE GRIP',    8),
  ('end_type', 'PE TAIL',    9),
  ('end_type', 'PE-PE',      10),
  ('end_type', 'FL-FL-FL',   11),
  ('end_type', 'SC-SC-FL',   12),
  ('end_type', 'SC-SC-SC',   13),
  ('end_type', 'SP-SP-FL',   14),
  ('end_type', 'F&F',        15),
  ('end_type', 'M&F',        16),
  ('flange_type', 'AS4087 B5',    1),
  ('flange_type', 'AS4087 B6',    2),
  ('flange_type', 'AS2129 D/E',   3),
  ('flange_type', 'AS2129 E',     4),
  ('flange_type', 'AS2129 F',     5),
  ('flange_type', 'AS2129 H',     6),
  ('flange_type', 'PN16',         7),
  ('flange_type', 'SDR11 PE100',  8),
  ('flange_type', 'ANSI 150',     9),
  ('flange_type', 'SERIES 13',    10),
  ('flanges', 'SS316',     1),
  ('flanges', 'DI',        2),
  ('gaskets', 'EPDM',      1),
  ('gaskets', 'NBR',       2),
  ('material', 'DI',       1),
  ('material', 'SS 316',   2),
  ('material', 'SS 304',   3),
  ('material', 'Gunmetal', 4),
  ('material', 'PE',       5),
  ('offset', 'Concentric',    1),
  ('offset', 'Single Offset', 2),
  ('offset', 'Double Offset', 3),
  ('offset', 'Triple Offset', 4),
  ('pressure', 'PN10',             1),
  ('pressure', 'PN14',             2),
  ('pressure', 'PN16',             3),
  ('pressure', 'PN20',             4),
  ('pressure', 'PN21',             5),
  ('pressure', 'PN25',             6),
  ('pressure', 'PN35',             7),
  ('pressure', 'SDR7.4 - PN25',   8),
  ('pressure', 'SDR9 - PN20',     9),
  ('pressure', 'SDR11 - PN16',    10),
  ('pressure', 'SDR13.6 - PN12.5',11),
  ('pressure', 'SDR17 - PN10',    12),
  ('pressure', 'SDR21 - PN8',     13),
  ('pressure', 'SDR26 - PN6.3',   14),
  ('pressure', 'SDR41 - PN4',     15),
  ('pressure', 'SN4',             16),
  ('pressure', 'SN6',             17),
  ('pressure', 'SN8',             18),
  ('pressure', 'SN10',            19),
  ('seat',     'SS4401',          1),
  ('standard', 'None',            1),
  ('standard', 'AS2638.2',        2),
  ('standard', 'AS2638.1',        3),
  ('standard', 'AS2280',          4),
  ('standard', 'AS4130',          5),
  ('standard', 'AS4794',          6),
  ('standard', 'AS4795.2',        7),
  ('standard', 'BS750',           8),
  ('standard', 'WSAA',            9),
  ('standard', 'Watermark',       10),
  ('standard', 'EN558-2 Ser. 13', 11),
  ('standard', 'EN558-2 Ser. 48', 12),
  ('stem',     'SS316',           1),
  ('stem',     'DUPLEX',          2),
  ('top_mount', 'CAP',            1),
  ('top_mount', 'HANDWHEEL',      2),
  ('top_mount', 'BARE SHAFT',     3),
  ('top_mount', 'ISO MOUNT',      4),
  ('top_mount', 'ISO F10',        5),
  ('top_mount', 'ISO F10/F14',    6),
  ('top_mount', 'ISO F14',        7),
  ('top_mount', 'ISO F14/F16',    8),
  ('top_mount', 'ISO F16',        9),
  ('top_mount', 'ISO F25',        10),
  ('top_mount', 'OS&Y',           11),
  ('top_mount', 'GEARBOX',        12),
  ('top_mount', 'GEARBOX IP68',   13),
  ('top_mount', 'LEVER',          14),
  ('top_mount', 'LEVER & WEIGHT', 15),
  ('top_mount', 'FREE ACTING',    16),
  ('top_mount', 'CLOSED BUSH',    17),
  ('top_mount', 'ACTUATOR FLANGE',18),
  ('wedge', 'EPDM',               1),
  ('wedge', 'DI',                 2);


-- ============================================
-- SEED: Spec applicability rules
-- ============================================

-- Angle â†’ Fitting > any category > Bend only
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'angle'
  AND pt.display = 'Fitting'
  AND pg.display = 'Bend'
  AND pc.id = pg.category_id;

-- Bypass â†’ Valve > Gate Valve > Resilient Seat / Metal Seat
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'bypass'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat');

-- Closure â†’ identical to Bypass
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'closure'
  AND pt.display = 'Valve'
  AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat');

-- Disc â†’ Valve > Butterfly Valve > Resilient Seat / Metal Seat / Flanged
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'disc'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged');

-- Seat â†’ identical to Disc
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'seat'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged');

-- Stem â†’ identical to Disc
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'stem'
  AND pt.display = 'Valve'
  AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat', 'Metal Seat', 'Flanged');

-- End Type (grouped by applicability)
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-FL','FL-SC','SC-SC','SP-SP','SP-SC','PE GRIP')
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-FL','FL-SC','SC-SC','SP-SP','SP-SC','PE GRIP')
  AND pt.display = 'Fitting' AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Bend','Tee');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type'
  AND sv.value IN ('FL-SC','FL-SP')
  AND pt.display = 'Fitting' AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Washout Bend','Connector','Taper');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type' AND sv.value = 'SP-SC RRJ'
  AND pt.display = 'Pipe'
  AND pc.display IN ('Ductile Iron','Mild Steel')
  AND pg.display = 'Seal Coat';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type' AND sv.value = 'PE TAIL'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display = 'Resilient Seat';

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
  AND pg.display = 'Tee';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'end_type' AND sv.value IN ('F&F','M&F')
  AND pt.display IN ('Fitting','Pipe')
  AND pc.display = 'DWV' AND pg.display = 'Bend';

-- Top Mount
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
  AND pg.display IN ('Resilient Seat','Metal Seat');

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
  AND pg.display = 'Flanged';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount' AND sv.value = 'OS&Y'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'top_mount'
  AND sv.value IN ('LEVER','LEVER & WEIGHT','FREE ACTING','CLOSED BUSH')
  AND pt.display = 'Valve' AND pc.display = 'Swing Check Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat','Flanged');

-- Standard
INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2638.2'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display = 'Resilient Seat';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2638.1'
  AND pt.display = 'Valve' AND pc.display = 'Gate Valve'
  AND pg.display = 'Metal Seat';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS2280'
  AND pt.display = 'Fitting' AND pc.display = 'Ductile Iron'
  AND pg.display IN ('Bend','Tee');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'AS4794'
  AND pt.display = 'Valve' AND pc.display = 'Swing Check Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard'
  AND sv.value IN ('AS4795.2','EN558-2 Ser. 13')
  AND pt.display = 'Valve' AND pc.display = 'Butterfly Valve'
  AND pg.display IN ('Resilient Seat','Metal Seat','Flanged');

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'BS750'
  AND pt.display = 'Valve' AND pc.display = 'Hydrant'
  AND pg.display = 'NT';

INSERT INTO spec_applicability (spec_value_id, type_id, category_id, group_id)
SELECT sv.id, pt.id, pc.id, pg.id
FROM spec_values sv
CROSS JOIN product_types pt
CROSS JOIN product_categories pc
CROSS JOIN product_groups pg
WHERE sv.field = 'standard' AND sv.value = 'EN558-2 Ser. 48'
  AND pc.display = 'Swing Check Valve';

-- ============================================
-- Migration: 002_auth_profile_trigger.sql
-- ============================================
-- Automatically create a profile row for each new auth user.

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, role, is_active)
  VALUES (NEW.id, 'customer', true)
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE PROCEDURE public.handle_new_user();


-- ============================================
-- Migration: 003_bubble_staging_import.sql
-- ============================================
-- Bubble -> Supabase staged import framework
-- Apply once, then load CSVs into staging.* tables and run the transform section.

CREATE SCHEMA IF NOT EXISTS staging;

-- Deterministic UUID generator from Bubble IDs so FK relationships remain stable.
CREATE OR REPLACE FUNCTION staging.uuid_from_text(entity TEXT, source TEXT)
RETURNS UUID
LANGUAGE SQL
IMMUTABLE
AS $$
  SELECT (
    substr(md5(coalesce(entity, '') || ':' || coalesce(source, '')), 1, 8) || '-' ||
    substr(md5(coalesce(entity, '') || ':' || coalesce(source, '')), 9, 4) || '-' ||
    substr(md5(coalesce(entity, '') || ':' || coalesce(source, '')), 13, 4) || '-' ||
    substr(md5(coalesce(entity, '') || ':' || coalesce(source, '')), 17, 4) || '-' ||
    substr(md5(coalesce(entity, '') || ':' || coalesce(source, '')), 21, 12)
  )::uuid;
$$;

CREATE OR REPLACE FUNCTION staging.to_timestamptz(input TEXT)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  IF input IS NULL OR btrim(input) = '' THEN
    RETURN NULL;
  END IF;

  RETURN input::timestamptz;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION staging.to_int(input TEXT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  IF input IS NULL OR btrim(input) = '' THEN
    RETURN NULL;
  END IF;

  RETURN regexp_replace(input, '[^0-9\-]', '', 'g')::integer;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION staging.to_numeric(input TEXT)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  IF input IS NULL OR btrim(input) = '' THEN
    RETURN NULL;
  END IF;

  RETURN regexp_replace(input, '[^0-9\.\-]', '', 'g')::numeric;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION staging.to_bool(input TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v TEXT := lower(coalesce(btrim(input), ''));
BEGIN
  IF v IN ('true', 't', 'yes', 'y', '1') THEN
    RETURN TRUE;
  END IF;

  IF v IN ('false', 'f', 'no', 'n', '0') THEN
    RETURN FALSE;
  END IF;

  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION staging.company_types_from_csv(input TEXT)
RETURNS company_type[]
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  tokens TEXT[];
  token TEXT;
  normalized TEXT;
  out_arr company_type[] := '{}';
BEGIN
  IF input IS NULL OR btrim(input) = '' THEN
    RETURN NULL;
  END IF;

  tokens := regexp_split_to_array(lower(input), '\s*[,;|]\s*');

  FOREACH token IN ARRAY tokens LOOP
    normalized := CASE token
      WHEN 'water authority' THEN 'water_authority'
      WHEN 'wa' THEN 'water_authority'
      ELSE token
    END;

    IF normalized IN ('vendor', 'customer', 'water_authority') THEN
      out_arr := out_arr || normalized::company_type;
    END IF;
  END LOOP;

  IF array_length(out_arr, 1) IS NULL THEN
    RETURN NULL;
  END IF;

  RETURN out_arr;
END;
$$;

-- -----------------------------
-- 1) Raw CSV staging tables
-- -----------------------------

CREATE TABLE IF NOT EXISTS staging.companies_raw (
  bubble_id TEXT PRIMARY KEY,
  company_name TEXT,
  co_short_name TEXT,
  company_types TEXT,
  domain TEXT,
  email TEXT,
  phone TEXT,
  sort_index TEXT,
  address_line1 TEXT,
  address_line2 TEXT,
  city TEXT,
  state TEXT,
  postcode TEXT,
  country TEXT,
  latitude TEXT,
  longitude TEXT,
  logo_color_url TEXT,
  logo_white_url TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS staging.company_branches_raw (
  bubble_id TEXT PRIMARY KEY,
  company_bubble_id TEXT,
  branch_name TEXT,
  company_level TEXT,
  email TEXT,
  phone TEXT,
  address_line1 TEXT,
  address_line2 TEXT,
  city TEXT,
  state TEXT,
  postcode TEXT,
  country TEXT,
  latitude TEXT,
  longitude TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS staging.product_types_raw (
  bubble_id TEXT PRIMARY KEY,
  display TEXT
);

CREATE TABLE IF NOT EXISTS staging.product_categories_raw (
  bubble_id TEXT PRIMARY KEY,
  display TEXT,
  type_bubble_id TEXT
);

CREATE TABLE IF NOT EXISTS staging.product_groups_raw (
  bubble_id TEXT PRIMARY KEY,
  display TEXT,
  category_bubble_id TEXT
);

CREATE TABLE IF NOT EXISTS staging.gw_products_raw (
  bubble_id TEXT PRIMARY KEY,
  name TEXT,
  description TEXT,
  brand TEXT,
  family TEXT,
  manufacturer TEXT,
  sort TEXT,
  comments TEXT,
  type_bubble_id TEXT,
  category_bubble_id TEXT,
  group_bubble_id TEXT,
  dn_primary TEXT,
  dn_secondary TEXT,
  od_mm TEXT,
  od_start TEXT,
  od_end TEXT,
  offtake_dn TEXT,
  offtake_mm TEXT,
  length_mm TEXT,
  weight_kg TEXT,
  turns_to_close TEXT,
  range TEXT,
  range1_min TEXT,
  range1_max TEXT,
  end_type TEXT,
  pressure TEXT,
  flange_type TEXT,
  flanges TEXT,
  coating TEXT,
  liner TEXT,
  seat TEXT,
  stem TEXT,
  disc TEXT,
  wedge TEXT,
  seal TEXT,
  closure TEXT,
  bypass TEXT,
  barrel TEXT,
  offset_type TEXT,
  top_mount TEXT,
  angle TEXT,
  condition TEXT,
  location TEXT,
  sale_type TEXT,
  is_archived TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS staging.wa_codes_raw (
  bubble_id TEXT PRIMARY KEY,
  water_authority_bubble_id TEXT,
  branch_bubble_id TEXT,
  wa_code TEXT,
  wa_description TEXT,
  type_bubble_id TEXT,
  category_bubble_id TEXT,
  group_bubble_id TEXT,
  is_critical TEXT,
  gw_product_bubble_id TEXT,
  gw_listing TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS staging.price_table_raw (
  bubble_id TEXT PRIMARY KEY,
  vendor_bubble_id TEXT,
  customer_bubble_id TEXT,
  wa_code_bubble_id TEXT,
  vendor_code TEXT,
  customer_code TEXT,
  price TEXT,
  created_at TEXT,
  updated_at TEXT
);

-- -----------------------------
-- 2) CSV import
-- -----------------------------
-- Use Supabase Table Editor -> staging schema -> Import data (CSV) for each *_raw table.
-- Keep column headers aligned with the raw tables above.

-- -----------------------------
-- 3) Transform + upsert into public schema
-- -----------------------------

-- Product taxonomy first
INSERT INTO public.product_types (id, display)
SELECT
  staging.uuid_from_text('product_types', r.bubble_id),
  btrim(r.display)
FROM staging.product_types_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.display, '')) <> ''
ON CONFLICT (id) DO UPDATE
SET display = EXCLUDED.display;

INSERT INTO public.product_categories (id, display, type_id)
SELECT
  staging.uuid_from_text('product_categories', r.bubble_id),
  btrim(r.display),
  staging.uuid_from_text('product_types', r.type_bubble_id)
FROM staging.product_categories_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.display, '')) <> ''
  AND r.type_bubble_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.product_types pt
    WHERE pt.id = staging.uuid_from_text('product_types', r.type_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  display = EXCLUDED.display,
  type_id = EXCLUDED.type_id;

INSERT INTO public.product_groups (id, display, category_id)
SELECT
  staging.uuid_from_text('product_groups', r.bubble_id),
  btrim(r.display),
  staging.uuid_from_text('product_categories', r.category_bubble_id)
FROM staging.product_groups_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.display, '')) <> ''
  AND r.category_bubble_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.product_categories pc
    WHERE pc.id = staging.uuid_from_text('product_categories', r.category_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  display = EXCLUDED.display,
  category_id = EXCLUDED.category_id;

-- Companies and branches
INSERT INTO public.companies (
  id,
  created_at,
  updated_at,
  company_name,
  co_short_name,
  company_types,
  domain,
  email,
  phone,
  sort_index,
  address_line1,
  address_line2,
  city,
  state,
  postcode,
  country,
  latitude,
  longitude,
  logo_color_url,
  logo_white_url
)
SELECT
  staging.uuid_from_text('companies', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  btrim(r.company_name),
  nullif(btrim(r.co_short_name), ''),
  staging.company_types_from_csv(r.company_types),
  nullif(btrim(r.domain), ''),
  nullif(btrim(r.email), ''),
  nullif(btrim(r.phone), ''),
  staging.to_int(r.sort_index),
  nullif(btrim(r.address_line1), ''),
  nullif(btrim(r.address_line2), ''),
  nullif(btrim(r.city), ''),
  nullif(btrim(r.state), ''),
  nullif(btrim(r.postcode), ''),
  nullif(btrim(r.country), ''),
  staging.to_numeric(r.latitude),
  staging.to_numeric(r.longitude),
  nullif(btrim(r.logo_color_url), ''),
  nullif(btrim(r.logo_white_url), '')
FROM staging.companies_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.company_name, '')) <> ''
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  company_name = EXCLUDED.company_name,
  co_short_name = EXCLUDED.co_short_name,
  company_types = EXCLUDED.company_types,
  domain = EXCLUDED.domain,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  sort_index = EXCLUDED.sort_index,
  address_line1 = EXCLUDED.address_line1,
  address_line2 = EXCLUDED.address_line2,
  city = EXCLUDED.city,
  state = EXCLUDED.state,
  postcode = EXCLUDED.postcode,
  country = EXCLUDED.country,
  latitude = EXCLUDED.latitude,
  longitude = EXCLUDED.longitude,
  logo_color_url = EXCLUDED.logo_color_url,
  logo_white_url = EXCLUDED.logo_white_url;

INSERT INTO public.company_branches (
  id,
  created_at,
  updated_at,
  company_id,
  branch_name,
  company_level,
  email,
  phone,
  address_line1,
  address_line2,
  city,
  state,
  postcode,
  country,
  latitude,
  longitude
)
SELECT
  staging.uuid_from_text('company_branches', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  staging.uuid_from_text('companies', r.company_bubble_id),
  btrim(r.branch_name),
  CASE
    WHEN lower(coalesce(r.company_level, '')) = 'head_office' THEN 'head_office'::company_level
    ELSE 'branch'::company_level
  END,
  nullif(btrim(r.email), ''),
  nullif(btrim(r.phone), ''),
  nullif(btrim(r.address_line1), ''),
  nullif(btrim(r.address_line2), ''),
  nullif(btrim(r.city), ''),
  nullif(btrim(r.state), ''),
  nullif(btrim(r.postcode), ''),
  nullif(btrim(r.country), ''),
  staging.to_numeric(r.latitude),
  staging.to_numeric(r.longitude)
FROM staging.company_branches_raw r
WHERE r.bubble_id IS NOT NULL
  AND r.company_bubble_id IS NOT NULL
  AND btrim(coalesce(r.branch_name, '')) <> ''
  AND EXISTS (
    SELECT 1 FROM public.companies c
    WHERE c.id = staging.uuid_from_text('companies', r.company_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  company_id = EXCLUDED.company_id,
  branch_name = EXCLUDED.branch_name,
  company_level = EXCLUDED.company_level,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  address_line1 = EXCLUDED.address_line1,
  address_line2 = EXCLUDED.address_line2,
  city = EXCLUDED.city,
  state = EXCLUDED.state,
  postcode = EXCLUDED.postcode,
  country = EXCLUDED.country,
  latitude = EXCLUDED.latitude,
  longitude = EXCLUDED.longitude;

-- GW products
INSERT INTO public.gw_products (
  id,
  created_at,
  updated_at,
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
  od_start,
  od_end,
  offtake_dn,
  offtake_mm,
  length_mm,
  weight_kg,
  turns_to_close,
  range,
  range1_min,
  range1_max,
  end_type,
  pressure,
  flange_type,
  flanges,
  coating,
  liner,
  seat,
  stem,
  disc,
  wedge,
  seal,
  closure,
  bypass,
  barrel,
  offset_type,
  top_mount,
  angle,
  condition,
  location,
  sale_type,
  is_archived
)
SELECT
  staging.uuid_from_text('gw_products', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  btrim(r.name),
  nullif(btrim(r.description), ''),
  nullif(btrim(r.brand), ''),
  nullif(btrim(r.family), ''),
  nullif(btrim(r.manufacturer), ''),
  nullif(btrim(r.sort), ''),
  nullif(btrim(r.comments), ''),
  CASE WHEN r.type_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_types', r.type_bubble_id) END,
  CASE WHEN r.category_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_categories', r.category_bubble_id) END,
  CASE WHEN r.group_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_groups', r.group_bubble_id) END,
  staging.to_int(r.dn_primary),
  staging.to_int(r.dn_secondary),
  staging.to_int(r.od_mm),
  staging.to_numeric(r.od_start),
  staging.to_numeric(r.od_end),
  staging.to_int(r.offtake_dn),
  staging.to_int(r.offtake_mm),
  staging.to_numeric(r.length_mm),
  staging.to_numeric(r.weight_kg),
  staging.to_numeric(r.turns_to_close),
  nullif(btrim(r.range), ''),
  staging.to_numeric(r.range1_min),
  staging.to_numeric(r.range1_max),
  nullif(btrim(r.end_type), ''),
  nullif(btrim(r.pressure), ''),
  nullif(btrim(r.flange_type), ''),
  nullif(btrim(r.flanges), ''),
  nullif(btrim(r.coating), ''),
  nullif(btrim(r.liner), ''),
  nullif(btrim(r.seat), ''),
  nullif(btrim(r.stem), ''),
  nullif(btrim(r.disc), ''),
  nullif(btrim(r.wedge), ''),
  nullif(btrim(r.seal), ''),
  nullif(btrim(r.closure), ''),
  nullif(btrim(r.bypass), ''),
  nullif(btrim(r.barrel), ''),
  nullif(btrim(r.offset_type), ''),
  nullif(btrim(r.top_mount), ''),
  nullif(btrim(r.angle), ''),
  nullif(btrim(r.condition), ''),
  nullif(btrim(r.location), ''),
  nullif(btrim(r.sale_type), ''),
  coalesce(staging.to_bool(r.is_archived), false)
FROM staging.gw_products_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.name, '')) <> ''
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  brand = EXCLUDED.brand,
  family = EXCLUDED.family,
  manufacturer = EXCLUDED.manufacturer,
  sort = EXCLUDED.sort,
  comments = EXCLUDED.comments,
  type_id = EXCLUDED.type_id,
  category_id = EXCLUDED.category_id,
  group_id = EXCLUDED.group_id,
  dn_primary = EXCLUDED.dn_primary,
  dn_secondary = EXCLUDED.dn_secondary,
  od_mm = EXCLUDED.od_mm,
  od_start = EXCLUDED.od_start,
  od_end = EXCLUDED.od_end,
  offtake_dn = EXCLUDED.offtake_dn,
  offtake_mm = EXCLUDED.offtake_mm,
  length_mm = EXCLUDED.length_mm,
  weight_kg = EXCLUDED.weight_kg,
  turns_to_close = EXCLUDED.turns_to_close,
  range = EXCLUDED.range,
  range1_min = EXCLUDED.range1_min,
  range1_max = EXCLUDED.range1_max,
  end_type = EXCLUDED.end_type,
  pressure = EXCLUDED.pressure,
  flange_type = EXCLUDED.flange_type,
  flanges = EXCLUDED.flanges,
  coating = EXCLUDED.coating,
  liner = EXCLUDED.liner,
  seat = EXCLUDED.seat,
  stem = EXCLUDED.stem,
  disc = EXCLUDED.disc,
  wedge = EXCLUDED.wedge,
  seal = EXCLUDED.seal,
  closure = EXCLUDED.closure,
  bypass = EXCLUDED.bypass,
  barrel = EXCLUDED.barrel,
  offset_type = EXCLUDED.offset_type,
  top_mount = EXCLUDED.top_mount,
  angle = EXCLUDED.angle,
  condition = EXCLUDED.condition,
  location = EXCLUDED.location,
  sale_type = EXCLUDED.sale_type,
  is_archived = EXCLUDED.is_archived;

-- WA codes
INSERT INTO public.wa_codes (
  id,
  created_at,
  updated_at,
  water_authority_id,
  branch_id,
  wa_code,
  wa_description,
  type_id,
  category_id,
  group_id,
  is_critical,
  gw_product_id,
  gw_listing
)
SELECT
  staging.uuid_from_text('wa_codes', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  staging.uuid_from_text('companies', r.water_authority_bubble_id),
  CASE WHEN r.branch_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('company_branches', r.branch_bubble_id) END,
  btrim(r.wa_code),
  nullif(btrim(r.wa_description), ''),
  CASE WHEN r.type_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_types', r.type_bubble_id) END,
  CASE WHEN r.category_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_categories', r.category_bubble_id) END,
  CASE WHEN r.group_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('product_groups', r.group_bubble_id) END,
  coalesce(staging.to_bool(r.is_critical), false),
  CASE WHEN r.gw_product_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('gw_products', r.gw_product_bubble_id) END,
  staging.to_int(r.gw_listing)
FROM staging.wa_codes_raw r
WHERE r.bubble_id IS NOT NULL
  AND r.water_authority_bubble_id IS NOT NULL
  AND btrim(coalesce(r.wa_code, '')) <> ''
  AND EXISTS (
    SELECT 1 FROM public.companies c
    WHERE c.id = staging.uuid_from_text('companies', r.water_authority_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  water_authority_id = EXCLUDED.water_authority_id,
  branch_id = EXCLUDED.branch_id,
  wa_code = EXCLUDED.wa_code,
  wa_description = EXCLUDED.wa_description,
  type_id = EXCLUDED.type_id,
  category_id = EXCLUDED.category_id,
  group_id = EXCLUDED.group_id,
  is_critical = EXCLUDED.is_critical,
  gw_product_id = EXCLUDED.gw_product_id,
  gw_listing = EXCLUDED.gw_listing;

-- Price table
INSERT INTO public.price_table (
  id,
  created_at,
  updated_at,
  vendor_id,
  customer_id,
  wa_code_id,
  vendor_code,
  customer_code,
  price
)
SELECT
  staging.uuid_from_text('price_table', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  staging.uuid_from_text('companies', r.vendor_bubble_id),
  CASE WHEN r.customer_bubble_id IS NULL THEN NULL ELSE staging.uuid_from_text('companies', r.customer_bubble_id) END,
  staging.uuid_from_text('wa_codes', r.wa_code_bubble_id),
  nullif(btrim(r.vendor_code), ''),
  nullif(btrim(r.customer_code), ''),
  coalesce(staging.to_numeric(r.price), 0)
FROM staging.price_table_raw r
WHERE r.bubble_id IS NOT NULL
  AND r.vendor_bubble_id IS NOT NULL
  AND r.wa_code_bubble_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.companies v
    WHERE v.id = staging.uuid_from_text('companies', r.vendor_bubble_id)
  )
  AND EXISTS (
    SELECT 1 FROM public.wa_codes w
    WHERE w.id = staging.uuid_from_text('wa_codes', r.wa_code_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  vendor_id = EXCLUDED.vendor_id,
  customer_id = EXCLUDED.customer_id,
  wa_code_id = EXCLUDED.wa_code_id,
  vendor_code = EXCLUDED.vendor_code,
  customer_code = EXCLUDED.customer_code,
  price = EXCLUDED.price;

-- -----------------------------
-- 4) Validation queries
-- -----------------------------

-- SELECT 'companies_raw' AS name, count(*) FROM staging.companies_raw
-- UNION ALL SELECT 'companies', count(*) FROM public.companies
-- UNION ALL SELECT 'company_branches_raw', count(*) FROM staging.company_branches_raw
-- UNION ALL SELECT 'company_branches', count(*) FROM public.company_branches
-- UNION ALL SELECT 'gw_products_raw', count(*) FROM staging.gw_products_raw
-- UNION ALL SELECT 'gw_products', count(*) FROM public.gw_products
-- UNION ALL SELECT 'wa_codes_raw', count(*) FROM staging.wa_codes_raw
-- UNION ALL SELECT 'wa_codes', count(*) FROM public.wa_codes
-- UNION ALL SELECT 'price_table_raw', count(*) FROM staging.price_table_raw
-- UNION ALL SELECT 'price_table', count(*) FROM public.price_table;

-- SELECT r.*
-- FROM staging.wa_codes_raw r
-- LEFT JOIN public.companies c ON c.id = staging.uuid_from_text('companies', r.water_authority_bubble_id)
-- WHERE c.id IS NULL;


-- ============================================
-- Migration: 004_import_companies_raw_seed.sql
-- ============================================
-- Bubble CSV import: companies -> staging.companies_raw
-- Source file: export_All-COMPANIES-modified--_2026-04-01_23-42-00.csv

INSERT INTO staging.companies_raw (
  bubble_id,
  company_name,
  co_short_name,
  company_types,
  domain,
  email,
  phone,
  sort_index,
  address_line1,
  logo_color_url,
  logo_white_url,
  created_at,
  updated_at
)
VALUES
  ('1740625447309x368992186983706300', 'AC Whalan', 'ACW', 'VENDOR', 'acwhalan.com.au', NULL, NULL, '100', NULL, NULL, NULL, 'Feb 27, 2025 1:34 pm', 'Mar 10, 2026 3:29 pm'),
  ('1747281654957x782509343876160500', 'Iplex', 'IPL', 'VENDOR', 'iplex.com.au', NULL, '131086', '40', '18 Childs Rd, Chipping Norton NSW 2170, Australia', NULL, NULL, 'May 15, 2025 1:30 pm', 'Mar 10, 2026 3:29 pm'),
  ('1747871112854x653370147082600400', 'AVFI', 'AVF', 'VENDOR', 'derwentindustries.com.au', NULL, '397221021', '60', '54 Enterprise Dr, Bundoora VIC 3083, Australia', NULL, NULL, 'May 22, 2025 9:15 am', 'Mar 10, 2026 3:29 pm'),
  ('1748501032593x909652727253972500', 'Derwent Industries', 'DER', 'VENDOR', 'derwent.com.au', 'sales@derwent.com.au', '397255303', '20', '19 Antonella Ct, Dandenong South VIC 3175, Australia', NULL, NULL, 'May 29, 2025 4:13 pm', 'Mar 10, 2026 3:29 pm'),
  ('1750056473963x436092016607135170', 'Grange West Flow Control', 'GWF', 'VENDOR , CUSTOMER', 'grangewest.com.au', NULL, NULL, '10', '60 Gover St, North Adelaide SA 5006, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1750147699058x241062000717440450/BlueLogo_Transparent_NoBuffer.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1754367351436x176130036917463420/WhiteLogo_Transparent_NoBuffer.png', 'Jun 16, 2025 4:17 pm', 'Mar 10, 2026 3:29 pm'),
  ('1753426702237x395173364656121540', 'Vinidex', 'VIN', 'VENDOR', 'vinidex.com.au', NULL, '131169', '50', '4/26 College St, Darlinghurst NSW 2010, Australia', NULL, NULL, 'Jul 25, 2025 4:28 pm', 'Mar 10, 2026 3:29 pm'),
  ('1754991350826x450612579777252000', 'South East Water', 'SEW', 'WATER AUTHORITY', 'sew.com.au', NULL, NULL, NULL, '101 Wells St, Frankston VIC 3199, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765941015689x580359000006649900/sbw.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765941015689x580359000006649900/sbw.png', 'Aug 12, 2025 7:05 pm', 'Mar 10, 2026 3:29 pm'),
  ('1755649724261x320301564796206200', 'SA Water', 'SAW', 'WATER AUTHORITY', 'sawater.com.au', NULL, NULL, NULL, '250 Victoria Square, Adelaide SA 5000, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1757027012241x609623446536816600/SA%20Water%20Colour.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1757027046280x780541854988484900/SA%20Water%20Colour.png', 'Aug 20, 2025 9:58 am', 'Mar 10, 2026 3:29 pm'),
  ('1761793384049x697232033977772700', 'Greater Western Water', 'GWW', 'WATER AUTHORITY', 'gww.com.au', NULL, NULL, NULL, '36 Macedon St, Sunbury VIC 3429, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765940231657x397783491823850100/wcw.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765940231657x397783491823850100/wcw.png', 'Oct 30, 2025 1:33 pm', 'Mar 10, 2026 3:29 pm'),
  ('1763946985666x738143750831310800', 'Yarra Valley Water', 'YVW', 'WATER AUTHORITY', 'yvw.com.au', NULL, NULL, NULL, '25-35 Lucknow St, Mitcham VIC 3132, Australia', NULL, NULL, 'Nov 24, 2025 11:46 am', 'Mar 10, 2026 3:29 pm'),
  ('1770613165843x845270223830424600', 'Daemco', 'DAE', 'VENDOR', NULL, NULL, NULL, '2', '65 Assembly Dr, Tullamarine VIC 3043, Australia', NULL, NULL, 'Feb 9, 2026 3:29 pm', 'Mar 10, 2026 3:29 pm'),
  ('1770945734447x694608673748106400', 'Service Stream', 'SST', 'CUSTOMER , WATER AUTHORITY', NULL, NULL, NULL, NULL, 'level 5/655 Collins St, Docklands VIC 3008, Australia', NULL, NULL, 'Feb 13, 2026 11:52 am', 'Mar 10, 2026 3:29 pm')
ON CONFLICT (bubble_id) DO UPDATE
SET
  company_name = EXCLUDED.company_name,
  co_short_name = EXCLUDED.co_short_name,
  company_types = EXCLUDED.company_types,
  domain = EXCLUDED.domain,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  sort_index = EXCLUDED.sort_index,
  address_line1 = EXCLUDED.address_line1,
  logo_color_url = EXCLUDED.logo_color_url,
  logo_white_url = EXCLUDED.logo_white_url,
  created_at = EXCLUDED.created_at,
  updated_at = EXCLUDED.updated_at;


-- ============================================
-- Migration: 005_transform_companies_to_public.sql
-- ============================================
-- Transform staged Bubble companies into public.companies

INSERT INTO public.companies (
  id,
  created_at,
  updated_at,
  company_name,
  co_short_name,
  company_types,
  domain,
  email,
  phone,
  sort_index,
  address_line1,
  address_line2,
  city,
  state,
  postcode,
  country,
  latitude,
  longitude,
  logo_color_url,
  logo_white_url
)
SELECT
  staging.uuid_from_text('companies', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  btrim(r.company_name),
  nullif(btrim(r.co_short_name), ''),
  staging.company_types_from_csv(r.company_types),
  nullif(btrim(r.domain), ''),
  nullif(btrim(r.email), ''),
  nullif(btrim(r.phone), ''),
  staging.to_int(r.sort_index),
  nullif(btrim(r.address_line1), ''),
  nullif(btrim(r.address_line2), ''),
  nullif(btrim(r.city), ''),
  nullif(btrim(r.state), ''),
  nullif(btrim(r.postcode), ''),
  nullif(btrim(r.country), ''),
  staging.to_numeric(r.latitude),
  staging.to_numeric(r.longitude),
  nullif(btrim(r.logo_color_url), ''),
  nullif(btrim(r.logo_white_url), '')
FROM staging.companies_raw r
WHERE r.bubble_id IS NOT NULL
  AND btrim(coalesce(r.company_name, '')) <> ''
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  company_name = EXCLUDED.company_name,
  co_short_name = EXCLUDED.co_short_name,
  company_types = EXCLUDED.company_types,
  domain = EXCLUDED.domain,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  sort_index = EXCLUDED.sort_index,
  address_line1 = EXCLUDED.address_line1,
  address_line2 = EXCLUDED.address_line2,
  city = EXCLUDED.city,
  state = EXCLUDED.state,
  postcode = EXCLUDED.postcode,
  country = EXCLUDED.country,
  latitude = EXCLUDED.latitude,
  longitude = EXCLUDED.longitude,
  logo_color_url = EXCLUDED.logo_color_url,
  logo_white_url = EXCLUDED.logo_white_url;


-- ============================================
-- Migration: 006_import_company_branches_raw_seed.sql
-- ============================================
-- Bubble CSV import: company branches -> staging.company_branches_raw
-- Source file: export_All-COMPANY-BRANCHES-modified_2026-04-01_23-57-29.csv

WITH rows_data (
  bubble_id,
  branch_name,
  branch_address,
  branch_email,
  branch_phone,
  company_level,
  parent_company_name,
  created_at,
  updated_at
) AS (
  VALUES
    ('1761084263937x338644176143732700', 'Glen Waverley', '125 Springvale Rd, Glen Waverley VIC 3150, Australia', 'sales_gw@danvor.com.au', '0397255300', 'Branch', 'Derwent Industries', 'Oct 22, 2025 8:34 am', 'Dec 17, 2025 12:36 pm'),
    ('1761084413213x354024683002438500', 'Brighton Depot', '327 Bay St, Brighton VIC 3186, Australia', 'brighton@sbw.com.au', '0382551100', 'Branch', 'South East Water', 'Oct 22, 2025 8:36 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086202749x231162424731928400', 'Eastern Ranges Water HO', '820 Whitehorse Rd, Box Hill VIC 3128, Australia', NULL, NULL, 'Head Office', 'SA Water', 'Oct 22, 2025 9:06 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086310076x653032690533505800', 'Southern Bays Water HO', '135 Bay Rd, Sandringham VIC 3191, Australia', NULL, NULL, 'Head Office', 'South East Water', 'Oct 22, 2025 9:08 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086491113x460705837986390850', 'Pipelines Inc HO', '4/26 College St, Darlinghurst NSW 2010, Australia', NULL, NULL, 'Head Office', 'Vinidex', 'Oct 22, 2025 9:11 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086553012x768157291994177300', 'Grange West Flow Control', '60 Gover St, North Adelaide SA 5006, Australia', NULL, NULL, 'Head Office', 'Grange West Flow Control', 'Oct 22, 2025 9:12 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086624660x335868718692777800', 'Danvor Industries HO', '17 Metcalf St, Dandenong South VIC 3175, Australia', NULL, NULL, 'Head Office', 'Derwent Industries', 'Oct 22, 2025 9:13 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086681495x954550517536674200', 'ALC Valves HO', '54 Enterprise Dr, Bundoora VIC 3083, Australia', NULL, NULL, 'Head Office', 'AVFI', 'Oct 22, 2025 9:14 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086918742x940528784071963400', 'Flexifam HO', '18 Childs Rd, Chipping Norton NSW 2170, Australia', NULL, NULL, 'Head Office', 'Iplex', 'Oct 22, 2025 9:18 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086952908x322218727204981900', 'AC Whalan HO', NULL, NULL, NULL, 'Head Office', 'AC Whalan', 'Oct 22, 2025 9:19 am', 'Dec 17, 2025 12:36 pm'),
    ('1761087047254x339529723669156350', 'Craigieburn', '260 Hume Hwy, Craigieburn VIC 3064, Australia', 'craigieburn@flexifam.com.au', '0392221023', 'Branch', 'Iplex', 'Oct 22, 2025 9:20 am', 'Dec 17, 2025 12:36 pm'),
    ('1761793459196x107784189614179790', 'Western Corridor Water HO', '92 Pier St, Altona VIC 3018, Australia', NULL, NULL, 'Head Office', 'Greater Western Water', 'Oct 30, 2025 1:34 pm', 'Dec 17, 2025 12:36 pm'),
    ('1761793545532x881861001819682700', 'Altona Depot', '92 Pier St, Altona VIC 3018, Australia', 'altona@wcw.com.au', '0382119000', 'Branch', 'Service Stream', 'Oct 30, 2025 1:35 pm', 'Feb 25, 2026 3:52 pm'),
    ('1763935927036x806272432390808300', 'Sandringham Depot', '135 Bay Rd, Sandringham VIC 3191, Australia', 'sandringham@sbw.com.au', '0417225364', 'Branch', 'South East Water', 'Nov 24, 2025 8:42 am', 'Mar 5, 2026 1:59 pm'),
    ('1763947054845x316777097792384700', 'Northern Plains Water HO', '415 Sydney Rd, Brunswick VIC 3056, Australia', NULL, NULL, 'Head Office', 'Yarra Valley Water', 'Nov 24, 2025 11:47 am', 'Dec 17, 2025 12:36 pm'),
    ('1763947512326x484055246185466300', 'Brunswick Depot', '415 Sydney Rd, Brunswick VIC 3056, Australia', 'brunswick@npw.com.au', '0392173157', 'Branch', 'Yarra Valley Water', 'Nov 24, 2025 11:55 am', 'Dec 17, 2025 12:36 pm'),
    ('1765939350177x506325810554297800', 'Preston Depot', '220 High St, Preston VIC 3072, Australia', 'preston@npw.com.au', '0391234120', 'Branch', 'Yarra Valley Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350276x920244875288652700', 'Coburg Depot', '180 Bell St, Coburg VIC 3058, Australia', 'coburg@npw.com.au', '0391234130', 'Branch', 'Yarra Valley Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350400x109977195786807200', 'Ringwood Depot', '171 Maroondah Hwy, Ringwood VIC 3134, Australia', 'ringwood@erw.com.au', '0391234220', 'Branch', 'SA Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350490x950893078062042400', 'Wantirna Depot', '249 Stud Rd, Wantirna South VIC 3152, Australia', 'wantirna@erw.com.au', '0391234230', 'Branch', 'SA Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350637x658523785870722000', 'Cheltenham Depot', '123 Nepean Hwy, Parkdale VIC 3195, Australia', 'cheltenham@sbw.com.au', '0391234330', 'Branch', 'South East Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350794x793349053470690400', 'Sunshine Depot', '324 Hampshire Rd, Sunshine VIC 3020, Australia', 'sunshine@wcw.com.au', '0391234420', 'Branch', 'Service Stream', 'Dec 17, 2025 1:12 pm', 'Feb 26, 2026 2:14 pm'),
    ('1765939350903x765370684887632000', 'Werribee Depot', '57 Watton St, Werribee VIC 3030, Australia', 'werribee@wcw.com.au', '0391234430', 'Branch', 'Greater Western Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm')
)
INSERT INTO staging.company_branches_raw (
  bubble_id,
  company_bubble_id,
  branch_name,
  company_level,
  email,
  phone,
  address_line1,
  created_at,
  updated_at
)
SELECT
  r.bubble_id,
  c.bubble_id,
  r.branch_name,
  r.company_level,
  r.branch_email,
  r.branch_phone,
  r.branch_address,
  r.created_at,
  r.updated_at
FROM rows_data r
LEFT JOIN staging.companies_raw c
  ON c.company_name = r.parent_company_name
ON CONFLICT (bubble_id) DO UPDATE
SET
  company_bubble_id = EXCLUDED.company_bubble_id,
  branch_name = EXCLUDED.branch_name,
  company_level = EXCLUDED.company_level,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  address_line1 = EXCLUDED.address_line1,
  created_at = EXCLUDED.created_at,
  updated_at = EXCLUDED.updated_at;


-- ============================================
-- Migration: 007_transform_company_branches_to_public.sql
-- ============================================
-- Transform staged Bubble company branches into public.company_branches

INSERT INTO public.company_branches (
  id,
  created_at,
  updated_at,
  company_id,
  branch_name,
  company_level,
  email,
  phone,
  address_line1,
  address_line2,
  city,
  state,
  postcode,
  country,
  latitude,
  longitude
)
SELECT
  staging.uuid_from_text('company_branches', r.bubble_id),
  coalesce(staging.to_timestamptz(r.created_at), now()),
  coalesce(staging.to_timestamptz(r.updated_at), now()),
  staging.uuid_from_text('companies', r.company_bubble_id),
  btrim(r.branch_name),
  CASE
    WHEN lower(coalesce(r.company_level, '')) = 'head office' THEN 'head_office'::company_level
    WHEN lower(coalesce(r.company_level, '')) = 'head_office' THEN 'head_office'::company_level
    ELSE 'branch'::company_level
  END,
  nullif(btrim(r.email), ''),
  nullif(btrim(r.phone), ''),
  nullif(btrim(r.address_line1), ''),
  nullif(btrim(r.address_line2), ''),
  nullif(btrim(r.city), ''),
  nullif(btrim(r.state), ''),
  nullif(btrim(r.postcode), ''),
  nullif(btrim(r.country), ''),
  staging.to_numeric(r.latitude),
  staging.to_numeric(r.longitude)
FROM staging.company_branches_raw r
WHERE r.bubble_id IS NOT NULL
  AND r.company_bubble_id IS NOT NULL
  AND btrim(coalesce(r.branch_name, '')) <> ''
  AND EXISTS (
    SELECT 1 FROM public.companies c
    WHERE c.id = staging.uuid_from_text('companies', r.company_bubble_id)
  )
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  company_id = EXCLUDED.company_id,
  branch_name = EXCLUDED.branch_name,
  company_level = EXCLUDED.company_level,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  address_line1 = EXCLUDED.address_line1,
  address_line2 = EXCLUDED.address_line2,
  city = EXCLUDED.city,
  state = EXCLUDED.state,
  postcode = EXCLUDED.postcode,
  country = EXCLUDED.country,
  latitude = EXCLUDED.latitude,
  longitude = EXCLUDED.longitude;


-- ============================================
-- Migration: 008_import_products_raw_seed.sql
-- ============================================
-- Bubble CSV import: products -> staging.gw_products_raw
-- Source file: export_All-PRODUCTS--_2026-04-02_00-02-12.csv

INSERT INTO staging.gw_products_raw (
  bubble_id,
  name,
  description,
  brand,
  family,
  manufacturer,
  sort,
  comments,
  type_bubble_id,
  category_bubble_id,
  group_bubble_id,
  dn_primary,
  dn_secondary,
  od_mm,
  od_start,
  od_end,
  offtake_dn,
  offtake_mm,
  length_mm,
  weight_kg,
  turns_to_close,
  range,
  range1_min,
  range1_max,
  end_type,
  pressure,
  flange_type,
  flanges,
  coating,
  liner,
  seat,
  stem,
  disc,
  wedge,
  seal,
  closure,
  bypass,
  barrel,
  offset_type,
  top_mount,
  angle,
  condition,
  location,
  sale_type,
  is_archived,
  created_at,
  updated_at
)
VALUES
  ('1740630418082x958611279308431600', '100 x 32 GM Tapping Saddle', '100 x 32 GM Tapping Saddle', NULL, NULL, NULL, '- 4005 - 3000 - 100', NULL, 'Clamp', 'Tapping Saddle', 'Gunmetal', 'DN100', 'DN032', NULL, '122', '122', 'DN032', NULL, '200', NULL, NULL, NULL, '122', '122', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Sydney NSW', 'Variable Quantity', 'yes', 'Feb 27, 2025 2:56 pm', 'Jul 15, 2025 12:44 pm'),
  ('1740632219686x641089828896374800', '200 x 32 GM Tapping Saddle', '200 x 32 GM Tapping Saddle', NULL, NULL, NULL, '- 4005 - 3000 - 200', NULL, 'Clamp', 'Tapping Saddle', 'Gunmetal', 'DN200', 'DN032', NULL, '232', '232', 'DN032', NULL, NULL, NULL, NULL, NULL, '232', '232', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Sydney NSW', 'Variable Quantity', 'yes', 'Feb 27, 2025 3:27 pm', 'Mar 10, 2026 3:41 pm'),
  ('1740706015876x436474249215213600', '355mm S/Bend 45deg-Poly PE100 SDR17', '355mm S/Bend 45deg-Poly PE100 SDR17', NULL, NULL, NULL, '- 2001 - 2000 -', NULL, 'Fitting', 'PE 100', 'Bend', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR17 - PN10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, 'Sydney NSW', 'Whole Quantity', 'yes', 'Feb 28, 2025 11:56 am', 'Mar 10, 2026 3:41 pm'),
  ('1741147989109x712002709632843800', '100mm Ductile Iron Soc/Sp Pipe Length Cement Lined SealCoat 5.5m', '100mm Ductile Iron Soc/Sp Pipe Length Cement Lined SealCoat 5.5m', NULL, NULL, NULL, '- 2000 - 5000 - 100', 'Internal Seal Coat/ External Bitumen Coat', 'Pipe', 'Ductile Iron', 'Seal Coat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SC', 'PN35', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Good Condition - Stored Outdoors', 'Regional NSW', 'Variable Quantity', 'yes', 'Mar 5, 2025 2:43 pm', 'Mar 10, 2026 3:41 pm'),
  ('1741148386400x527055074247835650', '355 x 160mm B/W Con Red-Poly PE100 SRD17', '355 x 160mm B/W Con Red-Poly PE100 SRD17', NULL, NULL, NULL, '- 2001 - 2003 -', 'Butt Weld ends Concentric Reducer
AS4129... i DIDN''T REALISE YOU CAN SELECT MULTIPLE OPTIONS OPTIONS IN THE ONE FIELD IN THE SECOND COLUMN WIHICH IS GREAT', 'Valve', 'PE 100', 'Connector', 'DN350', NULL, NULL, '355', NULL, NULL, NULL, NULL, '20', NULL, NULL, NULL, NULL, NULL, 'SDR17 - PN10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Good Condition - Stored Outdoors', 'Regional NSW', 'Whole Quantity', 'yes', 'Mar 5, 2025 2:49 pm', 'Mar 10, 2026 3:41 pm'),
  ('1741749425565x595152904418492400', 'DI Fitting DN80 Flanged Tee with DN80 Offtake', 'DI Fitting DN80 Flanged Tee with DN80 Offtake', NULL, NULL, 'NIBF', '- 2000 - 2001 - 100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, '15', NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Melbourne VIC', 'Whole Quantity', 'no', 'Mar 12, 2025 1:47 pm', 'Mar 10, 2026 3:41 pm'),
  ('1743573414056x908249900163094400', '630 x 280mm B/W Red Tee-Poly T/E SDR17', '630 x 280mm B/W Red Tee-Poly T/E SDR17', NULL, NULL, 'ADVANCED PIPING SYSTEMS PTY LTD', '- 2001 - 2001 -', NULL, 'Fitting', 'PE 100', 'Tee', NULL, '280mm', NULL, NULL, NULL, '280mm', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR17 - PN10', 'AS2129 E', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Regional QLD', 'Variable Quantity', NULL, 'Apr 2, 2025 4:26 pm', 'Mar 10, 2026 3:41 pm'),
  ('1743640890979x789697503796920300', '450mm Equal Tee c/w Chamf Stubs and T/E rings', '450mm Equal Tee c/w Chamf Stubs and T/E rings', NULL, NULL, NULL, '- 2001 - 2001 -', NULL, 'Fitting', 'PE 100', 'Tee', NULL, 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR17 - PN10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Regional QLD', 'Variable Quantity', 'no', 'Apr 3, 2025 11:11 am', 'Mar 10, 2026 3:41 pm'),
  ('1743641263786x671396381316087800', '355mm Sweep 80deg SDR11-993mm End H/Back', '355mm Sweep 80deg SDR11-993mm End H/Back', NULL, NULL, 'Australian Poly Specialists', '- 2001 - 2000 -', NULL, 'Fitting', 'PE 100', 'Bend', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '80 deg.', NULL, 'Regional QLD', 'Variable Quantity', 'no', 'Apr 3, 2025 11:17 am', 'Mar 10, 2026 3:41 pm'),
  ('1743641423583x405174312222326800', '450mm Bend 90deg-Poly PE100 SDR21', '450mm Bend 90deg-Poly PE100 SDR21', NULL, NULL, 'Fusion Plast Australia', '- 2001 - 2000 -', NULL, 'Fitting', 'PE 100', 'Bend', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 11:20 am', 'Mar 10, 2026 3:41 pm'),
  ('1743641655641x677300293010194400', '250mm B/W Elbow 90deg-Poly PE100 SDR11', '250mm B/W Elbow 90deg-Poly PE100 SDR11', NULL, NULL, NULL, '- 2001 - 2000 -', NULL, 'Fitting', 'PE 100', 'Bend', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 11:24 am', 'Mar 10, 2026 3:41 pm'),
  ('1743642014081x284126976302383100', '450mm  B/Fly Valve Lugged T/E Gear PN10', '450mm  B/Fly Valve Lugged T/E Gear PN10', NULL, NULL, NULL, '- 1001 - 1004 - 450', NULL, 'Valve', 'Butterfly Valve', 'Lugged', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PN10', 'AS2129 E', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'GEARBOX', NULL, NULL, 'Regional QLD', 'Variable Quantity', 'no', 'Apr 3, 2025 11:30 am', 'Mar 10, 2026 3:41 pm'),
  ('1743642363610x641632031091720200', '700mm B/Fly Valve Wafer Gear Op', '700mm B/Fly Valve Wafer Gear Op', NULL, NULL, NULL, '- 1001 - 1003 - 700', NULL, 'Valve', 'Butterfly Valve', 'Wafer', 'DN700', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'GEARBOX', NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 11:36 am', 'Mar 10, 2026 3:41 pm'),
  ('1743642868450x784153407958024200', '150mm Double Flg T/E B/Fly Valve GO', '150mm Double Flg T/E B/Fly Valve GO', NULL, NULL, NULL, '- 1001 - 1002 - 150', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN14', 'AS2129 E', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'GEARBOX', NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 11:44 am', 'Mar 10, 2026 3:41 pm'),
  ('1743643452312x937097677916602400', '300mm FL/FL Sluice Valve ACC (Table E) Resilient Seat', '300mm FL/FL Sluice Valve ACC (Table E) Resilient Seat', 'Daemco', NULL, NULL, '1000 - 1000 - 1000 - 300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 11:54 am', 'Mar 10, 2026 3:41 pm'),
  ('1743644154673x838067126402023400', '100mm Ductile Iron Soc/Sp Pipe Length Cement Lined SealCoat', '100mm Ductile Iron Soc/Sp Pipe Length Cement Lined SealCoat', 'Daemco', NULL, 'Jindal Saw', '- 2000 - 5000 - 100', NULL, 'Pipe', 'Ductile Iron', 'Seal Coat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SC RRJ', 'PN35', NULL, NULL, 'ZN/AL - Zinc Alloy', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Good Condition - Stored Outdoors', 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 12:05 pm', 'Mar 10, 2026 3:41 pm'),
  ('1743651247916x744904243611959300', '225 Gibault 240-269 S/S Bolts', '225 Gibault 240-269 S/S Bolts', NULL, NULL, 'Derwent', '3000 - 3000 - 3000 - 225', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN225', NULL, NULL, '240', '264', NULL, NULL, NULL, NULL, NULL, NULL, '240', '264', NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 2:04 pm', 'Mar 10, 2026 3:41 pm'),
  ('1743651443029x342627103099846660', '100 FL/SP Connector', '100 FL/SP Connector', 'Daemco', NULL, NULL, '- 2000 - 2003 - 100', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 2:07 pm', 'Mar 10, 2026 3:41 pm'),
  ('1743651630299x806565904938172400', '100 x 100 Soc/Soc/Soc Tee', '100 x 100 Soc/Soc/Soc Tee', NULL, NULL, 'NIBF', '- 2000 - 2001 - 100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Regional NSW', 'Variable Quantity', 'no', 'Apr 3, 2025 2:10 pm', 'Mar 10, 2026 3:41 pm'),
  ('1747284672544x777452982412509200', 'FLG/SPIG Connector 450 PN35', 'FLG/SPIG Connector 450 PN35', 'AVK', 'Fittings AS2280', 'NIBF', '- 2000 - 2003 - 450', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, '80', NULL, NULL, NULL, NULL, 'FL-SP', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'New Condition', 'Regional QLD', 'Whole Quantity', 'no', 'May 15, 2025 2:21 pm', 'Mar 10, 2026 3:41 pm'),
  ('1748244470740x501910227583762400', 'DN225 Straight Coupling SS', 'DN225 Straight Coupling SS', NULL, NULL, 'Derwent', '3000 - 3000 - 3000 - 225', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN225', NULL, NULL, '210', '245', NULL, NULL, '250', '22', NULL, NULL, '210', '245', NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, 'New Condition', 'Regional VIC', 'Whole Quantity', 'no', 'May 26, 2025 4:57 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817526x562345519062175550', '50 SDR21 PN8 PE100 Blue Stripe 150m', '50 SDR21 PN8 PE100 Blue Stripe 150m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '150', '55.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817528x637124244237570200', '50 SDR21 PN8 PE100 Blue Stripe 300m', '50 SDR21 PN8 PE100 Blue Stripe 300m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '300', '110', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817529x108344699872980450', '63 SDR21 PN8 PE100 Blue Stripe 100m', '63 SDR21 PN8 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '100', '58.1', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817529x448909138469394370', '63 SDR21 PN8 PE100 Blue Stripe 200m', '63 SDR21 PN8 PE100 Blue Stripe 200m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '200', '115.8', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817530x907573760023711100', '75 SDR21 PN8 PE100 Blue Stripe 200m', '75 SDR21 PN8 PE100 Blue Stripe 200m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-075', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD075', NULL, NULL, NULL, NULL, '200', '165.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR21 - PN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817531x288893201988445800', '50 SDR17 PN10 PE100 Blue Stripe 150m', '50 SDR17 PN10 PE100 Blue Stripe 150m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '150', '68.2', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR17 - PN10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817538x794130994759943000', '63 SDR17 PN10 PE100 Blue Stripe 100m', '63 SDR17 PN10 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '100', '72.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR17 - PN10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817539x519299663882555300', '50 SDR13.6 PN12.5 PE100 Blue Stripe 50m', '50 SDR13.6 PN12.5 PE100 Blue Stripe 50m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '50', '27.58', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817539x792997898878123000', '50 SDR13.6 PN12.5 PE100 Blue Stripe 150m', '50 SDR13.6 PN12.5 PE100 Blue Stripe 150m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '150', '82.47', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817540x406971592394868900', '63 SDR13.6 PN12.5 PE100 Blue Stripe 6m', '63 SDR13.6 PN12.5 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '6', '5.29', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817543x220710320188108450', '63 SDR13.6 PN12.5 PE100 Blue Stripe 50m', '63 SDR13.6 PN12.5 PE100 Blue Stripe 50m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '50', '44.1', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817544x666386956054588800', '63 SDR13.6 PN12.5 PE100 Blue Stripe 100m', '63 SDR13.6 PN12.5 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '100', '87.93', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817545x539317246122125200', '90 SDR13.6 PN12.5 PE100 Blue Stripe 12m', '90 SDR13.6 PN12.5 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-090', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD090', NULL, NULL, NULL, NULL, '12', '21.51', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817545x842429074315155700', '75 SDR13.6 PN12.5 PE100 Blue Stripe 100m', '75 SDR13.6 PN12.5 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-075', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD075', NULL, NULL, NULL, NULL, '100', '124.48', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817546x547168710114066100', '90 SDR13.6 PN12.5 PE100 Blue Stripe 100m', '90 SDR13.6 PN12.5 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-090', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD090', NULL, NULL, NULL, NULL, '100', '180', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817547x727352826012563500', '110 SDR13.6 PN12.5 PE100 Blue Stripe 12m', '110 SDR13.6 PN12.5 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-110', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD110', NULL, NULL, NULL, NULL, '12', '31.8', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817549x346212374007344830', '125 SDR13.6 PN12.5 PE100 Blue Stripe 12m', '125 SDR13.6 PN12.5 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-125', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD125', NULL, NULL, NULL, NULL, '12', '40.8', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817549x453163502805418200', '110 SDR13.6PN12.5 PE100 Blue Stripe 100m', '110 SDR13.6PN12.5 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-110', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD110', NULL, NULL, NULL, NULL, '100', '266.4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817550x911359402316676500', '125 SDR13.6PN12.5 PE100 Blue Stripe 100m', '125 SDR13.6PN12.5 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-125', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD125', NULL, NULL, NULL, NULL, '100', '341.91', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817551x191283286127482900', '180 SDR13.6 PN12.5 PE100 Blue Stripe 12m', '180 SDR13.6 PN12.5 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-180', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD180', NULL, NULL, NULL, NULL, '12', '85.38', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR13.6 - PN12.5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817554x910627877144046000', '50 SDR11 PN16 PE100 Blue Stripe 6m', '50 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '6', '4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817555x681566308384180500', '50 SDR11 PN16 PE100 Blue Stripe 50m', '50 SDR11 PN16 PE100 Blue Stripe 50m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '50', '33.6', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817556x633563495280054700', '63 SDR11 PN16 PE100 Blue Stripe 6m', '63 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '6', '6.4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817556x759266438534973200', '50 SDR11 PN16 PE100 Blue Stripe 150m', '50 SDR11 PN16 PE100 Blue Stripe 150m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-050', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD050', NULL, NULL, NULL, NULL, '150', '100.4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817557x233116192633689100', '63 SDR11 PN16 PE100 Blue Stripe 50m', '63 SDR11 PN16 PE100 Blue Stripe 50m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '50', '53.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817558x798242077052699800', '75 SDR11 PN16 PE100 Blue Stripe 6m', '75 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-075', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD075', NULL, NULL, NULL, NULL, '6', '9', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817558x824223910743380900', '63 SDR11 PN16 PE100 Blue Stripe 100m', '63 SDR11 PN16 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-063', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD063', NULL, NULL, NULL, NULL, '100', '106.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817560x405050574980407400', '90 SDR11 PN16 PE100 Blue Stripe 100m', '90 SDR11 PN16 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-090', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD090', NULL, NULL, NULL, NULL, '100', '214.9', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817560x498205493778925500', '90 SDR11 PN16 PE100 Blue Stripe 6m', '90 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-090', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD090', NULL, NULL, NULL, NULL, '6', '12.9', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817561x193582501308695580', '110 SDR11 PN16 PE100 Blue Stripe 6m', '110 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-110', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD110', NULL, NULL, NULL, NULL, '6', '19.2', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817563x323489688331967800', '110 SDR11 PN16 PE100 Blue Stripe 12m', '110 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-110', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD110', NULL, NULL, NULL, NULL, '12', '38.5', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817564x602753808033448700', '110 SDR11 PN16 PE100 Blue Stripe 100m', '110 SDR11 PN16 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-110', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD110', NULL, NULL, NULL, NULL, '100', '320.4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817565x943731334537336600', '125 SDR11 PN16 PE100 Blue Stripe 6m', '125 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-125', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD125', NULL, NULL, NULL, NULL, '6', '24.9', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817566x102683835486882640', '125 SDR11 PN16 PE100 Blue Stripe 12m', '125 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-125', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD125', NULL, NULL, NULL, NULL, '12', '50', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817566x976246603870360300', '125 SDR11 PN16 PE100 Blue Stripe 100m', '125 SDR11 PN16 PE100 Blue Stripe 100m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-125', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD125', NULL, NULL, NULL, NULL, '100', '416.3', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817567x827827237688760600', '160 SDR11 PN16 PE100 Blue Stripe 12m', '160 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-160', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD160', NULL, NULL, NULL, NULL, '12', '81.6', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817568x172037961917421500', '180 SDR11 PN16 PE100 Blue Stripe 6m', '180 SDR11 PN16 PE100 Blue Stripe 6m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-180', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD180', NULL, NULL, NULL, NULL, '6', '51.6', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817568x330633839248141800', '180 SDR11 PN16 PE100 Blue Stripe 12m', '180 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-180', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD180', NULL, NULL, NULL, NULL, '12', '103.5', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817569x523998259818248450', '250 SDR11 PN16 PE100 Blue Stripe 12m', '250 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-250', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD250', NULL, NULL, NULL, NULL, '12', '198.4', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817570x575917751499029000', '280 SDR11 PN16 PE100 Blue Stripe 12m', '280 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-280', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD280', NULL, NULL, NULL, NULL, '12', '248.7', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817861x796539828332077700', '315 SDR11 PN16 PE100 Blue Stripe 12m', '315 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-315', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD315', NULL, NULL, NULL, NULL, '12', '316', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1753430817862x872219846235796000', '355 SDR11 PN16 PE100 Blue Stripe 12m', '355 SDR11 PN16 PE100 Blue Stripe 12m', 'Vinidex', NULL, 'Vinidex', '5000-2001-5002-355', NULL, 'Pipe', 'PE 100', 'Blue Stripe', NULL, NULL, 'OD355', NULL, NULL, NULL, NULL, '12', '401', NULL, NULL, NULL, NULL, 'PE-PE', 'SDR11 - PN16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Jul 25, 2025 5:36 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971872x852895806683961900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971875x305400690802244400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971879x694778441810563800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971890x162155808564597100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971893x871034301745532900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971898x811899495307630800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971901x647460804666406800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971907x853363346210711500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971911x273335199679776160', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971914x499453385505133060', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971919x520626986506635300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971923x648913354682037000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971926x778637557338262000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971938x274412512761154080', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971941x638379758791481200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971945x989513885236223100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971948x562616960871100700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971951x743494904313064100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971966x618496313400279200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971969x871116382011304600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971973x410110441829280900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971976x147890778533595900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971979x425563351166219140', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971982x738344186992724400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971984x122473812981744420', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971986x546187420166113400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971989x663231758985189500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971991x902448149917692200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971994x740386677121880300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360971996x527833872857635500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972009x449316820706287900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972012x715078802476361000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972014x390701061280041040', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972017x174259849625838940', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972022x262463259359586140', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972025x310783639614231800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972028x437184737682613900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972030x760264383054941200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972033x892012391736464900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972035x639887275738083600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972549x634787799787111700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972552x735987279345469800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972558x159630367512407780', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972562x361872695293186300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972564x195905241345569760', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972568x596550460066001400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972570x789878532589574300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972573x342174770823592060', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972576x788774464272948000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972578x177793794769885300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972591x240755654793234370', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972609x653589175060786700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972612x727782206365358100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972615x845629783997187100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972617x795503214058543800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972626x318600252088465660', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972629x448240202900771500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972632x109918388927202180', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972636x785741388290085000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972639x286163375519621800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972642x138039484122960420', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972644x631423290639653800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972647x727051165337328600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972650x824264677460342400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972652x332633430936941200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972657x660099999542263800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972659x346837855355387260', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972663x742270940486049400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972666x264246071207508540', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972679x561027320617787400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972682x150022163254077250', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972685x997715036651605000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972688x251983475660460200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972692x837363888376051100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360972694x808816832407174800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973232x104769201295775710', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973238x483017241689938750', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973240x280287522222351550', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973248x674348421754869900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973251x758994002448038700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973256x704900843373490400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973258x286186367030883970', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973263x420650646414581200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973277x408129605410539200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973279x708603534103633700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973283x913933202727354600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973285x409755545629574300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973288x193563185921678880', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973290x378460910888143170', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973293x488028309076638850', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973296x875533296257928600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973298x919701330082261900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973301x570720863197026400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973305x914222550898136300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973307x207543783044230600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973310x102342139298638340', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973312x948589265547954400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973315x369522656541178900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973317x684561731032888700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973322x283252802279554850', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973324x892808200419201500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-400', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973342x755067191837306600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973345x598332235486286600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973347x627555128548974000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973350x950599049598790700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973353x937813676551579300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973355x801932520491368100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973358x120250287150718720', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973360x853078731724455000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973364x654900239336822100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973366x228903207632446200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973370x146812167331245700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973372x275147073100914240', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973387x669226996629044240', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360973389x605155540764852100', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974131x405255768328890900', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974133x169015893026717820', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974139x148190255353863200', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974142x331813648974618800', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974154x510448345274681100', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974156x895721538655172000', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974165x110853945118572380', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974167x841155960964420000', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974174x994304924552719600', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974177x921989257414653000', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974185x156279444006084400', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974187x912899645742673300', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974192x878242424814593300', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974195x441057532606912830', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974203x482076174445712060', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974205x448341606416931460', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974210x101202850426920240', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974212x348974179440417700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974217x754888710166769700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974219x436794156869209540', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974225x672430716593360500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974228x472697808277189100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974442x751302837085814500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974445x552687330100363200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974448x417029934326655940', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974450x372544316449962000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974452x256745154109914800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974455x227106936314227500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974457x990123000495739800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974461x226510807134892480', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974467x297632385212136960', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974470x521561170877846700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974479x383806742012446460', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-500', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974481x545232621172771840', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974485x480484540120039040', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974487x211121091373910340', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974505x647159368001983900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974508x953618513206977700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974510x128033571546533710', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974513x992297430933426700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974949x862168734840816000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974957x344862423075304300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974962x269179552835805860', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-450', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974965x382709799962628800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974969x944689967012491500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-600', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14/F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974972x297006446831514560', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-750', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974986x629051967441830900', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974988x519753118754935100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974991x295849852139810300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974993x337656092252678800', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974997x957790214397366700', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360974999x188347553958158500', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975004x376352029559364100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975006x787274313111934800', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975009x153873986896156500', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975012x935143590692656100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975018x190126179034442620', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975021x128778534094893040', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975028x283641757996485150', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975031x364828517227232960', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975049x757907633815859700', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975051x858259295628668300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975057x518976033575863740', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975060x558160061586651300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975064x313782000703096450', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975066x594325798239305300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975070x711159530428311400', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975072x671934264746118400', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975078x823627098635282300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975080x946958095539172100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975087x586520140681510700', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975090x230024114294271400', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975092x338551995548092900', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975095x320078997743735040', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975108x784566439406580100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975111x656292228589491000', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975116x654482219061784700', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975119x391158630918871940', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975122x529202956463636900', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975124x720768555060788500', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975548x434397881963959100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975550x923379605051788200', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975553x559652374485395840', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975556x537549737484175100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975559x975535630897954800', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975561x114160469314420260', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975564x144587606902738300', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975566x848487005125680100', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, SPIGOT, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975580x694280949251558000', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975583x403716906051589950', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975586x205292225540112160', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975589x181939684440309600', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975592x493901895558839900', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975594x867833442421661800', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975598x458961094585800060', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975601x610284473526244500', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975604x186571878832710660', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975606x258894384968976000', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975614x594599656816274800', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975616x239337061114003100', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975650x588062411282800500', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975658x942741216928232000', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975664x340479501185033200', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975671x219795559918672960', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975674x621769429566219300', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975679x548523088459861500', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975682x719660838825706900', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975689x955660362909473800', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975694x246035036864050500', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975698x141891739840733330', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975703x185460252100103200', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975708x563143563372973760', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975723x952665327242371300', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975727x324574351791122370', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975731x303830495659129540', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975741x758049710128255200', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975746x684735194086612900', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975749x492168315096572800', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975754x318269552572048450', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 94-97', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360975761x676685372421509000', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'DP Nom OD: 88.7-89.1', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976294x281269420554900450', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 120-123', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976297x206877225203528260', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'DP Nom OD: 114-114.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976300x548983566693462600', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 175-178', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976303x599434629568522900', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGE/SOCKET, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'DP Nom OD: 160-160.5', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976307x929253455304465500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-800', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN800', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976309x482273466829595400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-900', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976313x647631440806905200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-1000', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976315x590904669386581400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-800', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN800', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976319x509705508329092200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-900', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976321x720115376378762900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-1000', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976326x356013526611444800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-800', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN800', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976329x868685362245635500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-900', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976331x554258827415087500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-1000', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976333x943806962162378600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-800', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN800', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976336x729762169851162200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-900', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976338x368256876857469000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-1000', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976341x495144105278564540', '50 GATE VALVE, RESILIENT SEAT, OS&Y, FLANGED, B5, PN16, CC', '50 GATE VALVE, RESILIENT SEAT, OS&Y, FLANGED, B5, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976343x533633708576695360', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976360x775990963898516700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976363x520234939563457340', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976366x553205752611434900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976368x250544860501851420', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976372x763399965513780900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976374x594788919278022000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976377x545382414692859400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976379x567820919341219600', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976383x342474539264797200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976386x640801112611720800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976389x173257287325711000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976391x836506812123243400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976394x651201508570400400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976397x492208406099328830', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976401x850703714033974700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976403x343318017300935200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976415x420382650183732200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976418x785532799411987200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976422x630602081666294800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976424x695522203503325700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, ACC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976428x428048746697970750', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976430x529086726357971260', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976656x969573793408054800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976658x350549313332158200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976678x438677834559255230', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976680x793946279148498800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976687x212377630892669700', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976690x926354717432295000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976695x845329952755122200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976698x539415586873330560', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976700x276857808977277950', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN25, CC', NULL, NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN25', 'AS2129 F', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'OS&Y', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976712x538171317118179200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976715x498464481802285200', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976717x167278365797885800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976720x606963015234840800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976729x239762703056737540', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976732x364972746198998900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976734x789311369007375000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976736x674278604716538300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976746x469369369105815000', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976748x702425178152609200', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976751x676600086640865700', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976754x537828364487815500', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976757x435523344249735300', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976759x631750957667572400', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976762x530120036175443650', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976768x736285762383430900', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976770x610916534498854300', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976775x613733347899018600', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976777x889792704056737300', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976780x256888234423597880', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976783x713623205160833200', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976789x711052007281242500', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976791x379095425489361700', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976794x289055898298318000', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976796x780986062770035600', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976799x591293823582290000', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976801x465372580837054140', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976803x514816569031300700', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976806x274134378989888670', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976808x777695998738436500', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE GRIP, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE GRIP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360976824x987497508390908300', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360977451x829308211783641900', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:41 pm'),
  ('1756360977453x771406592027465700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977458x761964529422251900', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977460x117394494004015700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977465x468171714295658750', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977467x464418607983663000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977471x457161599869670340', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977473x133980766695856560', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977475x558275920191780160', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977483x852683541226779900', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977488x285914036933641020', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977491x126066833490938500', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977494x806769168720020700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977497x248912475578301000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977500x400011729142572860', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977502x802079269914746800', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977508x240899036918339260', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977511x657333772967609500', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977513x477481119249095740', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977520x471386183501313100', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977526x394694651493241660', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977541x824513065443952800', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977546x545536420181381250', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977550x114851149668093730', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977553x959858106201277200', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977559x552391600514164030', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977561x790951174791563000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977563x977541503815801700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977566x199882091952827900', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360977568x265288298256296740', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978903x215138148337560060', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978906x846617692913973000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978909x628069795380708400', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978912x618524181724557000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978914x493565351129097400', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978917x113528846351276910', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978919x625721784026675700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978922x585062284476511200', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978924x633355548672879500', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978927x530572826345143230', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978936x487767404832284400', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978938x716269489732494000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978942x196075071762730000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10/F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978962x831755846988891000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978964x233944098914063740', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978968x949578601209177100', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978971x726874059170503800', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978986x290652488879081600', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978989x449896098184111360', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360978998x335449391176027900', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979010x724436055147570600', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979012x827704691060296300', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979018x306822804639173250', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979020x592944244802655000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979023x158107223321529700', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', 'Pipe DN: 90', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979026x206703681308377340', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-100', 'Pipe DN: 110', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979029x700153096735930400', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 125', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979031x853150032847240000', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-125', 'Pipe DN: 140', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN125', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979035x966240016028499500', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 160', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979037x138596196761540780', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-150', 'Pipe DN: 180', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979041x696431080897348400', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 200', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979043x202692164778760740', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', 'Pipe DN: 225', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979046x120007781572483380', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 250', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979048x728895973304231600', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-250', 'Pipe DN: 280', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979051x191832015864834560', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-300', 'Pipe DN: 315', 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979068x261375949766572640', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979071x574429724946578800', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979078x973674661657038600', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-065', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979080x659756208554068500', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, PE TAIL, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'PE TAIL', 'PN16', 'SDR11 PE100', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979350x476841150157180740', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979598x626013657373627440', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979605x184186738791367400', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979608x278302516252910900', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979613x490757695079582200', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979616x160816860385804000', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979619x902379384255354000', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979621x837277912179350300', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979640x765103897188642200', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979643x187578340867332830', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979647x166859587716672300', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979651x700040432156773600', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979656x580070074127070800', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979659x473719759871530800', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979662x662734182817632300', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979665x960081236980458100', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979679x833275300489421000', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979682x526321167131022400', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979686x715160387933051900', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979688x754207537232631300', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979692x472206772284677700', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979697x179281691530228660', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979701x859769757645977300', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979704x356240413484246100', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN35, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979718x766566081466518500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979721x778934525540546700', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979724x854535204167833900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979726x192716500254858750', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979731x286555856906265180', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979734x305704259804824770', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979740x186434064008362840', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979746x968062396324032300', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979749x319470899608029300', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979753x622599824140372500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979755x873060656098439300', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979758x421125183722321100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979763x924093468631813600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979766x600241683182811900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979783x270604316151681120', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979786x683031722803528800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360979789x258341386752035000', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980216x782036856070873500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980219x599254781477340500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980226x760287064335840800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F10', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980228x418259756153839200', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980234x691401130514582100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980236x288337433064952200', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980240x338967660822278460', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980242x334657874701853600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980252x737047714036357100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980254x793372265598506800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980260x610666970995244800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980262x621481982467854800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-375', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980266x335797956012333640', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-375', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980268x644646946301444600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-400', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980272x118330209059101630', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-400', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980274x951145275899161000', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-450', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980279x470935796771838400', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-450', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980281x539854943198829600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-500', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980285x909544783924680600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-500', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980287x932601194975562600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-600', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980293x222891878129313900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-600', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980295x105292374624654580', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-750', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980299x719658274703417200', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-750', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980301x328015881075906400', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-900', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980305x840734067580427500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-900', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980344x366678474000612600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-375', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980346x879655209574834700', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-375', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980351x165399989722942100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-400', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN100', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980353x496073137106552500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-400', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN100', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980358x899666893276404700', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-450', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980363x376976015424078200', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-450', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F14', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980365x686361055387127300', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-500', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980368x589249295149263000', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-500', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980371x958547210348257800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-600', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980373x701696015938490900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-600', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F16', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980376x324006686080290800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-1000', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980378x359775512148276860', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-1000', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980382x328721803989981950', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-750', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN150', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980384x836586459582807700', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-750', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN150', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980390x750337273864266200', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-900', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN200', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980882x637150145133421400', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-900', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN200', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980884x764806719700740000', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-1000', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', 'DN200', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980891x843944690461748600', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-1000', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', 'DN200', NULL, NULL, 'ISO F25', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980908x631233066558274800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980910x173940757044161120', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980914x195437974424296900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980917x856790794991596000', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980920x883058028755121300', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980923x342331547306742500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980925x149355003405438940', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'CC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980931x897375486532840100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-080', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980934x907174201753514800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-100', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980937x913518654347476500', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-150', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980939x455600435501653800', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-200', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980944x194165939804079360', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-225', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980946x881802723578597900', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-250', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360980950x825997823460810100', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', 'GATE VALVE, METAL SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1001-300', NULL, 'Valve', 'Gate Valve', 'Metal Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'HANDWHEEL', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981375x646831651979612700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-080', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981378x133939735185774510', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-100', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981381x457864040002828700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-150', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981387x407254973860145860', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-200', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981390x660471427334695000', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-225', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981392x257121573993675840', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-250', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981395x153238368041429300', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-300', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981398x671076134301681500', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-350', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN350', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981405x968702964600829600', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-400', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981407x494280236602060500', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-450', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981412x284084601679537300', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-500', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'GEARBOX', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981427x277413418521234700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-080', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981430x595163602221165400', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-100', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981433x332100311704796900', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-150', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981435x635488822944427760', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-200', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981441x575253972870436860', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-225', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981448x348695530227814300', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-250', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981451x568898786957082750', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-300', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981456x420727952064088500', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-350', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN350', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981459x555098930409693400', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-400', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981462x302293856070652740', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-450', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981464x756840468722617100', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-500', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'BARE SHAFT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981476x422105970166688260', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-080', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981930x859124017796467200', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-080', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'ACC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981935x902848757434313300', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-100', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981939x945575524359184100', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-100', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'ACC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981945x338349176197905200', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1001-1002-150', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'CC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360981951x317196486289495800', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-150', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', 'EPDM LOOSE', NULL, 'SS316', 'SS316', NULL, NULL, 'ACC', NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982080x801174509715659500', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-300', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982082x768251123551597700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-375', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982086x803430886983730600', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-400', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982088x876183022417975200', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-450', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982093x867228227559007500', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-500', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982100x292324989107772350', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-600', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982103x466702946549645700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-750', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982107x236278748790264220', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-900', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN900', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982109x325476029807420160', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-1000', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN1000', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982117x928896452110862700', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', 'BUTTERFLY VALVE, FLANGED, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1001-1002-1200', NULL, 'Valve', 'Butterfly Valve', 'Flanged', 'DN1200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'SERIES 13', NULL, 'DIN30677-2', NULL, 'SS4401', 'DUPLEX', NULL, 'DI', NULL, 'ACC', NULL, NULL, NULL, 'ACTUATOR FLANGE', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982130x927573463224398000', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-050', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982152x396349840136724500', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-050', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982169x363876585540761300', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-350', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN350', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982172x926241781574771700', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-400', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982176x621722187020350200', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-450', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982182x782768340326216200', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-500', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982184x987258055062339700', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-600', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'LEVER', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982196x488109791050329150', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-350', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN350', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982199x901972563309080700', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-400', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982203x299071087008397900', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-450', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982205x256545092783684770', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-500', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982209x585278735779653100', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', 'SWING CHECK VALVE, METAL SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1001-600', NULL, 'Valve', 'Swing Check Valve', 'Metal Seat', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982218x277421381886884700', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982221x112560824056991740', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982224x668539993902621300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982227x149301889291411740', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982230x475675574637797900', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982233x161762098051350560', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982255x110662203404661600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982258x897733765972499600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982265x394685701897641300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982268x829049615539236600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982271x178889754826732740', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'CLOSED BUSH', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982281x771653606228488800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982283x497580319152526100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982797x652976597188098700', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982801x732931840162424600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982803x111238122426632780', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982808x667880886318075900', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982824x485315697828320200', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982827x186924486967590100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982831x683125668587220500', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982834x814763139997057400', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982838x357813477978448300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982841x533551853610202000', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982846x349869492681489800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982850x994304957455720100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982852x931252026328639500', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982856x616259913471053800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982859x251324590835200860', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982864x610835487943368600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982866x945483103274954900', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982874x448234962933733600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982877x217741231220129200', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982881x684272883617493400', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982890x491627322897800960', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', 'Proximity switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'FREE ACTING', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982903x114968450836945300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982906x434352465177780800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982909x183422866525246430', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982912x972019656204869800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982915x881080891784946700', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982918x270555539107476540', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982929x691499932232989300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982932x434812941449669950', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982935x674436207900774100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982939x382057252624576900', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982942x954848407294199800', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', NULL, 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982944x705434117990096000', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-080', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982948x374501123662035900', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982950x875919824211728100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982956x907402317812492400', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982959x206869868799264740', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982963x370330272649955500', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982966x206412372543837600', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-100', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360982969x396217424714651100', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-150', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983220x513217639284052000', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-200', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983227x907968393519209300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-250', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983230x381437151780217300', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', 'SWING CHECK VALVE, RESILIENT SEAT, FLANGED, PN16', NULL, NULL, NULL, '1000-1003-1000-300', 'Limit switch and cam', 'Valve', 'Swing Check Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, 'LEVER & WEIGHT', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983247x168560932666081500', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-050', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983250x814313826463284500', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-065', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN065', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983252x762553837337394200', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-080', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983255x278202390169839400', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-100', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983259x422318894512422800', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-150', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983261x143022574308307550', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-200', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983263x988439286844886400', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-250', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983268x365594735535677440', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', 'BALL CHECK VALVE, NBR BALL, FLANGED, PN10', NULL, NULL, NULL, '1000-1004-1012-300', NULL, 'Valve', 'Ball Check Valve', 'NBR Ball', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN10', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983277x182353134393023140', 'HYDRANT, ISOLATION, FLANGED, PN16, CC', 'HYDRANT, ISOLATION, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1005-080', NULL, 'Valve', 'Hydrant', 'Isolation', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983279x608725727492776700', 'HYDRANT, ISOLATION, FLANGED, PN16, CC', 'HYDRANT, ISOLATION, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1005-100', NULL, 'Valve', 'Hydrant', 'Isolation', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983282x480380274125621300', 'HYDRANT, ISOLATION, FLANGED, PN16, ACC', 'HYDRANT, ISOLATION, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1002-1005-080', NULL, 'Valve', 'Hydrant', 'Isolation', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983284x255854016358216800', 'HYDRANT, ISOLATION, FLANGED, PN16, ACC', 'HYDRANT, ISOLATION, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1002-1005-100', NULL, 'Valve', 'Hydrant', 'Isolation', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983295x597281591733615400', 'HYDRANT, SA, FLANGED, PN16, CC', 'HYDRANT, SA, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1007-080', NULL, 'Valve', 'Hydrant', 'SA', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983307x806736055080730500', 'HYDRANT, WA, FLANGED, PN16, CC', 'HYDRANT, WA, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1008-100', NULL, 'Valve', 'Hydrant', 'WA', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983320x264907804294734370', 'HYDRANT, NT, FLANGED, PN16, CC', 'HYDRANT, NT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1009-080', NULL, 'Valve', 'Hydrant', 'NT', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983333x365063389938639940', 'HYDRANT, NZ SQUAT, FLANGED, PN16, CC', 'HYDRANT, NZ SQUAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1010-080', NULL, 'Valve', 'Hydrant', 'NZ Squat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983342x444490741149912600', 'HYDRANT, NZ TALL, FLANGED, PN16, CC', 'HYDRANT, NZ TALL, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1002-1011-080', NULL, 'Valve', 'Hydrant', 'NZ Tall', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983357x760565012220932900', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-080', NULL, 'Valve', 'Hydrant', 'Spring', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983360x941819152781587800', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-080', 'LILAC', 'Valve', 'Hydrant', 'Spring', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983363x915948492396498700', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-100', NULL, 'Valve', 'Hydrant', 'Spring', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983365x577787582081274100', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-100', 'LILAC', 'Valve', 'Hydrant', 'Spring', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983367x521945832319912640', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-100', NULL, 'Valve', 'Hydrant', 'Spring', 'DN080-100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983370x635409200967789800', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-100', 'LILAC', 'Valve', 'Hydrant', 'Spring', 'DN080-100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983547x491131163429712200', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '6 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983550x560124572779643600', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '6 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983558x303431244516969540', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '6 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983560x721826786309818000', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '6 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983564x641288776711808100', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '6 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983574x981074666652267000', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983586x215860902209139330', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983601x841935990806190100', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983603x168155883946024640', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983607x220778318125309570', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983610x728688199545846500', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983613x439702266186373440', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983616x730709247794459600', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360983622x424593500194355500', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984063x889537394711576600', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984066x352276411842445500', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984071x948085832120970400', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984073x639602495799810000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984082x533114541829954750', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984084x270792372512116200', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984090x106523974411886200', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984092x281723180651480840', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984096x918257351676498000', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984099x311980443062804800', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984105x686515616002172400', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984117x291768988349288000', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984119x871378108442351000', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984125x809911831458321200', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984127x469107345241010800', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984130x553672817995570100', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984132x498578016661432000', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984134x972354655596137600', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984138x596344014426941400', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984141x985326510571876100', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984144x434150447574278140', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984146x101430275822886660', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984155x125814485052477170', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984158x967326166425656300', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984170x853190366253331000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984184x164307771415714180', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984187x562752072592627400', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984190x839805415361681700', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984192x172415783073421000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984194x423513005817143940', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984199x988632297584833200', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984202x413864974952831800', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984204x897436384910486000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984206x455510158682126660', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984209x662136053616780700', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984211x373482407305419700', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984214x507081564423681500', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984216x206491102727150750', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984218x884465615906358100', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984221x779663093927668400', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984453x520784798474494660', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984456x954338763105147900', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984463x496063835867276700', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984480x610726448625430900', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984482x988934269729446700', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984488x387774073280857660', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984503x940448073545598700', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984508x539810594967679940', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984518x818053935137596800', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984520x854902270175570200', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984523x414811787517695100', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984526x558072707246414000', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984547x913221113639242100', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984563x410470091945852160', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984566x725503111358690600', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984580x250885690310664900', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984583x245875586385417860', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984586x945804233283764200', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984590x831505688411410000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984592x682827432822284800', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984595x169481394510892380', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984597x483329518636989060', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984603x260801539369455400', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984605x236475024912008000', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984608x492907580103509900', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984610x924725100494286100', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984613x869163548610585500', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984619x814522735917320400', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984623x211886590070047520', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984625x297136929938066800', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984630x667120084725121300', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984632x583227329091527300', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984635x370119673480080260', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984637x582908118995748560', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984644x612524127999262800', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984646x881733352135226400', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984649x466140751788955100', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984663x541821058197580860', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984982x504535324086461800', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984990x227242006570830940', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360984994x137670457929073730', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985000x408989520678669600', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985003x885129095269729300', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985007x740389253795404700', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985009x249086425104870800', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985012x423662296604379260', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985026x132312050466969250', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'PN16', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985040x325353122346676350', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985054x376258620599730940', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985056x708140454445136900', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985060x105938236241160940', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985074x353856331495363140', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985076x992267083147761200', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985079x453167654839453440', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985081x241238918050704640', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985096x106365895460856620', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'ANSI 150', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985099x136926315476401100', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985102x467458771242410940', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985104x459363237601824640', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985107x631687121243052400', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985109x874496823150417200', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985112x688068366748167600', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985115x519348253987228740', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985117x425751846369555300', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985120x911861539537578900', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985122x381716357619975550', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985127x201008873747896770', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985129x896662330048997800', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985132x402479698576763300', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985134x582593930869733600', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985140x787551805564103800', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985142x864456314621006100', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985145x727633080721486000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985147x383807900030921150', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985149x700934817765411800', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985152x744501721194994400', 'DI FITTING, BEND, FLANGED, PN35', 'DI FITTING, BEND, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985386x653047400512915000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985398x929359698464719000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985407x275560922096000930', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985410x811336853697656200', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985413x658617631364011800', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985416x262844362611724960', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2000-400', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN400', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985429x413817633047698100', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985432x100064490335727060', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985441x130609965847137360', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-250', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985447x715903845609229400', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-375', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985449x295591863778487800', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-450', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985454x929766686409029900', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-500', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985456x169782893430016500', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-600', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985459x866527090517708500', 'DI FITTING, BEND, SOCKET, PN35', 'DI FITTING, BEND, SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2000-750', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985472x294305427270731260', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN35', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2002-100', NULL, 'Fitting', 'Ductile Iron', 'Washout Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985484x816603955394250400', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2002-100', NULL, 'Fitting', 'Ductile Iron', 'Washout Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985487x128429154404140500', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2002-100', NULL, 'Fitting', 'Ductile Iron', 'Washout Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985491x393897169106871360', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN35', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN35', NULL, NULL, NULL, '2000-2000-2002-150', NULL, 'Fitting', 'Ductile Iron', 'Washout Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985493x312627065387639940', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', 'DI FITTING, WASHOUT BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2002-150', NULL, 'Fitting', 'Ductile Iron', 'Washout Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985639x445984636319949760', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-080', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN080', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985675x199115477061335700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-080', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN080', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985678x378372798910307650', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985683x560893612288445400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985698x212162861184071140', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985701x318252299470617400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985705x329077267595368400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985707x458458952654848600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985713x732427349548483200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985715x257429981386165340', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985718x643073483731755300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985721x302392084237872900', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985724x663816601107907800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985727x659928255379508700', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985729x751712214594686500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985733x205577000260322560', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985736x878470301114971500', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360985738x931780604082818400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986248x346425519575932500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986255x203998334718025400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986258x580013256102445100', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986261x370281742963508540', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986264x602720593262642300', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986271x211320036368070720', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986273x620081090803070300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986278x646746641588549000', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986284x269742051771784580', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986287x258847090441856930', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986291x142329448206994110', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986295x606483842364539800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986297x760013243967453800', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986301x459618771920900000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986303x657605871462079100', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986309x710468698322762400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986312x811189034057905300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986315x175313155476464860', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986318x105210301299346380', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986323x812495713139793800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986327x479366618059325440', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986330x140115322629181810', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986333x999797047567268000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986335x256692013550402720', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986338x596106428125630700', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986340x434186424147389800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986343x525832586514667300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986345x145020382700709040', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986349x899416553081278100', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986351x995920300046633500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986357x506686100396122700', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986359x236911320920238920', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986363x243701902112304350', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986365x780088782194706400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986368x143388493637288450', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986370x434749310976633400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986373x114718119906114460', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986376x700126159825946700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986381x684927778269592400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986385x480858032247430300', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986803x476776803382608060', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986805x768412336926986600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986811x161071609478333540', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986814x164981219773989500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986817x593305700072885900', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986819x771592631267643800', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986823x731808056619246200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986826x972442130744316300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986829x615401899707628240', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986831x760205595647532000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986835x599677567322177900', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986838x824320045821803400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986840x518422103584623040', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986842x316119078250104450', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986845x829152822540604400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986847x726085572180736400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986852x694568379048968300', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986854x892009368379548000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986856x444187896391474940', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986860x759772579849225000', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986864x981591167160901200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986866x590265349366775300', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986869x698080643501171300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986871x983600839222345600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986873x427424328437387970', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986875x326884533149289760', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986878x752462941026697000', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986880x976409458109062800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986882x748544517417149400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986885x503138515445086460', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986890x669226526278284200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986892x558123663264246800', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986895x238437732897088580', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986897x487129136053033660', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986900x996941943874032400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986902x314032200101513660', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986904x759789160369345700', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986907x162974652699759520', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986909x808355147847930200', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360986915x745405285227974700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987129x199923935775636600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-450', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN450', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987133x608711588510074200', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN500', NULL, NULL, NULL, 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987135x694538615192374000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN500', NULL, NULL, NULL, 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987139x351193362843491140', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987142x114979381334217920', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987147x191359693396120350', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987149x417723569779378200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987153x835102606035398500', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987155x880303731844593200', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987161x291912257341532000', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987165x642739565545634400', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987169x536713400331126300', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987171x531335788737249860', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987174x700042324758622960', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987177x813923750864553900', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-500', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN500', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987180x559426463442724400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN600', NULL, NULL, NULL, 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987183x334829693130057600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN600', NULL, NULL, NULL, 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987188x315248911366771140', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN500', NULL, NULL, NULL, 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987194x593571254501588100', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987197x236635086978028030', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987202x159956900644865340', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987206x448728223358978240', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987208x762802929491874800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987211x460180970066891100', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987214x854129126355541800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987217x706647289685626000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987219x912843767551670000', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN250', NULL, NULL, NULL, 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987223x635022997750669400', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987226x476137184896239500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987229x722837851614649000', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987237x534477400604749440', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987241x299658905144627900', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987244x272594636287498700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987248x961407698795255600', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-600', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN600', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987251x294956424358321800', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN750', NULL, NULL, NULL, 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987255x828153603873045800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN750', NULL, NULL, NULL, 'DN750', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987258x846001465241985600', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN600', NULL, NULL, NULL, 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987261x575165870716831900', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN600', NULL, NULL, NULL, 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987264x367922460660428350', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN600', NULL, NULL, NULL, 'DN600', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987271x778912501874166500', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN500', NULL, NULL, NULL, 'DN500', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987857x720047527852124800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN450', NULL, NULL, NULL, 'DN450', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987860x183011052096347940', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN375', NULL, NULL, NULL, 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987867x888419802249634200', 'DI FITTING, TEE, FLANGED, PN35', 'DI FITTING, TEE, FLANGED, PN35', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN35', 'AS4087 B6', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987869x703892645201655700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756360987873x754022310652577800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-750', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN750', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Aug 28, 2025 3:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756874632386x860307901186864600', '150 COUPLING, STRAIGHT, 158-182, SHORT, SS/DI', '150 COUPLING, STRAIGHT, 158-182, SHORT, SS/DI', NULL, NULL, NULL, '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '110', NULL, NULL, '158 - 182', '158', '182', NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Sep 3, 2025 2:13 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756962897480x825183289740396500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, NULL, NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, NULL, 'Sep 4, 2025 2:44 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756962897481x772248319196131500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, NULL, NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, NULL, 'Sep 4, 2025 2:44 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756962897544x594287344296742000', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, NULL, NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, NULL, 'Sep 4, 2025 2:44 pm', 'Mar 10, 2026 3:42 pm'),
  ('1756962897601x874016535186915100', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, NULL, NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Sep 4, 2025 2:44 pm', 'Mar 10, 2026 3:42 pm'),
  ('1757037408717x671097916342928000', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'AVK', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 11:26 am', 'Mar 10, 2026 3:42 pm'),
  ('1757037408724x238632524610279400', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'AVK', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 11:26 am', 'Mar 10, 2026 3:42 pm'),
  ('1757037408835x727366992736650000', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'AVK', NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Sep 5, 2025 11:26 am', 'Mar 10, 2026 3:42 pm'),
  ('1757037408913x277505200890779700', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', 'AVK', NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 11:26 am', 'Mar 10, 2026 3:42 pm'),
  ('1757042688126x161537807665523840', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 12:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1757042688131x114072571858732540', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', NULL, NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 12:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1757042688168x103263568632088200', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', 'DI FITTING, BEND, FLANGE/SOCKET, PN16', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SC', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Sep 5, 2025 12:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1757042688209x231324394799106140', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Sep 5, 2025 12:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692248x211024246647946620', 'BEND DI 100X11.25''FL.FL.', 'BEND DI 100X11.25''FL.FL.', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692253x314873948968167360', 'BEND DI 150X11.25 FLXFL', 'BEND DI 150X11.25 FLXFL', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '11.25 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692276x237277129722887700', 'BEND DI 100X22.5'' FL. FL.', 'BEND DI 100X22.5'' FL. FL.', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692281x172774797827665020', 'BEND DI 150 X 22.5 DEGREE FLXFL', 'BEND DI 150 X 22.5 DEGREE FLXFL', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692300x819589923162148600', 'BEND DI 100 X 45 DEGREE FL. FL.', 'BEND DI 100 X 45 DEGREE FL. FL.', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692306x303879026617208000', 'BEND DI 150 X 45 DEGREE FL. FL.', 'BEND DI 150 X 45 DEGREE FL. FL.', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692321x708547462701531500', 'BEND DI 80X90'' FL. FL.', 'BEND DI 80X90'' FL. FL.', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692326x304186710446276740', 'BEND DI 100 X 90 DEGREE FL. FL.', 'BEND DI 100 X 90 DEGREE FL. FL.', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760326692331x530987322015386430', 'BEND DI 150 X 90 DEGREE FL. FL.', 'BEND DI 150 X 90 DEGREE FL. FL.', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Oct 13, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332069070x344508066811587650', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-080', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:37 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904258x436620587978859140', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-100', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904262x651016159551442600', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-150', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904265x256992880554313120', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-200', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904268x606684742578103000', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-225', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904271x141109227483294130', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-250', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760332904273x108964043067813820', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-300', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713542x296643417128670900', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-080', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713544x790731725218616800', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-100', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713548x924930200315669200', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-150', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713550x538615898796573900', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-200', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713553x720037921096885600', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-225', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713555x108950634637866580', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-250', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760334713561x254397378565343070', 'Connector, FL-SP Ductile Iron', 'Connector, FL-SP Ductile Iron', NULL, NULL, NULL, '2000-2000-2003-300', NULL, 'Fitting', 'Ductile Iron', 'Connector', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-SP', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 13, 2025 4:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343198x274741982432971100', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-100', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343202x761444251429213200', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-150', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343205x572788368025608960', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-200', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343209x773322175118847100', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-200', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343212x222486643616421880', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-225', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760406343215x932662508699649700', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-225', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 12:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247166x850808635573617800', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-100', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247169x131769120998115550', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-150', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247172x589988879621114800', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-200', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247175x471889949635633000', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-200', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247179x271856148895380350', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-225', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760409247182x777587768786315100', 'Taper, Flanged, Ductile Iron', 'Taper, Flanged, Ductile Iron', NULL, NULL, NULL, '2000-2000-2006-225', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Oct 14, 2025 1:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760501608463x164476707447242750', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 15, 2025 2:43 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760501712838x315062862198865900', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 15, 2025 2:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760501748905x681947449808388100', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 15, 2025 2:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760501781548x721220946189090800', 'DI FITTING, TEE, FLANGED, PN16', 'DI FITTING, TEE, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 15, 2025 2:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760588684888x283325202169069570', '150 COUPLING, STRAIGHT, 158-182, SHORT, SS/DI', '150 COUPLING, STRAIGHT, 158-182, SHORT, SS/DI', 'Derwent', NULL, NULL, '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '110', NULL, NULL, '158 - 182', '158', '182', NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 16, 2025 2:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760660237356x963876161675591700', '100 COUPLING, STRAIGHT, 109-133, SHORT, SS/DI', '100 COUPLING, STRAIGHT, 109-133, SHORT, SS/DI', NULL, NULL, NULL, '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '110', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 10:47 am', 'Mar 10, 2026 3:42 pm'),
  ('1760660259761x334069302152396800', '100 COUPLING, STRAIGHT, 109-133, SHORT, SS/DI', '100 COUPLING, STRAIGHT, 109-133, SHORT, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '110', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 10:47 am', 'Mar 10, 2026 3:42 pm'),
  ('1760665317118x569248758373810200', '200 COUPLING, STRAIGHT, 214-238, SS/DI', '200 COUPLING, STRAIGHT, 214-238, SS/DI', NULL, NULL, NULL, '3000-3000-3000-200', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN200', NULL, NULL, '214', '238', NULL, NULL, '176', NULL, NULL, '214 - 238', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 12:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760665395460x438295821098418200', '200 COUPLING, STRAIGHT, 214-238, SS/DI', '200 COUPLING, STRAIGHT, 214-238, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-200', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN200', NULL, NULL, '214', '238', NULL, NULL, '176', NULL, NULL, '214 - 238', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 12:13 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760668922427x295057999796109300', '225 COUPLING, STRAIGHT, 240-264, SS/DI', '225 COUPLING, STRAIGHT, 240-264, SS/DI', NULL, NULL, NULL, '3000-3000-3000-225', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN225', NULL, NULL, '240', '264', NULL, NULL, '176', NULL, NULL, '240 - 264', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:12 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760669084378x514697015547920400', '225 COUPLING, STRAIGHT, 240-264, SS/DI', '225 COUPLING, STRAIGHT, 240-264, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-225', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN225', NULL, NULL, '240', '264', NULL, NULL, '176', NULL, NULL, '240 - 264', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760669237977x574929113170575400', '250 COUPLING, STRAIGHT, 272-296, SS/DI', '250 COUPLING, STRAIGHT, 272-296, SS/DI', NULL, NULL, NULL, '3000-3000-3000-250', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN250', NULL, NULL, '272', '296', NULL, NULL, '176', NULL, NULL, '272 - 296', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:17 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760669272591x696743883564908500', '250 COUPLING, STRAIGHT, 272-296, SS/DI', '250 COUPLING, STRAIGHT, 272-296, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-250', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN250', NULL, NULL, '272', '296', NULL, NULL, '176', NULL, NULL, '272 - 296', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:17 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760669597817x900368727646928900', '300 COUPLING, STRAIGHT, 330-354, SS/DI', '300 COUPLING, STRAIGHT, 330-354, SS/DI', NULL, NULL, NULL, '3000-3000-3000-300', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN300', NULL, NULL, '330', '354', NULL, NULL, '216', NULL, NULL, '330 - 354', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:23 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760669645337x453675442955092000', '300 COUPLING, STRAIGHT, 330-354, SS/DI', '300 COUPLING, STRAIGHT, 330-354, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-300', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN300', NULL, NULL, '330', '354', NULL, NULL, '216', NULL, NULL, '330 - 354', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:24 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760670056402x740807241601122300', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'Derwent', NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:30 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760670235914x188125384656289800', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'Derwent', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:33 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760670451295x346865298227331100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'Derwent', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:37 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760670615132x299029386121969660', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'Derwent', NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:40 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760671052191x490628743806058500', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-080', NULL, 'Valve', 'Hydrant', 'Spring', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:47 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760671222285x778025753293619200', 'HYDRANT, SPRING, FLANGED, PN16', 'HYDRANT, SPRING, FLANGED, PN16', NULL, NULL, NULL, '1000-1002-1006-100', NULL, 'Valve', 'Hydrant', 'Spring', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 1:50 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760672074793x452919867079917600', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 2:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760673229312x512018526017945600', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 2:23 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760673494292x387869309926113300', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 2:28 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760673525669x439422601612492800', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'FL-FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 2:28 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760674112264x998047777641988100', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 17, 2025 2:38 pm', 'Mar 10, 2026 3:42 pm'),
  ('1760937693913x549343370371924000', 'DI FITTING, BEND, FLANGED, PN16', 'DI FITTING, BEND, FLANGED, PN16', NULL, NULL, NULL, '2000-2000-2000-080', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Oct 20, 2025 3:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1761107527477x936687461085478900', 'DI FITTING, TEE, SP-SP-FL, PN16', 'DI FITTING, TEE, SP-SP-FL, PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Oct 22, 2025 3:02 pm', 'Mar 10, 2026 3:42 pm'),
  ('1761263751493x201706482574032900', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'AVK', NULL, 'AVK', '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Oct 24, 2025 10:25 am', 'Mar 10, 2026 3:42 pm'),
  ('1763613439531x595732449381843000', 'DWV PIPE SN6 SWJ 100 X 6M', 'DWV PIPE SN6 SWJ 100 X 6M', NULL, NULL, NULL, '5000---100', NULL, 'Pipe', 'DWV', 'SWJ', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, '6', NULL, NULL, '-', NULL, NULL, NULL, 'SN6', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:07 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763613470155x104782279676788740', 'DWV PIPE SN6 SWJ 100 X 6M', 'DWV PIPE SN6 SWJ 100 X 6M', NULL, NULL, NULL, '5000---100', NULL, 'Pipe', 'DWV', 'SWJ', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, '6', NULL, NULL, '-', NULL, NULL, NULL, 'SN6', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:07 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763614288811x598252239629844500', 'DWV PIPE SN8 SWJ 150 X 3M', 'DWV PIPE SN8 SWJ 150 X 3M', NULL, NULL, NULL, '5000---150', NULL, 'Pipe', 'DWV', 'SWJ', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, '3', NULL, NULL, '-', NULL, NULL, NULL, 'SN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763614299378x686305769263988700', 'DWV PIPE SN8 SWJ 150 X 3M', 'DWV PIPE SN8 SWJ 150 X 3M', NULL, NULL, NULL, '5000---150', NULL, 'Pipe', 'DWV', 'SWJ', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, '3', NULL, NULL, '-', NULL, NULL, NULL, 'SN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:21 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763614437955x103140886044999680', 'DWV PIPE SN8 SWJ 225 X 3M', 'DWV PIPE SN8 SWJ 225 X 3M', NULL, NULL, NULL, '5000---225', NULL, 'Pipe', 'DWV', 'SWJ', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, '3', NULL, NULL, '-', NULL, NULL, NULL, 'SN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:23 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763614442581x299767655315800060', 'DWV PIPE SN8 SWJ 225 X 3M', 'DWV PIPE SN8 SWJ 225 X 3M', NULL, NULL, NULL, '5000---225', NULL, 'Pipe', 'DWV', 'SWJ', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, '3', NULL, NULL, '-', NULL, NULL, NULL, 'SN8', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 20, 2025 3:24 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617249336x740995461200740400', 'DWV Bend F&F Plain 100mm 5Deg', 'DWV Bend F&F Plain 100mm 5Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '5 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:10 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617268279x842222603521228800', 'DWV Bend F&F Plain 100mm 5Deg', 'DWV Bend F&F Plain 100mm 5Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '5 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617439924x482326451633782800', 'DWV Bend F&F Plain 100mm 15Deg', 'DWV Bend F&F Plain 100mm 15Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '15 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617443621x205360106650992640', 'DWV Bend F&F Plain 100mm 15Deg', 'DWV Bend F&F Plain 100mm 15Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '15 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617569630x425489046315466750', 'DWV Bend F&F Plain 100mm 30Deg', 'DWV Bend F&F Plain 100mm 30Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '30 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:16 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617584253x184661648521297920', 'DWV Bend F&F Plain 100mm 30Deg', 'DWV Bend F&F Plain 100mm 30Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '30 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:16 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617804778x711959995759722500', 'DWV Bend F&F Plain 100mm 45Deg', 'DWV Bend F&F Plain 100mm 45Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:20 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763617809173x835132638345822200', 'DWV Bend F&F Plain 100mm 45Deg', 'DWV Bend F&F Plain 100mm 45Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:20 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763618047689x692100555485216800', 'DWV Bend F&F Plain 100mm 60Deg', 'DWV Bend F&F Plain 100mm 60Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '60 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:24 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763618056840x185383037712990200', 'DWV Bend F&F Plain 100mm 60Deg', 'DWV Bend F&F Plain 100mm 60Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '60 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:24 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763618236165x425497578756898800', 'DWV Bend F&F Plain 100mm 88Deg', 'DWV Bend F&F Plain 100mm 88Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '88 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:27 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763618239150x130716310561357820', 'DWV Bend F&F Plain 100mm 88Deg', 'DWV Bend F&F Plain 100mm 88Deg', NULL, NULL, NULL, '2000--2000-100', NULL, 'Fitting', 'DWV', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'F&F', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '88 deg.', NULL, NULL, NULL, 'no', 'Nov 20, 2025 4:27 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763959373519x171797473900888060', '80 COUPLING 088-103 176L FBE 3 xM16 SS BOLT', '80 COUPLING 088-103 176L FBE 3 xM16 SS BOLT', NULL, NULL, NULL, '3000-3000-3001-080', NULL, 'Coupling', 'Straight', 'Ductile Iron', 'DN080', NULL, NULL, '88', '103', NULL, NULL, '176', NULL, NULL, '88 - 103', NULL, NULL, NULL, 'PN16', NULL, 'DI', 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:12 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763959610368x877051376462725100', '80 COUPLING 088-103 176L FBE 3 xM16 SS BOLT', '80 COUPLING 088-103 176L FBE 3 xM16 SS BOLT', NULL, NULL, NULL, '3000-3000-3001-080', NULL, 'Coupling', 'Straight', 'Ductile Iron', 'DN080', NULL, NULL, '88', '103', NULL, NULL, '176', NULL, NULL, '88 - 103', NULL, NULL, NULL, 'PN16', NULL, 'DI', 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:16 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763960261615x203003574136602620', '100 BLANK END COUPLING 109-133 SS BOLT', '100 BLANK END COUPLING 109-133 SS BOLT', NULL, NULL, NULL, '3000-3003-3001-100', NULL, 'Coupling', 'End Cap', 'Ductile Iron', 'DN100', NULL, NULL, '109', '133', NULL, NULL, NULL, NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:27 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763960286606x739485235777896400', '100 BLANK END COUPLING 109-133 SS BOLT', '100 BLANK END COUPLING 109-133 SS BOLT', NULL, NULL, NULL, '3000-3003-3001-100', NULL, 'Coupling', 'End Cap', 'Ductile Iron', 'DN100', NULL, NULL, '109', '133', NULL, NULL, NULL, NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:28 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763960555108x732195614097408000', '150 BLANK END COUPLING 158-182 SS BOLT', '150 BLANK END COUPLING 158-182 SS BOLT', NULL, NULL, NULL, '3000-3003-3001-150', NULL, 'Coupling', 'End Cap', 'Ductile Iron', 'DN150', NULL, NULL, '158', '182', NULL, NULL, NULL, NULL, NULL, '158 - 182', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763960563813x657672677427773400', '150 BLANK END COUPLING 158-182 SS BOLT', '150 BLANK END COUPLING 158-182 SS BOLT', NULL, NULL, NULL, '3000-3003-3001-150', NULL, 'Coupling', 'End Cap', 'Ductile Iron', 'DN150', NULL, NULL, '158', '182', NULL, NULL, NULL, NULL, NULL, '158 - 182', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763961034475x255917324404523000', '100 COUPLING, STRAIGHT, 109-133, LONG, SS/DI', '100 COUPLING, STRAIGHT, 109-133, LONG, SS/DI', NULL, NULL, NULL, '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '176', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:40 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763961053022x364897156989452300', '100 COUPLING, STRAIGHT, 109-133, LONG, SS/DI', '100 COUPLING, STRAIGHT, 109-133, LONG, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '176', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:40 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763961350281x150298019807887360', '150 COUPLING, STRAIGHT, 158-182, LONG, SS/DI', '150 COUPLING, STRAIGHT, 158-182, LONG, SS/DI', NULL, NULL, NULL, '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '176', NULL, NULL, '158 - 182', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763961380016x452521583605710850', '150 COUPLING, STRAIGHT, 158-182, LONG, SS/DI', '150 COUPLING, STRAIGHT, 158-182, LONG, SS/DI', 'Derwent', NULL, 'Derwent', '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '176', NULL, NULL, '158 - 182', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 24, 2025 3:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763962268734x738645017607012400', '100 * 45 SOC BEND PN20', '100 * 45 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763962306105x648484815739289600', '100 * 45 SOC BEND PN20', '100 * 45 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763962767737x336459452362522600', '100 * 90 SOC BEND PN20', '100 * 90 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:09 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763962803907x980311894753017900', '100 * 90 SOC BEND PN20', '100 * 90 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-100', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:10 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763963002119x907673279185289200', '150 x 22.5 SC-SC BEND PN20', '150 x 22.5 SC-SC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:13 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763963011854x728074505658564600', '150 * 22.5 SOC BEND PN20', '150 * 22.5 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:13 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763964938786x294011923795542000', '150 * 45 SOC BEND PN20', '150 * 45 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763964971605x613612056264835100', '150 * 45 SOC BEND PN20', '150 * 45 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965092987x253044011056234500', '150 * 90 SOC BEND PN20', '150 * 90 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:48 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965118151x258046679593254900', '150 * 90 SOC BEND PN20', '150 * 90 SOC BEND PN20', NULL, NULL, NULL, '2000-2000-2000-150', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:48 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965280115x359509326330855400', '200 * 45 SOC BEND PN35', '200 * 45 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965302922x934345195398365200', '200 * 45 SOC BEND PN35', '200 * 45 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965455602x261549670433292300', '200 * 90 SOC BEND PN35', '200 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965506279x274253898283483140', '200 * 90 SOC BEND PN35', '200 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-200', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 4:55 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965870888x459517551643983900', '225 * 22.5 SOC BEND PN35', '225 * 22.5 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 5:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763965897574x702788166894223400', '225 * 22.5 SOC BEND PN35', '225 * 22.5 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 5:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763966038913x229367332507484160', '225 * 90 SOC BEND PN35', '225 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 5:03 pm', 'Mar 10, 2026 3:42 pm'),
  ('1763966064734x670995050599546900', '225 * 90 SOC BEND PN35', '225 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-225', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 24, 2025 5:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764029152027x510903558185943000', '300 * 22.5 SOC BEND PN35', '300 * 22.5 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:35 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029184128x163486954304307200', '300 * 22.5 SOC BEND PN35', '300 * 22.5 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '22.5 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:36 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029308983x407561672618934300', '300 * 45 SOC BEND PN35', '300 * 45 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:38 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029334317x584271443753697300', '300 * 45 SOC BEND PN35', '300 * 45 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '45 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:38 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029426637x907189837058277400', '300 * 90 SOC BEND PN35', '300 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:40 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029456200x216308005930270720', '300 * 90 SOC BEND PN35', '300 * 90 SOC BEND PN35', NULL, NULL, NULL, '2000-2000-2000-300', NULL, 'Fitting', 'Ductile Iron', 'Bend', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', 'PN35', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '90 deg.', NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:40 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029903666x294571418391674900', '100 X 80 SOC / FLANGE TEE PN16', '100 X 80 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:48 am', 'Mar 10, 2026 3:42 pm'),
  ('1764029976293x661127598418690000', '100 X 80 SOC / FLANGE TEE PN16', '100 X 80 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:49 am', 'Mar 10, 2026 3:42 pm'),
  ('1764030114724x891437923389931500', '100 * 100 SOC / FLANGE TEE PN16', '100 * 100 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:51 am', 'Mar 10, 2026 3:42 pm'),
  ('1764030135819x368412875136434200', '100 * 100 SOC / FLANGE TEE PN16', '100 * 100 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 10:52 am', 'Mar 10, 2026 3:42 pm'),
  ('1764031934899x401926227930120200', '150 X 80 SOC / FLANGE TEE PN16', '150 X 80 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:22 am', 'Mar 10, 2026 3:42 pm'),
  ('1764031952821x339702631034257400', '150 X 80 SOC / FLANGE TEE PN16', '150 X 80 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:22 am', 'Mar 10, 2026 3:42 pm'),
  ('1764032051726x992872527705669600', '150 X 100 SOC / FLANGE TEE PN16', '150 X 100 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:24 am', 'Mar 10, 2026 3:42 pm'),
  ('1764032082911x159495928514084860', '150 X 100 SOC / FLANGE TEE PN16', '150 X 100 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:24 am', 'Mar 10, 2026 3:42 pm'),
  ('1764032969356x845209047149838300', '150 X 150 SOC / FLANGE TEE PN16', '150 X 150 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:39 am', 'Mar 10, 2026 3:42 pm'),
  ('1764032994391x698531168404897800', '150 X 150 SOC / FLANGE TEE PN16', '150 X 150 SOC / FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:39 am', 'Mar 10, 2026 3:42 pm'),
  ('1764033568464x333611964293709800', '100 * 80 SOC TAPER', '100 * 80 SOC TAPER', NULL, NULL, NULL, '2000-2000-2006-100-080', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN100-080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', NULL, NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:49 am', 'Mar 10, 2026 3:42 pm'),
  ('1764033608056x172881389374930940', '100 * 80 SOC TAPER', '100 * 80 SOC TAPER', NULL, NULL, NULL, '2000-2000-2006-100-080', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN100-080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', NULL, NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:50 am', 'Mar 10, 2026 3:42 pm'),
  ('1764033714582x330057099789467650', '150 * 100 SOC TAPER', '150 * 100 SOC TAPER', NULL, NULL, NULL, '2000-2000-2006-150-100', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN150-100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', NULL, NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:51 am', 'Mar 10, 2026 3:42 pm'),
  ('1764033735482x300488174366621700', '150 * 100 SOC TAPER', '150 * 100 SOC TAPER', NULL, NULL, NULL, '2000-2000-2006-150-100', NULL, 'Fitting', 'Ductile Iron', 'Taper', 'DN150-100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC', NULL, NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:52 am', 'Mar 10, 2026 3:42 pm'),
  ('1764034197296x482535265812873200', '100 * 100 SOC / SOC TEE PN20', '100 * 100 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 11:59 am', 'Mar 10, 2026 3:42 pm'),
  ('1764034247502x250310274929655800', '100 * 100 SOC / SOC TEE PN20', '100 * 100 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 12:00 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764034885705x415351179637424100', '150 * 100 SOC / SOC TEE PN20', '150 * 100 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 12:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764034907670x149313247059902460', '150 * 100 SOC / SOC TEE PN20', '150 * 100 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 12:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764035056248x978043464615198700', '150 * 150 SOC / SOC TEE PN20', '150 * 150 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 12:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764035079699x371302226717311000', '150 * 150 SOC / SOC TEE PN20', '150 * 150 SOC / SOC TEE PN20', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SC-SC-SC', 'PN20', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 25, 2025 12:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764122968268x555569143808786400', '100 X 80 SP FL TEE PN16', '100 X 80 SP FL TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:39 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764123026257x788138726706380800', '100 X 80 SP FL TEE PN16', '100 X 80 SP FL TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:40 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764123176599x219726900876541950', '100 X 100 SP/FLANGE TEE PN16', '100 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:42 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764123303389x279305274142752770', '100 X 100 SP/FLANGE TEE PN16', '100 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764123410560x180956922150912000', '150 X 80 SP/FLANGE TEE PN16', '150 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764123432871x917645195572150300', '150 X 80 SP/FLANGE TEE PN16', '150 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 12:47 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764126949648x720081483928698900', '150 X 150 SP/FLANGE TEE PN16', '150 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:45 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764126974456x623514809035915300', '150 X 150 SP/FLANGE TEE PN16', '150 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127074151x366893722040008700', '200 X 100 SP/FLANGE TEE PN16', '200 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:47 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127094650x609044529427775500', '200 X 100 SP/FLANGE TEE PN16', '200 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:48 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127177620x710531144948645900', '200 X 150 SP/FLANGE TEE PN16', '200 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:49 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127196068x343357221099798500', '200 X 150 SP/FLANGE TEE PN16', '200 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-200', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN200', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:49 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127270094x816847133228924900', '225 X 80 SP/FLANGE TEE PN16', '225 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127290636x141984578052030460', '225 X 80 SP/FLANGE TEE PN16', '225 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127460022x905989690723663900', '225 X 100 SP/FLANGE TEE PN16', '225 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127509024x751600815534768100', '225 X 100 SP/FLANGE TEE PN16', '225 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:55 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127672480x179614294696263680', '225 X 150 SP/FLANGE TEE PN16', '225 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:57 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127698827x654287968633094100', '225 X 150 SP/FLANGE TEE PN16', '225 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:58 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127788500x674882250060070900', '225 X 225 SP/FLANGE TEE PN16', '225 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 1:59 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127812942x157473597087285250', '225 X 225 SP/FLANGE TEE PN16', '225 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:00 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127880540x556787728885743600', '250 X 100 SP/FLANGE TEE PN16', '250 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127902807x264454742811607040', '250 X 100 SP/FLANGE TEE PN16', '250 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:01 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127963753x389852909106626560', '250 X 150 SP/FLANGE TEE PN16', '250 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:02 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764127979525x377530627027370000', '250 X 150 SP/FLANGE TEE PN16', '250 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-250', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN250', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:03 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128081734x872314286729855000', '300 X 80 SP/FLANGE TEE PN16', '300 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128099862x348477764763910140', '300 X 80 SP/FLANGE TEE PN16', '300 X 80 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:05 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128153326x463167694628978700', '300 X 100 SP/FLANGE TEE PN16', '300 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:05 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128179068x607371538612092900', '300 X 100 SP/FLANGE TEE PN16', '300 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:06 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128272389x577285926276825100', '300 X 150 SP/FLANGE TEE PN16', '300 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:07 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128291912x805317432923652100', '300 X 150 SP/FLANGE TEE PN16', '300 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128473821x456875154594070500', '300 X 225 SP/FLANGE TEE PN16', '300 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128482278x654077006478049300', '300 X 225 SP/FLANGE TEE PN16', '300 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:11 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128562718x376855411079249900', '300 X 300 SP/FLANGE TEE PN16', '300 X 300 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:12 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128583814x224173501877846000', '300 X 300 SP/FLANGE TEE PN16', '300 X 300 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-300', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN300', 'DN300', NULL, NULL, NULL, 'DN300', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:13 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128650348x675688283862466600', '375 X 100 SP/FLANGE TEE PN16', '375 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128675811x677575512930648000', '375 X 100 SP/FLANGE TEE PN16', '375 X 100 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:14 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128735076x200134712504614900', '375 X 150 SP/FLANGE TEE PN16', '375 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128753750x382869948103917600', '375 X 150 SP/FLANGE TEE PN16', '375 X 150 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:15 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128824896x512341459857834000', '375 X 200 SP/FLANGE TEE PN16', '375 X 200 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:17 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128841044x473549981501882400', '375 X 200 SP/FLANGE TEE PN16', '375 X 200 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN200', NULL, NULL, NULL, 'DN200', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:17 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128965202x510540849098522600', '375 X 225 SP/FLANGE TEE PN16', '375 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:19 pm', 'Mar 10, 2026 3:42 pm'),
  ('1764128985835x655634522093125600', '375 X 225 SP/FLANGE TEE PN16', '375 X 225 SP/FLANGE TEE PN16', NULL, NULL, NULL, '2000-2000-2001-375', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN375', 'DN225', NULL, NULL, NULL, 'DN225', NULL, NULL, NULL, NULL, '-', NULL, NULL, 'SP-SP-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Nov 26, 2025 2:19 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768446241553x876139283693174800', '100 x 80 SP SP TEE', '100 x 80 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:34 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768446271460x361610572065931260', '100 x 80 SP SP TEE', '100 x 80 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN080', NULL, NULL, NULL, 'DN080', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:34 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768446961790x712136071207714800', '100 x 100 SP SP TEE', '100 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768446987268x116846937872793600', '100 x 100 SP SP TEE', '100 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-100', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN100', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447265490x407284931664805900', '150 x 100 SP SP TEE', '150 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447282437x443979636351434750', '150 x 100 SP SP TEE', '150 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:51 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447437556x192333493608382460', '150 x 150 SP SP TEE', '150 x 150 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:53 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447442738x880401765210521600', '150 x 150 SP SP TEE', '150 x 150 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-150', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN150', 'DN150', NULL, NULL, NULL, 'DN150', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447570006x234853573722112000', '225 x 100 SP SP TEE', '225 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:56 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768447577626x126753514590044160', '225 x 100 SP SP TEE', '225 x 100 SP SP TEE', NULL, NULL, NULL, '2000-2000-2001-225', NULL, 'Fitting', 'Ductile Iron', 'Tee', 'DN225', 'DN100', NULL, NULL, NULL, 'DN100', NULL, NULL, NULL, NULL, '-', NULL, NULL, NULL, 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 1:56 pm', 'Mar 10, 2026 3:42 pm'),
  ('1768449281980x239061843071729660', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Jan 15, 2026 2:24 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770613197748x758592103173849100', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, ACC', NULL, NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:30 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770613777043x801079292148842500', '50 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '50 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-050', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN050', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS2129 D/E', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:39 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770613907438x381675445079244800', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:41 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614044613x232385975882874900', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:44 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614203900x106727352401920000', '100 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '100 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:46 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614360823x288186562599714800', '100 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '100 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:49 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614456832x685037680105357300', '150 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '150 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:50 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614583837x419914254407434240', '150 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '150 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:53 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614657796x119877775586492420', '200 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '200 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:54 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614817569x270893383737671700', '200 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '200 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:56 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770614904091x559236600502943740', '225 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '225 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 3:58 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615120970x543046604555026400', '225 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '225 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-225', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN225', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:02 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615221005x285940505778061300', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:03 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615290067x426446029166739460', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615375319x586332945260216300', '300 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '300 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:06 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615482053x608322501022318600', '300 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '300 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-300', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN300', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:08 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615559439x485160588888244200', '375 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', '375 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:09 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770615757208x594809933653344300', '375 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '375 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-375', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN375', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 9, 2026 4:12 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770683691634x310125932132958200', '100 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, ACC', '100 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 11:04 am', 'Mar 10, 2026 3:42 pm'),
  ('1770683897719x315099865830653950', '100 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, CC', '100 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-100', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN100', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 11:08 am', 'Mar 10, 2026 3:42 pm'),
  ('1770684007378x711766385112645600', '150 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, ACC', '150 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, ACC', 'Daemco', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'ACC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 11:10 am', 'Mar 10, 2026 3:42 pm'),
  ('1770684067176x680940846768455700', '150 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, CC', '150 GATE VALVE, RESILIENT SEAT, SP-SP, PN16, CC', 'Daemco', NULL, NULL, '1000-1000-1000-150', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN150', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SP-SP', 'PN16', NULL, NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 11:11 am', 'Mar 10, 2026 3:42 pm'),
  ('1770693989584x630407080947220500', '80 COUPLING, STRAIGHT, 88-102 110L SS/DI', '80 COUPLING, STRAIGHT, 88-102 110L SS/DI', NULL, NULL, NULL, '3000-3000-3000-080', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN080', NULL, NULL, '88', '102', NULL, NULL, '110', NULL, NULL, '88 - 102', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 1:56 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770694105531x910959976280227800', '80 COUPLING, STRAIGHT, 88-102 110L SS/DI', '80 COUPLING, STRAIGHT, 88-102 110L SS/DI', NULL, NULL, NULL, '3000-3000-3000-080', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN080', NULL, NULL, '88', '102', NULL, NULL, '110', NULL, NULL, '88 - 102', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 1:58 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770694401913x977579471262187500', '80 COUPLING, STRAIGHT, 88-102 178L SS/DI', '80 COUPLING, STRAIGHT, 88-102 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-080', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN080', NULL, NULL, '88', '102', NULL, NULL, '178', NULL, NULL, '88 - 102', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:03 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770694469276x165967835271266300', '80 COUPLING, STRAIGHT, 88-102 178L SS/DI', '80 COUPLING, STRAIGHT, 88-102 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-080', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN080', NULL, NULL, '88', '102', NULL, NULL, '178', NULL, NULL, '88 - 102', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:04 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770697089430x132001164750749700', '100 COUPLING, STRAIGHT, 109-133 110L SS/DI', '100 COUPLING, STRAIGHT, 109-133 110L SS/DI', NULL, NULL, NULL, '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '110', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:48 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770697204535x921767693977124900', '100 COUPLING 109-133 178L SS BOLT', '100 COUPLING 109-133 178L SS BOLT', NULL, NULL, NULL, '3000-3000-3000-100', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN100', NULL, NULL, '109', '133', NULL, NULL, '178', NULL, NULL, '109 - 133', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:50 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770697419771x392706703984689150', '150 COUPLING, STRAIGHT 158-182 110L SS/DI', '150 COUPLING, STRAIGHT 158-182 110L SS/DI', NULL, NULL, NULL, '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '110', NULL, NULL, '158 - 182', '158', '182', NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:53 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770697615500x248127734921297920', '150 COUPLING 158-182 178L SS/DI', '150 COUPLING 158-182 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-150', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN150', NULL, NULL, '158', '182', NULL, NULL, '178', NULL, NULL, '158 - 182', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 2:56 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770697827288x205316636439740400', '200 COUPLING, STRAIGHT, 214-238 178L SS/DI', '200 COUPLING, STRAIGHT, 214-238 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-200', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN200', NULL, NULL, '214', '238', NULL, NULL, '178', NULL, NULL, '214 - 238', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 3:00 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770699347158x852525030496010200', '225 COUPLING, STRAIGHT, 240-264 178L SS/DI', '225 COUPLING, STRAIGHT, 240-264 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-225', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN225', NULL, NULL, '240', '264', NULL, NULL, '178', NULL, NULL, '240 - 264', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 3:25 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770699506122x979384721659658200', '250 COUPLING, STRAIGHT, 272-296 178L SS/DI', '250 COUPLING, STRAIGHT, 272-296 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-250', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN250', NULL, NULL, '272', '296', NULL, NULL, '178', NULL, NULL, '272 - 296', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 3:28 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770699728776x861969345614970900', '300 COUPLING, STRAIGHT, 330-354 178L SS/DI', '300 COUPLING, STRAIGHT, 330-354 178L SS/DI', NULL, NULL, NULL, '3000-3000-3000-300', NULL, 'Coupling', 'Straight', 'Stainless Steel', 'DN300', NULL, NULL, '330', '354', NULL, NULL, '178', NULL, NULL, '330 - 354', NULL, NULL, NULL, 'PN16', NULL, 'DI', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'SS316', NULL, NULL, NULL, NULL, NULL, NULL, 'no', 'Feb 10, 2026 3:32 pm', 'Mar 10, 2026 3:42 pm'),
  ('1770947306044x914240570559561700', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '80 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Derwent', NULL, NULL, '1000-1000-1000-080', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN080', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 13, 2026 12:18 pm', 'Mar 10, 2026 3:42 pm'),
  ('1771212138662x341928017636884500', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'GATE VALVE, RESILIENT SEAT, FLANGED, PN16, CC', 'Derwent', NULL, NULL, '1000-1000-1000-200', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN200', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 16, 2026 1:52 pm', 'Mar 10, 2026 3:42 pm'),
  ('1771216673444x713931556302880800', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', '250 GATE VALVE, RESILIENT SEAT, FL-FL, PN16, CC', 'Derwent', NULL, NULL, '1000-1000-1000-250', NULL, 'Valve', 'Gate Valve', 'Resilient Seat', 'DN250', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'FL-FL', 'PN16', 'AS4087 B5', NULL, 'EPOXY AS4158', NULL, NULL, NULL, NULL, 'EPDM', NULL, 'CC', NULL, NULL, NULL, 'CAP', NULL, NULL, NULL, NULL, 'no', 'Feb 16, 2026 3:07 pm', 'Mar 10, 2026 3:42 pm')
ON CONFLICT (bubble_id) DO UPDATE
SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  brand = EXCLUDED.brand,
  family = EXCLUDED.family,
  manufacturer = EXCLUDED.manufacturer,
  sort = EXCLUDED.sort,
  comments = EXCLUDED.comments,
  type_bubble_id = EXCLUDED.type_bubble_id,
  category_bubble_id = EXCLUDED.category_bubble_id,
  group_bubble_id = EXCLUDED.group_bubble_id,
  dn_primary = EXCLUDED.dn_primary,
  dn_secondary = EXCLUDED.dn_secondary,
  od_mm = EXCLUDED.od_mm,
  od_start = EXCLUDED.od_start,
  od_end = EXCLUDED.od_end,
  offtake_dn = EXCLUDED.offtake_dn,
  offtake_mm = EXCLUDED.offtake_mm,
  length_mm = EXCLUDED.length_mm,
  weight_kg = EXCLUDED.weight_kg,
  turns_to_close = EXCLUDED.turns_to_close,
  range = EXCLUDED.range,
  range1_min = EXCLUDED.range1_min,
  range1_max = EXCLUDED.range1_max,
  end_type = EXCLUDED.end_type,
  pressure = EXCLUDED.pressure,
  flange_type = EXCLUDED.flange_type,
  flanges = EXCLUDED.flanges,
  coating = EXCLUDED.coating,
  liner = EXCLUDED.liner,
  seat = EXCLUDED.seat,
  stem = EXCLUDED.stem,
  disc = EXCLUDED.disc,
  wedge = EXCLUDED.wedge,
  seal = EXCLUDED.seal,
  closure = EXCLUDED.closure,
  bypass = EXCLUDED.bypass,
  barrel = EXCLUDED.barrel,
  offset_type = EXCLUDED.offset_type,
  top_mount = EXCLUDED.top_mount,
  angle = EXCLUDED.angle,
  condition = EXCLUDED.condition,
  location = EXCLUDED.location,
  sale_type = EXCLUDED.sale_type,
  is_archived = EXCLUDED.is_archived,
  created_at = EXCLUDED.created_at,
  updated_at = EXCLUDED.updated_at
;



-- ============================================
-- Migration: 009_transform_products_to_public.sql
-- ============================================
-- Transform staged Bubble products into public.gw_products
-- This transform maps taxonomy by display text from staged columns.

WITH normalized AS (
  SELECT
    r.*,
    nullif(btrim(r.type_bubble_id), '') AS type_display,
    nullif(btrim(r.category_bubble_id), '') AS category_display,
    nullif(btrim(r.group_bubble_id), '') AS group_display
  FROM staging.gw_products_raw r
)
INSERT INTO public.gw_products (
  id,
  created_at,
  updated_at,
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
  od_start,
  od_end,
  offtake_dn,
  offtake_mm,
  length_mm,
  weight_kg,
  turns_to_close,
  range,
  range1_min,
  range1_max,
  end_type,
  pressure,
  flange_type,
  flanges,
  coating,
  liner,
  seat,
  stem,
  disc,
  wedge,
  seal,
  closure,
  bypass,
  barrel,
  offset_type,
  top_mount,
  angle,
  condition,
  location,
  sale_type,
  is_archived
)
SELECT
  staging.uuid_from_text('gw_products', n.bubble_id),
  coalesce(staging.to_timestamptz(n.created_at), now()),
  coalesce(staging.to_timestamptz(n.updated_at), now()),
  coalesce(nullif(btrim(n.name), ''), 'Unnamed Product ' || left(n.bubble_id, 8)),
  nullif(btrim(n.description), ''),
  nullif(btrim(n.brand), ''),
  nullif(btrim(n.family), ''),
  nullif(btrim(n.manufacturer), ''),
  nullif(btrim(n.sort), ''),
  nullif(btrim(n.comments), ''),
  pt.id,
  pc.id,
  pg.id,
  staging.to_int(n.dn_primary),
  staging.to_int(n.dn_secondary),
  staging.to_int(n.od_mm),
  staging.to_numeric(n.od_start),
  staging.to_numeric(n.od_end),
  staging.to_int(n.offtake_dn),
  staging.to_int(n.offtake_mm),
  staging.to_numeric(n.length_mm),
  staging.to_numeric(n.weight_kg),
  staging.to_numeric(n.turns_to_close),
  nullif(btrim(n.range), ''),
  staging.to_numeric(n.range1_min),
  staging.to_numeric(n.range1_max),
  nullif(btrim(n.end_type), ''),
  nullif(btrim(n.pressure), ''),
  nullif(btrim(n.flange_type), ''),
  nullif(btrim(n.flanges), ''),
  nullif(btrim(n.coating), ''),
  nullif(btrim(n.liner), ''),
  nullif(btrim(n.seat), ''),
  nullif(btrim(n.stem), ''),
  nullif(btrim(n.disc), ''),
  nullif(btrim(n.wedge), ''),
  nullif(btrim(n.seal), ''),
  nullif(btrim(n.closure), ''),
  nullif(btrim(n.bypass), ''),
  nullif(btrim(n.barrel), ''),
  nullif(btrim(n.offset_type), ''),
  nullif(btrim(n.top_mount), ''),
  nullif(btrim(n.angle), ''),
  nullif(btrim(n.condition), ''),
  nullif(btrim(n.location), ''),
  nullif(btrim(n.sale_type), ''),
  coalesce(staging.to_bool(n.is_archived), false)
FROM normalized n
LEFT JOIN LATERAL (
  SELECT t.id
  FROM public.product_types t
  WHERE t.display = n.type_display
  ORDER BY t.id
  LIMIT 1
) pt ON true
LEFT JOIN LATERAL (
  SELECT c.id
  FROM public.product_categories c
  WHERE c.display = n.category_display
    AND (pt.id IS NULL OR c.type_id = pt.id)
  ORDER BY c.id
  LIMIT 1
) pc ON true
LEFT JOIN LATERAL (
  SELECT g.id
  FROM public.product_groups g
  WHERE g.display = n.group_display
    AND (pc.id IS NULL OR g.category_id = pc.id)
  ORDER BY g.id
  LIMIT 1
) pg ON true
WHERE n.bubble_id IS NOT NULL
ON CONFLICT (id) DO UPDATE
SET
  updated_at = EXCLUDED.updated_at,
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  brand = EXCLUDED.brand,
  family = EXCLUDED.family,
  manufacturer = EXCLUDED.manufacturer,
  sort = EXCLUDED.sort,
  comments = EXCLUDED.comments,
  type_id = EXCLUDED.type_id,
  category_id = EXCLUDED.category_id,
  group_id = EXCLUDED.group_id,
  dn_primary = EXCLUDED.dn_primary,
  dn_secondary = EXCLUDED.dn_secondary,
  od_mm = EXCLUDED.od_mm,
  od_start = EXCLUDED.od_start,
  od_end = EXCLUDED.od_end,
  offtake_dn = EXCLUDED.offtake_dn,
  offtake_mm = EXCLUDED.offtake_mm,
  length_mm = EXCLUDED.length_mm,
  weight_kg = EXCLUDED.weight_kg,
  turns_to_close = EXCLUDED.turns_to_close,
  range = EXCLUDED.range,
  range1_min = EXCLUDED.range1_min,
  range1_max = EXCLUDED.range1_max,
  end_type = EXCLUDED.end_type,
  pressure = EXCLUDED.pressure,
  flange_type = EXCLUDED.flange_type,
  flanges = EXCLUDED.flanges,
  coating = EXCLUDED.coating,
  liner = EXCLUDED.liner,
  seat = EXCLUDED.seat,
  stem = EXCLUDED.stem,
  disc = EXCLUDED.disc,
  wedge = EXCLUDED.wedge,
  seal = EXCLUDED.seal,
  closure = EXCLUDED.closure,
  bypass = EXCLUDED.bypass,
  barrel = EXCLUDED.barrel,
  offset_type = EXCLUDED.offset_type,
  top_mount = EXCLUDED.top_mount,
  angle = EXCLUDED.angle,
  condition = EXCLUDED.condition,
  location = EXCLUDED.location,
  sale_type = EXCLUDED.sale_type,
  is_archived = EXCLUDED.is_archived;


-- ============================================
-- Migration: 010_superuser_role_and_policy_access.sql
-- ============================================
-- Add superuser enum value.

ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'superuser';


-- ============================================
-- Migration: 011_superuser_profile_and_policy_updates.sql
-- ============================================
-- Promote user and broaden key RLS policies for admin/superuser access.

-- Promote the most recently created auth user profile to superuser.
UPDATE public.profiles p
SET role = 'superuser', updated_at = now(), is_active = true
WHERE p.id = (
  SELECT u.id
  FROM auth.users u
  ORDER BY u.created_at DESC
  LIMIT 1
);

-- GW products: allow admin + superuser.
DROP POLICY IF EXISTS gw_products_admin_only ON public.gw_products;
DROP POLICY IF EXISTS gw_products_admin_or_superuser ON public.gw_products;
CREATE POLICY gw_products_admin_or_superuser ON public.gw_products
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- Vendor products: owner company or admin/superuser.
DROP POLICY IF EXISTS vendor_own_products ON public.vendor_products;
DROP POLICY IF EXISTS vendor_products_access ON public.vendor_products;
CREATE POLICY vendor_products_access ON public.vendor_products
  USING (
    vendor_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- Price table: owner company or admin/superuser.
DROP POLICY IF EXISTS vendor_own_prices ON public.price_table;
DROP POLICY IF EXISTS price_table_access ON public.price_table;
CREATE POLICY price_table_access ON public.price_table
  USING (
    vendor_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- WA stock: original sharing logic or admin/superuser.
DROP POLICY IF EXISTS wa_stock_own ON public.wa_stock_availability;
DROP POLICY IF EXISTS wa_stock_access ON public.wa_stock_availability;
CREATE POLICY wa_stock_access ON public.wa_stock_availability
  USING (
    reported_by_wa_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.wa_stock_visibility wsv
      WHERE wsv.sharing_wa_id = reported_by_wa_id
        AND wsv.visible_to_wa_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    )
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );


-- ============================================
-- Migration: 012_product_vendor_map_table.sql
-- ============================================
-- Product vendor mapping table for catalog visibility/ownership rules.

CREATE TABLE IF NOT EXISTS public.product_vendor_map (
  gw_product_id UUID PRIMARY KEY REFERENCES public.gw_products(id) ON DELETE CASCADE,
  source_bubble_id TEXT UNIQUE,
  vendor_name TEXT,
  vendor_code TEXT,
  vendor_company_id UUID REFERENCES public.companies(id),
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE public.product_vendor_map ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS product_vendor_map_select_authenticated ON public.product_vendor_map;
CREATE POLICY product_vendor_map_select_authenticated ON public.product_vendor_map
  FOR SELECT
  USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS product_vendor_map_manage_admin ON public.product_vendor_map;
CREATE POLICY product_vendor_map_manage_admin ON public.product_vendor_map
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );


-- ============================================
-- Migration: 013_import_product_vendor_map_seed.sql
-- ============================================
-- Bubble CSV import: product vendor mapping -> public.product_vendor_map
-- Source file: export_All-PRODUCTS--_2026-04-02_00-02-12.csv

WITH src (source_bubble_id, vendor_name, vendor_code) AS (
  VALUES
    ('1740630418082x958611279308431600', 'AC Whalan', '55003-TSGM10032'),
    ('1740632219686x641089828896374800', 'AC Whalan', '55003-TSGM20032'),
    ('1740706015876x436474249215213600', 'AC Whalan', '41045-PE355BEN45PN10'),
    ('1741147989109x712002709632843800', 'AC Whalan', '55000-DPIPESOSCLSC100'),
    ('1741148386400x527055074247835650', 'AC Whalan', '41295-PE355160CONPN10'),
    ('1741749425565x595152904418492400', 'Iplex', 'ABC 123'),
    ('1743573414056x908249900163094400', 'AC Whalan', '41372-PE630280T90TE10'),
    ('1743640890979x789697503796920300', 'AC Whalan', '41362-PE450T90PN10TECHAM'),
    ('1743641263786x671396381316087800', 'AC Whalan', '41100-PE355BEN80PN16HB'),
    ('1743641423583x405174312222326800', 'AC Whalan', '41090-PE450BEN90PN08'),
    ('1743641655641x677300293010194400', 'AC Whalan', '41190-PE250ELB090PN16'),
    ('1743642014081x284126976302383100', 'AC Whalan', '25620-CIBFV450TEGOP'),
    ('1743642363610x641632031091720200', 'AC Whalan', '25620-CIBFV700WGOP'),
    ('1743642868450x784153407958024200', 'AC Whalan', '25623-CIBFV150DFTEGO'),
    ('1743643452312x937097677916602400', 'AC Whalan', '55001-VFF300ACC-E-RS'),
    ('1743644154673x838067126402023400', 'AC Whalan', '55000-DPIPESOSCLSC100'),
    ('1743651247916x744904243611959300', 'AC Whalan', '55003-VG225SL'),
    ('1743651443029x342627103099846660', 'AC Whalan', '55000-FS100'),
    ('1743651630299x806565904938172400', 'Iplex', '55000-SOSOSOT100100'),
    ('1747284672544x777452982412509200', 'Iplex', 'C1034.45F'),
    ('1748244470740x501910227583762400', NULL, 'COUP-225'),
    ('1753430817526x562345519062175550', 'Vinidex', '26930'),
    ('1753430817528x637124244237570200', 'Vinidex', '26931'),
    ('1753430817529x108344699872980450', 'Vinidex', '26939'),
    ('1753430817529x448909138469394370', 'Vinidex', '26941'),
    ('1753430817530x907573760023711100', 'Vinidex', '26912'),
    ('1753430817531x288893201988445800', 'Vinidex', '26932'),
    ('1753430817538x794130994759943000', 'Vinidex', '26902'),
    ('1753430817539x519299663882555300', 'Vinidex', '26934'),
    ('1753430817539x792997898878123000', 'Vinidex', '26935'),
    ('1753430817540x406971592394868900', 'Vinidex', '26949'),
    ('1753430817543x220710320188108450', 'Vinidex', '26906'),
    ('1753430817544x666386956054588800', 'Vinidex', '27323'),
    ('1753430817545x539317246122125200', 'Vinidex', '26977'),
    ('1753430817545x842429074315155700', 'Vinidex', '26900'),
    ('1753430817546x547168710114066100', 'Vinidex', '22205'),
    ('1753430817547x727352826012563500', 'Vinidex', '26980'),
    ('1753430817549x346212374007344830', 'Vinidex', '26984'),
    ('1753430817549x453163502805418200', 'Vinidex', '22209'),
    ('1753430817550x911359402316676500', 'Vinidex', '22203'),
    ('1753430817551x191283286127482900', 'Vinidex', '26844'),
    ('1753430817554x910627877144046000', 'Vinidex', '27060'),
    ('1753430817555x681566308384180500', 'Vinidex', '26936'),
    ('1753430817556x633563495280054700', 'Vinidex', '27062'),
    ('1753430817556x759266438534973200', 'Vinidex', '26938'),
    ('1753430817557x233116192633689100', 'Vinidex', '27301'),
    ('1753430817558x798242077052699800', 'Vinidex', '26954'),
    ('1753430817558x824223910743380900', 'Vinidex', '26909'),
    ('1753430817560x405050574980407400', 'Vinidex', '22206'),
    ('1753430817560x498205493778925500', 'Vinidex', '26955'),
    ('1753430817561x193582501308695580', 'Vinidex', '26956'),
    ('1753430817563x323489688331967800', 'Vinidex', '27348'),
    ('1753430817564x602753808033448700', 'Vinidex', '22210'),
    ('1753430817565x943731334537336600', 'Vinidex', '26841'),
    ('1753430817566x102683835486882640', 'Vinidex', '26660'),
    ('1753430817566x976246603870360300', 'Vinidex', '28893'),
    ('1753430817567x827827237688760600', 'Vinidex', '26661'),
    ('1753430817568x172037961917421500', 'Vinidex', '26842'),
    ('1753430817568x330633839248141800', 'Vinidex', '26573'),
    ('1753430817569x523998259818248450', 'Vinidex', '22245'),
    ('1753430817570x575917751499029000', 'Vinidex', '22231'),
    ('1753430817861x796539828332077700', 'Vinidex', '22246'),
    ('1753430817862x872219846235796000', 'Vinidex', '25331'),
    ('1756360971872x852895806683961900', 'Grange West Flow Control', NULL),
    ('1756360971875x305400690802244400', 'Grange West Flow Control', NULL),
    ('1756360971879x694778441810563800', 'Grange West Flow Control', NULL),
    ('1756360971890x162155808564597100', 'Grange West Flow Control', NULL),
    ('1756360971893x871034301745532900', 'Grange West Flow Control', NULL),
    ('1756360971898x811899495307630800', 'Grange West Flow Control', NULL),
    ('1756360971901x647460804666406800', 'Grange West Flow Control', NULL),
    ('1756360971907x853363346210711500', 'Grange West Flow Control', NULL),
    ('1756360971911x273335199679776160', 'Grange West Flow Control', NULL),
    ('1756360971914x499453385505133060', 'Grange West Flow Control', NULL),
    ('1756360971919x520626986506635300', 'Grange West Flow Control', NULL),
    ('1756360971923x648913354682037000', 'Grange West Flow Control', NULL),
    ('1756360971926x778637557338262000', 'Grange West Flow Control', NULL),
    ('1756360971938x274412512761154080', 'Grange West Flow Control', NULL),
    ('1756360971941x638379758791481200', 'Grange West Flow Control', NULL),
    ('1756360971945x989513885236223100', 'Grange West Flow Control', NULL),
    ('1756360971948x562616960871100700', 'Grange West Flow Control', NULL),
    ('1756360971951x743494904313064100', 'Grange West Flow Control', NULL),
    ('1756360971966x618496313400279200', 'Grange West Flow Control', NULL),
    ('1756360971969x871116382011304600', 'Grange West Flow Control', NULL),
    ('1756360971973x410110441829280900', 'Grange West Flow Control', NULL),
    ('1756360971976x147890778533595900', 'Grange West Flow Control', NULL),
    ('1756360971979x425563351166219140', 'Grange West Flow Control', NULL),
    ('1756360971982x738344186992724400', 'Grange West Flow Control', NULL),
    ('1756360971984x122473812981744420', 'Grange West Flow Control', NULL),
    ('1756360971986x546187420166113400', 'Grange West Flow Control', NULL),
    ('1756360971989x663231758985189500', 'Grange West Flow Control', NULL),
    ('1756360971991x902448149917692200', 'Grange West Flow Control', NULL),
    ('1756360971994x740386677121880300', 'Grange West Flow Control', NULL),
    ('1756360971996x527833872857635500', 'Grange West Flow Control', NULL),
    ('1756360972009x449316820706287900', 'Grange West Flow Control', NULL),
    ('1756360972012x715078802476361000', 'Grange West Flow Control', NULL),
    ('1756360972014x390701061280041040', 'Grange West Flow Control', NULL),
    ('1756360972017x174259849625838940', 'Grange West Flow Control', NULL),
    ('1756360972022x262463259359586140', 'Grange West Flow Control', NULL),
    ('1756360972025x310783639614231800', 'Grange West Flow Control', NULL),
    ('1756360972028x437184737682613900', 'Grange West Flow Control', NULL),
    ('1756360972030x760264383054941200', 'Grange West Flow Control', NULL),
    ('1756360972033x892012391736464900', 'Grange West Flow Control', NULL),
    ('1756360972035x639887275738083600', 'Grange West Flow Control', NULL),
    ('1756360972549x634787799787111700', 'Grange West Flow Control', NULL),
    ('1756360972552x735987279345469800', 'Grange West Flow Control', NULL),
    ('1756360972558x159630367512407780', 'Grange West Flow Control', NULL),
    ('1756360972562x361872695293186300', 'Grange West Flow Control', NULL),
    ('1756360972564x195905241345569760', 'Grange West Flow Control', NULL),
    ('1756360972568x596550460066001400', 'Grange West Flow Control', NULL),
    ('1756360972570x789878532589574300', 'Grange West Flow Control', NULL),
    ('1756360972573x342174770823592060', 'Grange West Flow Control', NULL),
    ('1756360972576x788774464272948000', 'Grange West Flow Control', NULL),
    ('1756360972578x177793794769885300', 'Grange West Flow Control', NULL),
    ('1756360972591x240755654793234370', 'Grange West Flow Control', NULL),
    ('1756360972609x653589175060786700', 'Grange West Flow Control', NULL),
    ('1756360972612x727782206365358100', 'Grange West Flow Control', NULL),
    ('1756360972615x845629783997187100', 'Grange West Flow Control', NULL),
    ('1756360972617x795503214058543800', 'Grange West Flow Control', NULL),
    ('1756360972626x318600252088465660', 'Grange West Flow Control', NULL),
    ('1756360972629x448240202900771500', 'Grange West Flow Control', NULL),
    ('1756360972632x109918388927202180', 'Grange West Flow Control', NULL),
    ('1756360972636x785741388290085000', 'Grange West Flow Control', NULL),
    ('1756360972639x286163375519621800', 'Grange West Flow Control', NULL),
    ('1756360972642x138039484122960420', 'Grange West Flow Control', NULL),
    ('1756360972644x631423290639653800', 'Grange West Flow Control', NULL),
    ('1756360972647x727051165337328600', 'Grange West Flow Control', NULL),
    ('1756360972650x824264677460342400', 'Grange West Flow Control', NULL),
    ('1756360972652x332633430936941200', 'Grange West Flow Control', NULL),
    ('1756360972657x660099999542263800', 'Grange West Flow Control', NULL),
    ('1756360972659x346837855355387260', 'Grange West Flow Control', NULL),
    ('1756360972663x742270940486049400', 'Grange West Flow Control', NULL),
    ('1756360972666x264246071207508540', 'Grange West Flow Control', NULL),
    ('1756360972679x561027320617787400', 'Grange West Flow Control', NULL),
    ('1756360972682x150022163254077250', 'Grange West Flow Control', NULL),
    ('1756360972685x997715036651605000', 'Grange West Flow Control', NULL),
    ('1756360972688x251983475660460200', 'Grange West Flow Control', NULL),
    ('1756360972692x837363888376051100', 'Grange West Flow Control', NULL),
    ('1756360972694x808816832407174800', 'Grange West Flow Control', NULL),
    ('1756360973232x104769201295775710', 'Grange West Flow Control', NULL),
    ('1756360973238x483017241689938750', 'Grange West Flow Control', NULL),
    ('1756360973240x280287522222351550', 'Grange West Flow Control', NULL),
    ('1756360973248x674348421754869900', 'Grange West Flow Control', NULL),
    ('1756360973251x758994002448038700', 'Grange West Flow Control', NULL),
    ('1756360973256x704900843373490400', 'Grange West Flow Control', NULL),
    ('1756360973258x286186367030883970', 'Grange West Flow Control', NULL),
    ('1756360973263x420650646414581200', 'Grange West Flow Control', NULL),
    ('1756360973277x408129605410539200', 'Grange West Flow Control', NULL),
    ('1756360973279x708603534103633700', 'Grange West Flow Control', NULL),
    ('1756360973283x913933202727354600', 'Grange West Flow Control', NULL),
    ('1756360973285x409755545629574300', 'Grange West Flow Control', NULL),
    ('1756360973288x193563185921678880', 'Grange West Flow Control', NULL),
    ('1756360973290x378460910888143170', 'Grange West Flow Control', NULL),
    ('1756360973293x488028309076638850', 'Grange West Flow Control', NULL),
    ('1756360973296x875533296257928600', 'Grange West Flow Control', NULL),
    ('1756360973298x919701330082261900', 'Grange West Flow Control', NULL),
    ('1756360973301x570720863197026400', 'Grange West Flow Control', NULL),
    ('1756360973305x914222550898136300', 'Grange West Flow Control', NULL),
    ('1756360973307x207543783044230600', 'Grange West Flow Control', NULL),
    ('1756360973310x102342139298638340', 'Grange West Flow Control', NULL),
    ('1756360973312x948589265547954400', 'Grange West Flow Control', NULL),
    ('1756360973315x369522656541178900', 'Grange West Flow Control', NULL),
    ('1756360973317x684561731032888700', 'Grange West Flow Control', NULL),
    ('1756360973322x283252802279554850', 'Grange West Flow Control', NULL),
    ('1756360973324x892808200419201500', 'Grange West Flow Control', NULL),
    ('1756360973342x755067191837306600', 'Grange West Flow Control', NULL),
    ('1756360973345x598332235486286600', 'Grange West Flow Control', NULL),
    ('1756360973347x627555128548974000', 'Grange West Flow Control', NULL),
    ('1756360973350x950599049598790700', 'Grange West Flow Control', NULL),
    ('1756360973353x937813676551579300', 'Grange West Flow Control', NULL),
    ('1756360973355x801932520491368100', 'Grange West Flow Control', NULL),
    ('1756360973358x120250287150718720', 'Grange West Flow Control', NULL),
    ('1756360973360x853078731724455000', 'Grange West Flow Control', NULL),
    ('1756360973364x654900239336822100', 'Grange West Flow Control', NULL),
    ('1756360973366x228903207632446200', 'Grange West Flow Control', NULL),
    ('1756360973370x146812167331245700', 'Grange West Flow Control', NULL),
    ('1756360973372x275147073100914240', 'Grange West Flow Control', NULL),
    ('1756360973387x669226996629044240', 'Grange West Flow Control', NULL),
    ('1756360973389x605155540764852100', 'Grange West Flow Control', NULL),
    ('1756360974131x405255768328890900', 'Grange West Flow Control', NULL),
    ('1756360974133x169015893026717820', 'Grange West Flow Control', NULL),
    ('1756360974139x148190255353863200', 'Grange West Flow Control', NULL),
    ('1756360974142x331813648974618800', 'Grange West Flow Control', NULL),
    ('1756360974154x510448345274681100', 'Grange West Flow Control', NULL),
    ('1756360974156x895721538655172000', 'Grange West Flow Control', NULL),
    ('1756360974165x110853945118572380', 'Grange West Flow Control', NULL),
    ('1756360974167x841155960964420000', 'Grange West Flow Control', NULL),
    ('1756360974174x994304924552719600', 'Grange West Flow Control', NULL),
    ('1756360974177x921989257414653000', 'Grange West Flow Control', NULL),
    ('1756360974185x156279444006084400', 'Grange West Flow Control', NULL),
    ('1756360974187x912899645742673300', 'Grange West Flow Control', NULL),
    ('1756360974192x878242424814593300', 'Grange West Flow Control', NULL),
    ('1756360974195x441057532606912830', 'Grange West Flow Control', NULL),
    ('1756360974203x482076174445712060', 'Grange West Flow Control', NULL),
    ('1756360974205x448341606416931460', 'Grange West Flow Control', NULL),
    ('1756360974210x101202850426920240', 'Grange West Flow Control', NULL),
    ('1756360974212x348974179440417700', 'Grange West Flow Control', NULL),
    ('1756360974217x754888710166769700', 'Grange West Flow Control', NULL),
    ('1756360974219x436794156869209540', 'Grange West Flow Control', NULL),
    ('1756360974225x672430716593360500', 'Grange West Flow Control', NULL),
    ('1756360974228x472697808277189100', 'Grange West Flow Control', NULL),
    ('1756360974442x751302837085814500', 'Grange West Flow Control', NULL),
    ('1756360974445x552687330100363200', 'Grange West Flow Control', NULL),
    ('1756360974448x417029934326655940', 'Grange West Flow Control', NULL),
    ('1756360974450x372544316449962000', 'Grange West Flow Control', NULL),
    ('1756360974452x256745154109914800', 'Grange West Flow Control', NULL),
    ('1756360974455x227106936314227500', 'Grange West Flow Control', NULL),
    ('1756360974457x990123000495739800', 'Grange West Flow Control', NULL),
    ('1756360974461x226510807134892480', 'Grange West Flow Control', NULL),
    ('1756360974467x297632385212136960', 'Grange West Flow Control', NULL),
    ('1756360974470x521561170877846700', 'Grange West Flow Control', NULL),
    ('1756360974479x383806742012446460', 'Grange West Flow Control', NULL),
    ('1756360974481x545232621172771840', 'Grange West Flow Control', NULL),
    ('1756360974485x480484540120039040', 'Grange West Flow Control', NULL),
    ('1756360974487x211121091373910340', 'Grange West Flow Control', NULL),
    ('1756360974505x647159368001983900', 'Grange West Flow Control', NULL),
    ('1756360974508x953618513206977700', 'Grange West Flow Control', NULL),
    ('1756360974510x128033571546533710', 'Grange West Flow Control', NULL),
    ('1756360974513x992297430933426700', 'Grange West Flow Control', NULL),
    ('1756360974949x862168734840816000', 'Grange West Flow Control', NULL),
    ('1756360974957x344862423075304300', 'Grange West Flow Control', NULL),
    ('1756360974962x269179552835805860', 'Grange West Flow Control', NULL),
    ('1756360974965x382709799962628800', 'Grange West Flow Control', NULL),
    ('1756360974969x944689967012491500', 'Grange West Flow Control', NULL),
    ('1756360974972x297006446831514560', 'Grange West Flow Control', NULL),
    ('1756360974986x629051967441830900', 'Grange West Flow Control', NULL),
    ('1756360974988x519753118754935100', 'Grange West Flow Control', NULL),
    ('1756360974991x295849852139810300', 'Grange West Flow Control', NULL),
    ('1756360974993x337656092252678800', 'Grange West Flow Control', NULL),
    ('1756360974997x957790214397366700', 'Grange West Flow Control', NULL),
    ('1756360974999x188347553958158500', 'Grange West Flow Control', NULL),
    ('1756360975004x376352029559364100', 'Grange West Flow Control', NULL),
    ('1756360975006x787274313111934800', 'Grange West Flow Control', NULL),
    ('1756360975009x153873986896156500', 'Grange West Flow Control', NULL),
    ('1756360975012x935143590692656100', 'Grange West Flow Control', NULL),
    ('1756360975018x190126179034442620', 'Grange West Flow Control', NULL),
    ('1756360975021x128778534094893040', 'Grange West Flow Control', NULL),
    ('1756360975028x283641757996485150', 'Grange West Flow Control', NULL),
    ('1756360975031x364828517227232960', 'Grange West Flow Control', NULL),
    ('1756360975049x757907633815859700', 'Grange West Flow Control', NULL),
    ('1756360975051x858259295628668300', 'Grange West Flow Control', NULL),
    ('1756360975057x518976033575863740', 'Grange West Flow Control', NULL),
    ('1756360975060x558160061586651300', 'Grange West Flow Control', NULL),
    ('1756360975064x313782000703096450', 'Grange West Flow Control', NULL),
    ('1756360975066x594325798239305300', 'Grange West Flow Control', NULL),
    ('1756360975070x711159530428311400', 'Grange West Flow Control', NULL),
    ('1756360975072x671934264746118400', 'Grange West Flow Control', NULL),
    ('1756360975078x823627098635282300', 'Grange West Flow Control', NULL),
    ('1756360975080x946958095539172100', 'Grange West Flow Control', NULL),
    ('1756360975087x586520140681510700', 'Grange West Flow Control', NULL),
    ('1756360975090x230024114294271400', 'Grange West Flow Control', NULL),
    ('1756360975092x338551995548092900', 'Grange West Flow Control', NULL),
    ('1756360975095x320078997743735040', 'Grange West Flow Control', NULL),
    ('1756360975108x784566439406580100', 'Grange West Flow Control', NULL),
    ('1756360975111x656292228589491000', 'Grange West Flow Control', NULL),
    ('1756360975116x654482219061784700', 'Grange West Flow Control', NULL),
    ('1756360975119x391158630918871940', 'Grange West Flow Control', NULL),
    ('1756360975122x529202956463636900', 'Grange West Flow Control', NULL),
    ('1756360975124x720768555060788500', 'Grange West Flow Control', NULL),
    ('1756360975548x434397881963959100', 'Grange West Flow Control', NULL),
    ('1756360975550x923379605051788200', 'Grange West Flow Control', NULL),
    ('1756360975553x559652374485395840', 'Grange West Flow Control', NULL),
    ('1756360975556x537549737484175100', 'Grange West Flow Control', NULL),
    ('1756360975559x975535630897954800', 'Grange West Flow Control', NULL),
    ('1756360975561x114160469314420260', 'Grange West Flow Control', NULL),
    ('1756360975564x144587606902738300', 'Grange West Flow Control', NULL),
    ('1756360975566x848487005125680100', 'Grange West Flow Control', NULL),
    ('1756360975580x694280949251558000', 'Grange West Flow Control', NULL),
    ('1756360975583x403716906051589950', 'Grange West Flow Control', NULL),
    ('1756360975586x205292225540112160', 'Grange West Flow Control', NULL),
    ('1756360975589x181939684440309600', 'Grange West Flow Control', NULL),
    ('1756360975592x493901895558839900', 'Grange West Flow Control', NULL),
    ('1756360975594x867833442421661800', 'Grange West Flow Control', NULL),
    ('1756360975598x458961094585800060', 'Grange West Flow Control', NULL),
    ('1756360975601x610284473526244500', 'Grange West Flow Control', NULL),
    ('1756360975604x186571878832710660', 'Grange West Flow Control', NULL),
    ('1756360975606x258894384968976000', 'Grange West Flow Control', NULL),
    ('1756360975614x594599656816274800', 'Grange West Flow Control', NULL),
    ('1756360975616x239337061114003100', 'Grange West Flow Control', NULL),
    ('1756360975650x588062411282800500', 'Grange West Flow Control', NULL),
    ('1756360975658x942741216928232000', 'Grange West Flow Control', NULL),
    ('1756360975664x340479501185033200', 'Grange West Flow Control', NULL),
    ('1756360975671x219795559918672960', 'Grange West Flow Control', NULL),
    ('1756360975674x621769429566219300', 'Grange West Flow Control', NULL),
    ('1756360975679x548523088459861500', 'Grange West Flow Control', NULL),
    ('1756360975682x719660838825706900', 'Grange West Flow Control', NULL),
    ('1756360975689x955660362909473800', 'Grange West Flow Control', NULL),
    ('1756360975694x246035036864050500', 'Grange West Flow Control', NULL),
    ('1756360975698x141891739840733330', 'Grange West Flow Control', NULL),
    ('1756360975703x185460252100103200', 'Grange West Flow Control', NULL),
    ('1756360975708x563143563372973760', 'Grange West Flow Control', NULL),
    ('1756360975723x952665327242371300', 'Grange West Flow Control', NULL),
    ('1756360975727x324574351791122370', 'Grange West Flow Control', NULL),
    ('1756360975731x303830495659129540', 'Grange West Flow Control', NULL),
    ('1756360975741x758049710128255200', 'Grange West Flow Control', NULL),
    ('1756360975746x684735194086612900', 'Grange West Flow Control', NULL),
    ('1756360975749x492168315096572800', 'Grange West Flow Control', NULL),
    ('1756360975754x318269552572048450', 'Grange West Flow Control', NULL),
    ('1756360975761x676685372421509000', 'Grange West Flow Control', NULL),
    ('1756360976294x281269420554900450', 'Grange West Flow Control', NULL),
    ('1756360976297x206877225203528260', 'Grange West Flow Control', NULL),
    ('1756360976300x548983566693462600', 'Grange West Flow Control', NULL),
    ('1756360976303x599434629568522900', 'Grange West Flow Control', NULL),
    ('1756360976307x929253455304465500', 'Grange West Flow Control', NULL),
    ('1756360976309x482273466829595400', 'Grange West Flow Control', NULL),
    ('1756360976313x647631440806905200', 'Grange West Flow Control', NULL),
    ('1756360976315x590904669386581400', 'Grange West Flow Control', NULL),
    ('1756360976319x509705508329092200', 'Grange West Flow Control', NULL),
    ('1756360976321x720115376378762900', 'Grange West Flow Control', NULL),
    ('1756360976326x356013526611444800', 'Grange West Flow Control', NULL),
    ('1756360976329x868685362245635500', 'Grange West Flow Control', NULL),
    ('1756360976331x554258827415087500', 'Grange West Flow Control', NULL),
    ('1756360976333x943806962162378600', 'Grange West Flow Control', NULL),
    ('1756360976336x729762169851162200', 'Grange West Flow Control', NULL),
    ('1756360976338x368256876857469000', 'Grange West Flow Control', NULL),
    ('1756360976341x495144105278564540', 'Grange West Flow Control', NULL),
    ('1756360976343x533633708576695360', 'Grange West Flow Control', 'Stuart'),
    ('1756360976360x775990963898516700', 'Grange West Flow Control', NULL),
    ('1756360976363x520234939563457340', 'Grange West Flow Control', NULL),
    ('1756360976366x553205752611434900', 'Grange West Flow Control', NULL),
    ('1756360976368x250544860501851420', 'Grange West Flow Control', NULL),
    ('1756360976372x763399965513780900', 'Grange West Flow Control', NULL),
    ('1756360976374x594788919278022000', 'Grange West Flow Control', NULL),
    ('1756360976377x545382414692859400', 'Grange West Flow Control', NULL),
    ('1756360976379x567820919341219600', 'Grange West Flow Control', NULL),
    ('1756360976383x342474539264797200', 'Grange West Flow Control', NULL),
    ('1756360976386x640801112611720800', 'Grange West Flow Control', NULL),
    ('1756360976389x173257287325711000', 'Grange West Flow Control', NULL),
    ('1756360976391x836506812123243400', 'Grange West Flow Control', NULL),
    ('1756360976394x651201508570400400', 'Grange West Flow Control', NULL),
    ('1756360976397x492208406099328830', 'Grange West Flow Control', NULL),
    ('1756360976401x850703714033974700', 'Grange West Flow Control', NULL),
    ('1756360976403x343318017300935200', 'Grange West Flow Control', NULL),
    ('1756360976415x420382650183732200', 'Grange West Flow Control', NULL),
    ('1756360976418x785532799411987200', 'Grange West Flow Control', NULL),
    ('1756360976422x630602081666294800', 'Grange West Flow Control', NULL),
    ('1756360976424x695522203503325700', 'Grange West Flow Control', NULL),
    ('1756360976428x428048746697970750', 'Grange West Flow Control', NULL),
    ('1756360976430x529086726357971260', 'Grange West Flow Control', NULL),
    ('1756360976656x969573793408054800', 'Grange West Flow Control', NULL),
    ('1756360976658x350549313332158200', 'Grange West Flow Control', NULL),
    ('1756360976678x438677834559255230', 'Grange West Flow Control', NULL),
    ('1756360976680x793946279148498800', 'Grange West Flow Control', NULL),
    ('1756360976687x212377630892669700', 'Grange West Flow Control', NULL),
    ('1756360976690x926354717432295000', 'Grange West Flow Control', NULL),
    ('1756360976695x845329952755122200', 'Grange West Flow Control', NULL),
    ('1756360976698x539415586873330560', 'Grange West Flow Control', NULL),
    ('1756360976700x276857808977277950', 'Grange West Flow Control', NULL),
    ('1756360976712x538171317118179200', 'Grange West Flow Control', NULL),
    ('1756360976715x498464481802285200', 'Grange West Flow Control', NULL),
    ('1756360976717x167278365797885800', 'Grange West Flow Control', NULL),
    ('1756360976720x606963015234840800', 'Grange West Flow Control', NULL),
    ('1756360976729x239762703056737540', 'Grange West Flow Control', NULL),
    ('1756360976732x364972746198998900', 'Grange West Flow Control', NULL),
    ('1756360976734x789311369007375000', 'Grange West Flow Control', NULL),
    ('1756360976736x674278604716538300', 'Grange West Flow Control', NULL),
    ('1756360976746x469369369105815000', 'Grange West Flow Control', NULL),
    ('1756360976748x702425178152609200', 'Grange West Flow Control', NULL),
    ('1756360976751x676600086640865700', 'Grange West Flow Control', NULL),
    ('1756360976754x537828364487815500', 'Grange West Flow Control', NULL),
    ('1756360976757x435523344249735300', 'Grange West Flow Control', NULL),
    ('1756360976759x631750957667572400', 'Grange West Flow Control', NULL),
    ('1756360976762x530120036175443650', 'Grange West Flow Control', NULL),
    ('1756360976768x736285762383430900', 'Grange West Flow Control', NULL),
    ('1756360976770x610916534498854300', 'Grange West Flow Control', NULL),
    ('1756360976775x613733347899018600', 'Grange West Flow Control', NULL),
    ('1756360976777x889792704056737300', 'Grange West Flow Control', NULL),
    ('1756360976780x256888234423597880', 'Grange West Flow Control', NULL),
    ('1756360976783x713623205160833200', 'Grange West Flow Control', NULL),
    ('1756360976789x711052007281242500', 'Grange West Flow Control', NULL),
    ('1756360976791x379095425489361700', 'Grange West Flow Control', NULL),
    ('1756360976794x289055898298318000', 'Grange West Flow Control', NULL),
    ('1756360976796x780986062770035600', 'Grange West Flow Control', NULL),
    ('1756360976799x591293823582290000', 'Grange West Flow Control', NULL),
    ('1756360976801x465372580837054140', 'Grange West Flow Control', NULL),
    ('1756360976803x514816569031300700', 'Grange West Flow Control', NULL),
    ('1756360976806x274134378989888670', 'Grange West Flow Control', NULL),
    ('1756360976808x777695998738436500', 'Grange West Flow Control', NULL),
    ('1756360976824x987497508390908300', 'Grange West Flow Control', NULL),
    ('1756360977451x829308211783641900', 'Grange West Flow Control', NULL),
    ('1756360977453x771406592027465700', 'Grange West Flow Control', NULL),
    ('1756360977458x761964529422251900', 'Grange West Flow Control', NULL),
    ('1756360977460x117394494004015700', 'Grange West Flow Control', NULL),
    ('1756360977465x468171714295658750', 'Grange West Flow Control', NULL),
    ('1756360977467x464418607983663000', 'Grange West Flow Control', NULL),
    ('1756360977471x457161599869670340', 'Grange West Flow Control', NULL),
    ('1756360977473x133980766695856560', 'Grange West Flow Control', NULL),
    ('1756360977475x558275920191780160', 'Grange West Flow Control', NULL),
    ('1756360977483x852683541226779900', 'Grange West Flow Control', NULL),
    ('1756360977488x285914036933641020', 'Grange West Flow Control', NULL),
    ('1756360977491x126066833490938500', 'Grange West Flow Control', NULL),
    ('1756360977494x806769168720020700', 'Grange West Flow Control', NULL),
    ('1756360977497x248912475578301000', 'Grange West Flow Control', NULL),
    ('1756360977500x400011729142572860', 'Grange West Flow Control', NULL),
    ('1756360977502x802079269914746800', 'Grange West Flow Control', NULL),
    ('1756360977508x240899036918339260', 'Grange West Flow Control', NULL),
    ('1756360977511x657333772967609500', 'Grange West Flow Control', NULL),
    ('1756360977513x477481119249095740', 'Grange West Flow Control', NULL),
    ('1756360977520x471386183501313100', 'Grange West Flow Control', NULL),
    ('1756360977526x394694651493241660', 'Grange West Flow Control', NULL),
    ('1756360977541x824513065443952800', 'Grange West Flow Control', NULL),
    ('1756360977546x545536420181381250', 'Grange West Flow Control', NULL),
    ('1756360977550x114851149668093730', 'Grange West Flow Control', NULL),
    ('1756360977553x959858106201277200', 'Grange West Flow Control', NULL),
    ('1756360977559x552391600514164030', 'Grange West Flow Control', NULL),
    ('1756360977561x790951174791563000', 'Grange West Flow Control', NULL),
    ('1756360977563x977541503815801700', 'Grange West Flow Control', NULL),
    ('1756360977566x199882091952827900', 'Grange West Flow Control', NULL),
    ('1756360977568x265288298256296740', 'Grange West Flow Control', NULL),
    ('1756360978903x215138148337560060', 'Grange West Flow Control', NULL),
    ('1756360978906x846617692913973000', 'Grange West Flow Control', NULL),
    ('1756360978909x628069795380708400', 'Grange West Flow Control', NULL),
    ('1756360978912x618524181724557000', 'Grange West Flow Control', NULL),
    ('1756360978914x493565351129097400', 'Grange West Flow Control', NULL),
    ('1756360978917x113528846351276910', 'Grange West Flow Control', NULL),
    ('1756360978919x625721784026675700', 'Grange West Flow Control', NULL),
    ('1756360978922x585062284476511200', 'Grange West Flow Control', NULL),
    ('1756360978924x633355548672879500', 'Grange West Flow Control', NULL),
    ('1756360978927x530572826345143230', 'Grange West Flow Control', NULL),
    ('1756360978936x487767404832284400', 'Grange West Flow Control', NULL),
    ('1756360978938x716269489732494000', 'Grange West Flow Control', NULL),
    ('1756360978942x196075071762730000', 'Grange West Flow Control', NULL),
    ('1756360978962x831755846988891000', 'Grange West Flow Control', NULL),
    ('1756360978964x233944098914063740', 'Grange West Flow Control', NULL),
    ('1756360978968x949578601209177100', 'Grange West Flow Control', NULL),
    ('1756360978971x726874059170503800', 'Grange West Flow Control', NULL),
    ('1756360978986x290652488879081600', 'Grange West Flow Control', NULL),
    ('1756360978989x449896098184111360', 'Grange West Flow Control', NULL),
    ('1756360978998x335449391176027900', 'Grange West Flow Control', NULL),
    ('1756360979010x724436055147570600', 'Grange West Flow Control', NULL),
    ('1756360979012x827704691060296300', 'Grange West Flow Control', NULL),
    ('1756360979018x306822804639173250', 'Grange West Flow Control', NULL),
    ('1756360979020x592944244802655000', 'Grange West Flow Control', NULL),
    ('1756360979023x158107223321529700', 'Grange West Flow Control', NULL),
    ('1756360979026x206703681308377340', 'Grange West Flow Control', NULL),
    ('1756360979029x700153096735930400', 'Grange West Flow Control', NULL),
    ('1756360979031x853150032847240000', 'Grange West Flow Control', NULL),
    ('1756360979035x966240016028499500', 'Grange West Flow Control', NULL),
    ('1756360979037x138596196761540780', 'Grange West Flow Control', NULL),
    ('1756360979041x696431080897348400', 'Grange West Flow Control', NULL),
    ('1756360979043x202692164778760740', 'Grange West Flow Control', NULL),
    ('1756360979046x120007781572483380', 'Grange West Flow Control', NULL),
    ('1756360979048x728895973304231600', 'Grange West Flow Control', NULL),
    ('1756360979051x191832015864834560', 'Grange West Flow Control', NULL),
    ('1756360979068x261375949766572640', 'Grange West Flow Control', NULL),
    ('1756360979071x574429724946578800', 'Grange West Flow Control', NULL),
    ('1756360979078x973674661657038600', 'Grange West Flow Control', NULL),
    ('1756360979080x659756208554068500', 'Grange West Flow Control', NULL),
    ('1756360979350x476841150157180740', 'Grange West Flow Control', NULL),
    ('1756360979598x626013657373627440', 'Grange West Flow Control', NULL),
    ('1756360979605x184186738791367400', 'Grange West Flow Control', NULL),
    ('1756360979608x278302516252910900', 'Grange West Flow Control', NULL),
    ('1756360979613x490757695079582200', 'Grange West Flow Control', NULL),
    ('1756360979616x160816860385804000', 'Grange West Flow Control', NULL),
    ('1756360979619x902379384255354000', 'Grange West Flow Control', NULL),
    ('1756360979621x837277912179350300', 'Grange West Flow Control', NULL),
    ('1756360979640x765103897188642200', 'Grange West Flow Control', NULL),
    ('1756360979643x187578340867332830', 'Grange West Flow Control', NULL),
    ('1756360979647x166859587716672300', 'Grange West Flow Control', NULL),
    ('1756360979651x700040432156773600', 'Grange West Flow Control', NULL),
    ('1756360979656x580070074127070800', 'Grange West Flow Control', NULL),
    ('1756360979659x473719759871530800', 'Grange West Flow Control', NULL),
    ('1756360979662x662734182817632300', 'Grange West Flow Control', NULL),
    ('1756360979665x960081236980458100', 'Grange West Flow Control', NULL),
    ('1756360979679x833275300489421000', 'Grange West Flow Control', NULL),
    ('1756360979682x526321167131022400', 'Grange West Flow Control', NULL),
    ('1756360979686x715160387933051900', 'Grange West Flow Control', NULL),
    ('1756360979688x754207537232631300', 'Grange West Flow Control', NULL),
    ('1756360979692x472206772284677700', 'Grange West Flow Control', NULL),
    ('1756360979697x179281691530228660', 'Grange West Flow Control', NULL),
    ('1756360979701x859769757645977300', 'Grange West Flow Control', NULL),
    ('1756360979704x356240413484246100', 'Grange West Flow Control', NULL),
    ('1756360979718x766566081466518500', 'Grange West Flow Control', NULL),
    ('1756360979721x778934525540546700', 'Grange West Flow Control', NULL),
    ('1756360979724x854535204167833900', 'Grange West Flow Control', NULL),
    ('1756360979726x192716500254858750', 'Grange West Flow Control', NULL),
    ('1756360979731x286555856906265180', 'Grange West Flow Control', NULL),
    ('1756360979734x305704259804824770', 'Grange West Flow Control', NULL),
    ('1756360979740x186434064008362840', 'Grange West Flow Control', NULL),
    ('1756360979746x968062396324032300', 'Grange West Flow Control', NULL),
    ('1756360979749x319470899608029300', 'Grange West Flow Control', NULL),
    ('1756360979753x622599824140372500', 'Grange West Flow Control', NULL),
    ('1756360979755x873060656098439300', 'Grange West Flow Control', NULL),
    ('1756360979758x421125183722321100', 'Grange West Flow Control', NULL),
    ('1756360979763x924093468631813600', 'Grange West Flow Control', NULL),
    ('1756360979766x600241683182811900', 'Grange West Flow Control', NULL),
    ('1756360979783x270604316151681120', 'Grange West Flow Control', NULL),
    ('1756360979786x683031722803528800', 'Grange West Flow Control', NULL),
    ('1756360979789x258341386752035000', 'Grange West Flow Control', NULL),
    ('1756360980216x782036856070873500', 'Grange West Flow Control', NULL),
    ('1756360980219x599254781477340500', 'Grange West Flow Control', NULL),
    ('1756360980226x760287064335840800', 'Grange West Flow Control', NULL),
    ('1756360980228x418259756153839200', 'Grange West Flow Control', NULL),
    ('1756360980234x691401130514582100', 'Grange West Flow Control', NULL),
    ('1756360980236x288337433064952200', 'Grange West Flow Control', NULL),
    ('1756360980240x338967660822278460', 'Grange West Flow Control', NULL),
    ('1756360980242x334657874701853600', 'Grange West Flow Control', NULL),
    ('1756360980252x737047714036357100', 'Grange West Flow Control', NULL),
    ('1756360980254x793372265598506800', 'Grange West Flow Control', NULL),
    ('1756360980260x610666970995244800', 'Grange West Flow Control', NULL),
    ('1756360980262x621481982467854800', 'Grange West Flow Control', NULL),
    ('1756360980266x335797956012333640', 'Grange West Flow Control', NULL),
    ('1756360980268x644646946301444600', 'Grange West Flow Control', NULL),
    ('1756360980272x118330209059101630', 'Grange West Flow Control', NULL),
    ('1756360980274x951145275899161000', 'Grange West Flow Control', NULL),
    ('1756360980279x470935796771838400', 'Grange West Flow Control', NULL),
    ('1756360980281x539854943198829600', 'Grange West Flow Control', NULL),
    ('1756360980285x909544783924680600', 'Grange West Flow Control', NULL),
    ('1756360980287x932601194975562600', 'Grange West Flow Control', NULL),
    ('1756360980293x222891878129313900', 'Grange West Flow Control', NULL),
    ('1756360980295x105292374624654580', 'Grange West Flow Control', NULL),
    ('1756360980299x719658274703417200', 'Grange West Flow Control', NULL),
    ('1756360980301x328015881075906400', 'Grange West Flow Control', NULL),
    ('1756360980305x840734067580427500', 'Grange West Flow Control', NULL),
    ('1756360980344x366678474000612600', 'Grange West Flow Control', NULL),
    ('1756360980346x879655209574834700', 'Grange West Flow Control', NULL),
    ('1756360980351x165399989722942100', 'Grange West Flow Control', NULL),
    ('1756360980353x496073137106552500', 'Grange West Flow Control', NULL),
    ('1756360980358x899666893276404700', 'Grange West Flow Control', NULL),
    ('1756360980363x376976015424078200', 'Grange West Flow Control', NULL),
    ('1756360980365x686361055387127300', 'Grange West Flow Control', NULL),
    ('1756360980368x589249295149263000', 'Grange West Flow Control', NULL),
    ('1756360980371x958547210348257800', 'Grange West Flow Control', NULL),
    ('1756360980373x701696015938490900', 'Grange West Flow Control', NULL),
    ('1756360980376x324006686080290800', 'Grange West Flow Control', NULL),
    ('1756360980378x359775512148276860', 'Grange West Flow Control', NULL),
    ('1756360980382x328721803989981950', 'Grange West Flow Control', NULL),
    ('1756360980384x836586459582807700', 'Grange West Flow Control', NULL),
    ('1756360980390x750337273864266200', 'Grange West Flow Control', NULL),
    ('1756360980882x637150145133421400', 'Grange West Flow Control', NULL),
    ('1756360980884x764806719700740000', 'Grange West Flow Control', NULL),
    ('1756360980891x843944690461748600', 'Grange West Flow Control', NULL),
    ('1756360980908x631233066558274800', 'Grange West Flow Control', NULL),
    ('1756360980910x173940757044161120', 'Grange West Flow Control', NULL),
    ('1756360980914x195437974424296900', 'Grange West Flow Control', NULL),
    ('1756360980917x856790794991596000', 'Grange West Flow Control', NULL),
    ('1756360980920x883058028755121300', 'Grange West Flow Control', NULL),
    ('1756360980923x342331547306742500', 'Grange West Flow Control', NULL),
    ('1756360980925x149355003405438940', 'Grange West Flow Control', NULL),
    ('1756360980931x897375486532840100', 'Grange West Flow Control', NULL),
    ('1756360980934x907174201753514800', 'Grange West Flow Control', NULL),
    ('1756360980937x913518654347476500', 'Grange West Flow Control', NULL),
    ('1756360980939x455600435501653800', 'Grange West Flow Control', NULL),
    ('1756360980944x194165939804079360', 'Grange West Flow Control', NULL),
    ('1756360980946x881802723578597900', 'Grange West Flow Control', NULL),
    ('1756360980950x825997823460810100', 'Grange West Flow Control', NULL),
    ('1756360981375x646831651979612700', 'Grange West Flow Control', NULL),
    ('1756360981378x133939735185774510', 'Grange West Flow Control', NULL),
    ('1756360981381x457864040002828700', 'Grange West Flow Control', NULL),
    ('1756360981387x407254973860145860', 'Grange West Flow Control', NULL),
    ('1756360981390x660471427334695000', 'Grange West Flow Control', NULL),
    ('1756360981392x257121573993675840', 'Grange West Flow Control', NULL),
    ('1756360981395x153238368041429300', 'Grange West Flow Control', NULL),
    ('1756360981398x671076134301681500', 'Grange West Flow Control', NULL),
    ('1756360981405x968702964600829600', 'Grange West Flow Control', NULL),
    ('1756360981407x494280236602060500', 'Grange West Flow Control', NULL),
    ('1756360981412x284084601679537300', 'Grange West Flow Control', NULL),
    ('1756360981427x277413418521234700', 'Grange West Flow Control', NULL),
    ('1756360981430x595163602221165400', 'Grange West Flow Control', NULL),
    ('1756360981433x332100311704796900', 'Grange West Flow Control', NULL),
    ('1756360981435x635488822944427760', 'Grange West Flow Control', NULL),
    ('1756360981441x575253972870436860', 'Grange West Flow Control', NULL),
    ('1756360981448x348695530227814300', 'Grange West Flow Control', NULL),
    ('1756360981451x568898786957082750', 'Grange West Flow Control', NULL),
    ('1756360981456x420727952064088500', 'Grange West Flow Control', NULL),
    ('1756360981459x555098930409693400', 'Grange West Flow Control', NULL),
    ('1756360981462x302293856070652740', 'Grange West Flow Control', NULL),
    ('1756360981464x756840468722617100', 'Grange West Flow Control', NULL),
    ('1756360981476x422105970166688260', 'Grange West Flow Control', NULL),
    ('1756360981930x859124017796467200', 'Grange West Flow Control', NULL),
    ('1756360981935x902848757434313300', 'Grange West Flow Control', NULL),
    ('1756360981939x945575524359184100', 'Grange West Flow Control', NULL),
    ('1756360981945x338349176197905200', 'Grange West Flow Control', NULL),
    ('1756360981951x317196486289495800', 'Grange West Flow Control', NULL),
    ('1756360982080x801174509715659500', 'Grange West Flow Control', NULL),
    ('1756360982082x768251123551597700', 'Grange West Flow Control', NULL),
    ('1756360982086x803430886983730600', 'Grange West Flow Control', NULL),
    ('1756360982088x876183022417975200', 'Grange West Flow Control', NULL),
    ('1756360982093x867228227559007500', 'Grange West Flow Control', NULL),
    ('1756360982100x292324989107772350', 'Grange West Flow Control', NULL),
    ('1756360982103x466702946549645700', 'Grange West Flow Control', NULL),
    ('1756360982107x236278748790264220', 'Grange West Flow Control', NULL),
    ('1756360982109x325476029807420160', 'Grange West Flow Control', NULL),
    ('1756360982117x928896452110862700', 'Grange West Flow Control', NULL),
    ('1756360982130x927573463224398000', 'Grange West Flow Control', NULL),
    ('1756360982152x396349840136724500', 'Grange West Flow Control', NULL),
    ('1756360982169x363876585540761300', 'Grange West Flow Control', NULL),
    ('1756360982172x926241781574771700', 'Grange West Flow Control', NULL),
    ('1756360982176x621722187020350200', 'Grange West Flow Control', NULL),
    ('1756360982182x782768340326216200', 'Grange West Flow Control', NULL),
    ('1756360982184x987258055062339700', 'Grange West Flow Control', NULL),
    ('1756360982196x488109791050329150', 'Grange West Flow Control', NULL),
    ('1756360982199x901972563309080700', 'Grange West Flow Control', NULL),
    ('1756360982203x299071087008397900', 'Grange West Flow Control', NULL),
    ('1756360982205x256545092783684770', 'Grange West Flow Control', NULL),
    ('1756360982209x585278735779653100', 'Grange West Flow Control', NULL),
    ('1756360982218x277421381886884700', 'Grange West Flow Control', NULL),
    ('1756360982221x112560824056991740', 'Grange West Flow Control', NULL),
    ('1756360982224x668539993902621300', 'Grange West Flow Control', NULL),
    ('1756360982227x149301889291411740', 'Grange West Flow Control', NULL),
    ('1756360982230x475675574637797900', 'Grange West Flow Control', NULL),
    ('1756360982233x161762098051350560', 'Grange West Flow Control', NULL),
    ('1756360982255x110662203404661600', 'Grange West Flow Control', NULL),
    ('1756360982258x897733765972499600', 'Grange West Flow Control', NULL),
    ('1756360982265x394685701897641300', 'Grange West Flow Control', NULL),
    ('1756360982268x829049615539236600', 'Grange West Flow Control', NULL),
    ('1756360982271x178889754826732740', 'Grange West Flow Control', NULL),
    ('1756360982281x771653606228488800', 'Grange West Flow Control', NULL),
    ('1756360982283x497580319152526100', 'Grange West Flow Control', NULL),
    ('1756360982797x652976597188098700', 'Grange West Flow Control', NULL),
    ('1756360982801x732931840162424600', 'Grange West Flow Control', NULL),
    ('1756360982803x111238122426632780', 'Grange West Flow Control', NULL),
    ('1756360982808x667880886318075900', 'Grange West Flow Control', NULL),
    ('1756360982824x485315697828320200', 'Grange West Flow Control', NULL),
    ('1756360982827x186924486967590100', 'Grange West Flow Control', NULL),
    ('1756360982831x683125668587220500', 'Grange West Flow Control', NULL),
    ('1756360982834x814763139997057400', 'Grange West Flow Control', NULL),
    ('1756360982838x357813477978448300', 'Grange West Flow Control', NULL),
    ('1756360982841x533551853610202000', 'Grange West Flow Control', NULL),
    ('1756360982846x349869492681489800', 'Grange West Flow Control', NULL),
    ('1756360982850x994304957455720100', 'Grange West Flow Control', NULL),
    ('1756360982852x931252026328639500', 'Grange West Flow Control', NULL),
    ('1756360982856x616259913471053800', 'Grange West Flow Control', NULL),
    ('1756360982859x251324590835200860', 'Grange West Flow Control', NULL),
    ('1756360982864x610835487943368600', 'Grange West Flow Control', NULL),
    ('1756360982866x945483103274954900', 'Grange West Flow Control', NULL),
    ('1756360982874x448234962933733600', 'Grange West Flow Control', NULL),
    ('1756360982877x217741231220129200', 'Grange West Flow Control', NULL),
    ('1756360982881x684272883617493400', 'Grange West Flow Control', NULL),
    ('1756360982890x491627322897800960', 'Grange West Flow Control', NULL),
    ('1756360982903x114968450836945300', 'Grange West Flow Control', NULL),
    ('1756360982906x434352465177780800', 'Grange West Flow Control', NULL),
    ('1756360982909x183422866525246430', 'Grange West Flow Control', NULL),
    ('1756360982912x972019656204869800', 'Grange West Flow Control', NULL),
    ('1756360982915x881080891784946700', 'Grange West Flow Control', NULL),
    ('1756360982918x270555539107476540', 'Grange West Flow Control', NULL),
    ('1756360982929x691499932232989300', 'Grange West Flow Control', NULL),
    ('1756360982932x434812941449669950', 'Grange West Flow Control', NULL),
    ('1756360982935x674436207900774100', 'Grange West Flow Control', NULL),
    ('1756360982939x382057252624576900', 'Grange West Flow Control', NULL),
    ('1756360982942x954848407294199800', 'Grange West Flow Control', NULL),
    ('1756360982944x705434117990096000', 'Grange West Flow Control', NULL),
    ('1756360982948x374501123662035900', 'Grange West Flow Control', NULL),
    ('1756360982950x875919824211728100', 'Grange West Flow Control', NULL),
    ('1756360982956x907402317812492400', 'Grange West Flow Control', NULL),
    ('1756360982959x206869868799264740', 'Grange West Flow Control', NULL),
    ('1756360982963x370330272649955500', 'Grange West Flow Control', NULL),
    ('1756360982966x206412372543837600', 'Grange West Flow Control', NULL),
    ('1756360982969x396217424714651100', 'Grange West Flow Control', NULL),
    ('1756360983220x513217639284052000', 'Grange West Flow Control', NULL),
    ('1756360983227x907968393519209300', 'Grange West Flow Control', NULL),
    ('1756360983230x381437151780217300', 'Grange West Flow Control', NULL),
    ('1756360983247x168560932666081500', 'Grange West Flow Control', NULL),
    ('1756360983250x814313826463284500', 'Grange West Flow Control', NULL),
    ('1756360983252x762553837337394200', 'Grange West Flow Control', NULL),
    ('1756360983255x278202390169839400', 'Grange West Flow Control', NULL),
    ('1756360983259x422318894512422800', 'Grange West Flow Control', NULL),
    ('1756360983261x143022574308307550', 'Grange West Flow Control', NULL),
    ('1756360983263x988439286844886400', 'Grange West Flow Control', NULL),
    ('1756360983268x365594735535677440', 'Grange West Flow Control', NULL),
    ('1756360983277x182353134393023140', 'Grange West Flow Control', NULL),
    ('1756360983279x608725727492776700', 'Grange West Flow Control', NULL),
    ('1756360983282x480380274125621300', 'Grange West Flow Control', NULL),
    ('1756360983284x255854016358216800', 'Grange West Flow Control', NULL),
    ('1756360983295x597281591733615400', 'Grange West Flow Control', NULL),
    ('1756360983307x806736055080730500', 'Grange West Flow Control', NULL),
    ('1756360983320x264907804294734370', 'Grange West Flow Control', NULL),
    ('1756360983333x365063389938639940', 'Grange West Flow Control', NULL),
    ('1756360983342x444490741149912600', 'Grange West Flow Control', NULL),
    ('1756360983357x760565012220932900', 'Grange West Flow Control', NULL),
    ('1756360983360x941819152781587800', 'Grange West Flow Control', NULL),
    ('1756360983363x915948492396498700', 'Grange West Flow Control', NULL),
    ('1756360983365x577787582081274100', 'Grange West Flow Control', NULL),
    ('1756360983367x521945832319912640', 'Grange West Flow Control', NULL),
    ('1756360983370x635409200967789800', 'Grange West Flow Control', NULL),
    ('1756360983547x491131163429712200', 'Grange West Flow Control', NULL),
    ('1756360983550x560124572779643600', 'Grange West Flow Control', NULL),
    ('1756360983558x303431244516969540', 'Grange West Flow Control', NULL),
    ('1756360983560x721826786309818000', 'Grange West Flow Control', NULL),
    ('1756360983564x641288776711808100', 'Grange West Flow Control', NULL),
    ('1756360983574x981074666652267000', 'Grange West Flow Control', NULL),
    ('1756360983586x215860902209139330', 'Grange West Flow Control', NULL),
    ('1756360983601x841935990806190100', 'Grange West Flow Control', NULL),
    ('1756360983603x168155883946024640', 'Grange West Flow Control', NULL),
    ('1756360983607x220778318125309570', 'Grange West Flow Control', NULL),
    ('1756360983610x728688199545846500', 'Grange West Flow Control', NULL),
    ('1756360983613x439702266186373440', 'Grange West Flow Control', NULL),
    ('1756360983616x730709247794459600', 'Grange West Flow Control', NULL),
    ('1756360983622x424593500194355500', 'Grange West Flow Control', NULL),
    ('1756360984063x889537394711576600', 'Grange West Flow Control', NULL),
    ('1756360984066x352276411842445500', 'Grange West Flow Control', NULL),
    ('1756360984071x948085832120970400', 'Grange West Flow Control', NULL),
    ('1756360984073x639602495799810000', 'Grange West Flow Control', NULL),
    ('1756360984082x533114541829954750', 'Grange West Flow Control', NULL),
    ('1756360984084x270792372512116200', 'Grange West Flow Control', NULL),
    ('1756360984090x106523974411886200', 'Grange West Flow Control', NULL),
    ('1756360984092x281723180651480840', 'Grange West Flow Control', NULL),
    ('1756360984096x918257351676498000', 'Grange West Flow Control', NULL),
    ('1756360984099x311980443062804800', 'Grange West Flow Control', NULL),
    ('1756360984105x686515616002172400', 'Grange West Flow Control', NULL),
    ('1756360984117x291768988349288000', 'Grange West Flow Control', NULL),
    ('1756360984119x871378108442351000', 'Grange West Flow Control', NULL),
    ('1756360984125x809911831458321200', 'Grange West Flow Control', NULL),
    ('1756360984127x469107345241010800', 'Grange West Flow Control', NULL),
    ('1756360984130x553672817995570100', 'Grange West Flow Control', NULL),
    ('1756360984132x498578016661432000', 'Grange West Flow Control', NULL),
    ('1756360984134x972354655596137600', 'Grange West Flow Control', NULL),
    ('1756360984138x596344014426941400', 'Grange West Flow Control', NULL),
    ('1756360984141x985326510571876100', 'Grange West Flow Control', NULL),
    ('1756360984144x434150447574278140', 'Grange West Flow Control', NULL),
    ('1756360984146x101430275822886660', 'Grange West Flow Control', NULL),
    ('1756360984155x125814485052477170', 'Grange West Flow Control', NULL),
    ('1756360984158x967326166425656300', 'Grange West Flow Control', NULL),
    ('1756360984170x853190366253331000', 'Grange West Flow Control', NULL),
    ('1756360984184x164307771415714180', 'Grange West Flow Control', NULL),
    ('1756360984187x562752072592627400', 'Grange West Flow Control', NULL),
    ('1756360984190x839805415361681700', 'Grange West Flow Control', NULL),
    ('1756360984192x172415783073421000', 'Grange West Flow Control', NULL),
    ('1756360984194x423513005817143940', 'Grange West Flow Control', NULL),
    ('1756360984199x988632297584833200', 'Grange West Flow Control', NULL),
    ('1756360984202x413864974952831800', 'Grange West Flow Control', NULL),
    ('1756360984204x897436384910486000', 'Grange West Flow Control', NULL),
    ('1756360984206x455510158682126660', 'Grange West Flow Control', NULL),
    ('1756360984209x662136053616780700', 'Grange West Flow Control', NULL),
    ('1756360984211x373482407305419700', 'Grange West Flow Control', NULL),
    ('1756360984214x507081564423681500', 'Grange West Flow Control', NULL),
    ('1756360984216x206491102727150750', 'Grange West Flow Control', NULL),
    ('1756360984218x884465615906358100', 'Grange West Flow Control', NULL),
    ('1756360984221x779663093927668400', 'Grange West Flow Control', NULL),
    ('1756360984453x520784798474494660', 'Grange West Flow Control', NULL),
    ('1756360984456x954338763105147900', 'Grange West Flow Control', NULL),
    ('1756360984463x496063835867276700', 'Grange West Flow Control', NULL),
    ('1756360984480x610726448625430900', 'Grange West Flow Control', NULL),
    ('1756360984482x988934269729446700', 'Grange West Flow Control', NULL),
    ('1756360984488x387774073280857660', 'Grange West Flow Control', NULL),
    ('1756360984503x940448073545598700', 'Grange West Flow Control', NULL),
    ('1756360984508x539810594967679940', 'Grange West Flow Control', NULL),
    ('1756360984518x818053935137596800', 'Grange West Flow Control', NULL),
    ('1756360984520x854902270175570200', 'Grange West Flow Control', NULL),
    ('1756360984523x414811787517695100', 'Grange West Flow Control', NULL),
    ('1756360984526x558072707246414000', 'Grange West Flow Control', NULL),
    ('1756360984547x913221113639242100', 'Grange West Flow Control', NULL),
    ('1756360984563x410470091945852160', 'Grange West Flow Control', NULL),
    ('1756360984566x725503111358690600', 'Grange West Flow Control', NULL),
    ('1756360984580x250885690310664900', 'Grange West Flow Control', NULL),
    ('1756360984583x245875586385417860', 'Grange West Flow Control', NULL),
    ('1756360984586x945804233283764200', 'Grange West Flow Control', NULL),
    ('1756360984590x831505688411410000', 'Grange West Flow Control', NULL),
    ('1756360984592x682827432822284800', 'Grange West Flow Control', NULL),
    ('1756360984595x169481394510892380', 'Grange West Flow Control', NULL),
    ('1756360984597x483329518636989060', 'Grange West Flow Control', NULL),
    ('1756360984603x260801539369455400', 'Grange West Flow Control', NULL),
    ('1756360984605x236475024912008000', 'Grange West Flow Control', NULL),
    ('1756360984608x492907580103509900', 'Grange West Flow Control', NULL),
    ('1756360984610x924725100494286100', 'Grange West Flow Control', NULL),
    ('1756360984613x869163548610585500', 'Grange West Flow Control', NULL),
    ('1756360984619x814522735917320400', 'Grange West Flow Control', NULL),
    ('1756360984623x211886590070047520', 'Grange West Flow Control', NULL),
    ('1756360984625x297136929938066800', 'Grange West Flow Control', NULL),
    ('1756360984630x667120084725121300', 'Grange West Flow Control', NULL),
    ('1756360984632x583227329091527300', 'Grange West Flow Control', NULL),
    ('1756360984635x370119673480080260', 'Grange West Flow Control', NULL),
    ('1756360984637x582908118995748560', 'Grange West Flow Control', NULL),
    ('1756360984644x612524127999262800', 'Grange West Flow Control', NULL),
    ('1756360984646x881733352135226400', 'Grange West Flow Control', NULL),
    ('1756360984649x466140751788955100', 'Grange West Flow Control', NULL),
    ('1756360984663x541821058197580860', 'Grange West Flow Control', NULL),
    ('1756360984982x504535324086461800', 'Grange West Flow Control', NULL),
    ('1756360984990x227242006570830940', 'Grange West Flow Control', NULL),
    ('1756360984994x137670457929073730', 'Grange West Flow Control', NULL),
    ('1756360985000x408989520678669600', 'Grange West Flow Control', NULL),
    ('1756360985003x885129095269729300', 'Grange West Flow Control', NULL),
    ('1756360985007x740389253795404700', 'Grange West Flow Control', NULL),
    ('1756360985009x249086425104870800', 'Grange West Flow Control', NULL),
    ('1756360985012x423662296604379260', 'Grange West Flow Control', NULL),
    ('1756360985026x132312050466969250', 'Grange West Flow Control', NULL),
    ('1756360985040x325353122346676350', 'Grange West Flow Control', NULL),
    ('1756360985054x376258620599730940', 'Grange West Flow Control', NULL),
    ('1756360985056x708140454445136900', 'Grange West Flow Control', NULL),
    ('1756360985060x105938236241160940', 'Grange West Flow Control', NULL),
    ('1756360985074x353856331495363140', 'Grange West Flow Control', NULL),
    ('1756360985076x992267083147761200', 'Grange West Flow Control', NULL),
    ('1756360985079x453167654839453440', 'Grange West Flow Control', NULL),
    ('1756360985081x241238918050704640', 'Grange West Flow Control', NULL),
    ('1756360985096x106365895460856620', 'Grange West Flow Control', NULL),
    ('1756360985099x136926315476401100', 'Grange West Flow Control', NULL),
    ('1756360985102x467458771242410940', 'Grange West Flow Control', NULL),
    ('1756360985104x459363237601824640', 'Grange West Flow Control', NULL),
    ('1756360985107x631687121243052400', 'Grange West Flow Control', NULL),
    ('1756360985109x874496823150417200', 'Grange West Flow Control', NULL),
    ('1756360985112x688068366748167600', 'Grange West Flow Control', NULL),
    ('1756360985115x519348253987228740', 'Grange West Flow Control', NULL),
    ('1756360985117x425751846369555300', 'Grange West Flow Control', NULL),
    ('1756360985120x911861539537578900', 'Grange West Flow Control', NULL),
    ('1756360985122x381716357619975550', 'Grange West Flow Control', NULL),
    ('1756360985127x201008873747896770', 'Grange West Flow Control', NULL),
    ('1756360985129x896662330048997800', 'Grange West Flow Control', NULL),
    ('1756360985132x402479698576763300', 'Grange West Flow Control', NULL),
    ('1756360985134x582593930869733600', 'Grange West Flow Control', NULL),
    ('1756360985140x787551805564103800', 'Grange West Flow Control', NULL),
    ('1756360985142x864456314621006100', 'Grange West Flow Control', NULL),
    ('1756360985145x727633080721486000', 'Grange West Flow Control', NULL),
    ('1756360985147x383807900030921150', 'Grange West Flow Control', NULL),
    ('1756360985149x700934817765411800', 'Grange West Flow Control', NULL),
    ('1756360985152x744501721194994400', 'Grange West Flow Control', NULL),
    ('1756360985386x653047400512915000', 'Grange West Flow Control', NULL),
    ('1756360985398x929359698464719000', 'Grange West Flow Control', NULL),
    ('1756360985407x275560922096000930', 'Grange West Flow Control', NULL),
    ('1756360985410x811336853697656200', 'Grange West Flow Control', NULL),
    ('1756360985413x658617631364011800', 'Grange West Flow Control', NULL),
    ('1756360985416x262844362611724960', 'Grange West Flow Control', NULL),
    ('1756360985429x413817633047698100', 'Grange West Flow Control', NULL),
    ('1756360985432x100064490335727060', 'Grange West Flow Control', NULL),
    ('1756360985441x130609965847137360', 'Grange West Flow Control', NULL),
    ('1756360985447x715903845609229400', 'Grange West Flow Control', NULL),
    ('1756360985449x295591863778487800', 'Grange West Flow Control', NULL),
    ('1756360985454x929766686409029900', 'Grange West Flow Control', NULL),
    ('1756360985456x169782893430016500', 'Grange West Flow Control', NULL),
    ('1756360985459x866527090517708500', 'Grange West Flow Control', NULL),
    ('1756360985472x294305427270731260', 'Grange West Flow Control', NULL),
    ('1756360985484x816603955394250400', 'Grange West Flow Control', NULL),
    ('1756360985487x128429154404140500', 'Grange West Flow Control', NULL),
    ('1756360985491x393897169106871360', 'Grange West Flow Control', NULL),
    ('1756360985493x312627065387639940', 'Grange West Flow Control', NULL),
    ('1756360985639x445984636319949760', 'Grange West Flow Control', NULL),
    ('1756360985675x199115477061335700', 'Grange West Flow Control', NULL),
    ('1756360985678x378372798910307650', 'Grange West Flow Control', NULL),
    ('1756360985683x560893612288445400', 'Grange West Flow Control', NULL),
    ('1756360985698x212162861184071140', 'Grange West Flow Control', NULL),
    ('1756360985701x318252299470617400', 'Grange West Flow Control', NULL),
    ('1756360985705x329077267595368400', 'Grange West Flow Control', NULL),
    ('1756360985707x458458952654848600', 'Grange West Flow Control', NULL),
    ('1756360985713x732427349548483200', 'Grange West Flow Control', NULL),
    ('1756360985715x257429981386165340', 'Grange West Flow Control', NULL),
    ('1756360985718x643073483731755300', 'Grange West Flow Control', NULL),
    ('1756360985721x302392084237872900', 'Grange West Flow Control', NULL),
    ('1756360985724x663816601107907800', 'Grange West Flow Control', NULL),
    ('1756360985727x659928255379508700', 'Grange West Flow Control', NULL),
    ('1756360985729x751712214594686500', 'Grange West Flow Control', NULL),
    ('1756360985733x205577000260322560', 'Grange West Flow Control', NULL),
    ('1756360985736x878470301114971500', 'Grange West Flow Control', NULL),
    ('1756360985738x931780604082818400', 'Grange West Flow Control', NULL),
    ('1756360986248x346425519575932500', 'Grange West Flow Control', NULL),
    ('1756360986255x203998334718025400', 'Grange West Flow Control', NULL),
    ('1756360986258x580013256102445100', 'Grange West Flow Control', NULL),
    ('1756360986261x370281742963508540', 'Grange West Flow Control', NULL),
    ('1756360986264x602720593262642300', 'Grange West Flow Control', NULL),
    ('1756360986271x211320036368070720', 'Grange West Flow Control', NULL),
    ('1756360986273x620081090803070300', 'Grange West Flow Control', NULL),
    ('1756360986278x646746641588549000', 'Grange West Flow Control', NULL),
    ('1756360986284x269742051771784580', 'Grange West Flow Control', NULL),
    ('1756360986287x258847090441856930', 'Grange West Flow Control', NULL),
    ('1756360986291x142329448206994110', 'Grange West Flow Control', NULL),
    ('1756360986295x606483842364539800', 'Grange West Flow Control', NULL),
    ('1756360986297x760013243967453800', 'Grange West Flow Control', NULL),
    ('1756360986301x459618771920900000', 'Grange West Flow Control', NULL),
    ('1756360986303x657605871462079100', 'Grange West Flow Control', NULL),
    ('1756360986309x710468698322762400', 'Grange West Flow Control', NULL),
    ('1756360986312x811189034057905300', 'Grange West Flow Control', NULL),
    ('1756360986315x175313155476464860', 'Grange West Flow Control', NULL),
    ('1756360986318x105210301299346380', 'Grange West Flow Control', NULL),
    ('1756360986323x812495713139793800', 'Grange West Flow Control', NULL),
    ('1756360986327x479366618059325440', 'Grange West Flow Control', NULL),
    ('1756360986330x140115322629181810', 'Grange West Flow Control', NULL),
    ('1756360986333x999797047567268000', 'Grange West Flow Control', NULL),
    ('1756360986335x256692013550402720', 'Grange West Flow Control', NULL),
    ('1756360986338x596106428125630700', 'Grange West Flow Control', NULL),
    ('1756360986340x434186424147389800', 'Grange West Flow Control', NULL),
    ('1756360986343x525832586514667300', 'Grange West Flow Control', NULL),
    ('1756360986345x145020382700709040', 'Grange West Flow Control', NULL),
    ('1756360986349x899416553081278100', 'Grange West Flow Control', NULL),
    ('1756360986351x995920300046633500', 'Grange West Flow Control', NULL),
    ('1756360986357x506686100396122700', 'Grange West Flow Control', NULL),
    ('1756360986359x236911320920238920', 'Grange West Flow Control', NULL),
    ('1756360986363x243701902112304350', 'Grange West Flow Control', NULL),
    ('1756360986365x780088782194706400', 'Grange West Flow Control', NULL),
    ('1756360986368x143388493637288450', 'Grange West Flow Control', NULL),
    ('1756360986370x434749310976633400', 'Grange West Flow Control', NULL),
    ('1756360986373x114718119906114460', 'Grange West Flow Control', NULL),
    ('1756360986376x700126159825946700', 'Grange West Flow Control', NULL),
    ('1756360986381x684927778269592400', 'Grange West Flow Control', NULL),
    ('1756360986385x480858032247430300', 'Grange West Flow Control', NULL),
    ('1756360986803x476776803382608060', 'Grange West Flow Control', NULL),
    ('1756360986805x768412336926986600', 'Grange West Flow Control', NULL),
    ('1756360986811x161071609478333540', 'Grange West Flow Control', NULL),
    ('1756360986814x164981219773989500', 'Grange West Flow Control', NULL),
    ('1756360986817x593305700072885900', 'Grange West Flow Control', NULL),
    ('1756360986819x771592631267643800', 'Grange West Flow Control', NULL),
    ('1756360986823x731808056619246200', 'Grange West Flow Control', NULL),
    ('1756360986826x972442130744316300', 'Grange West Flow Control', NULL),
    ('1756360986829x615401899707628240', 'Grange West Flow Control', NULL),
    ('1756360986831x760205595647532000', 'Grange West Flow Control', NULL),
    ('1756360986835x599677567322177900', 'Grange West Flow Control', NULL),
    ('1756360986838x824320045821803400', 'Grange West Flow Control', NULL),
    ('1756360986840x518422103584623040', 'Grange West Flow Control', NULL),
    ('1756360986842x316119078250104450', 'Grange West Flow Control', NULL),
    ('1756360986845x829152822540604400', 'Grange West Flow Control', NULL),
    ('1756360986847x726085572180736400', 'Grange West Flow Control', NULL),
    ('1756360986852x694568379048968300', 'Grange West Flow Control', NULL),
    ('1756360986854x892009368379548000', 'Grange West Flow Control', NULL),
    ('1756360986856x444187896391474940', 'Grange West Flow Control', NULL),
    ('1756360986860x759772579849225000', 'Grange West Flow Control', NULL),
    ('1756360986864x981591167160901200', 'Grange West Flow Control', NULL),
    ('1756360986866x590265349366775300', 'Grange West Flow Control', NULL),
    ('1756360986869x698080643501171300', 'Grange West Flow Control', NULL),
    ('1756360986871x983600839222345600', 'Grange West Flow Control', NULL),
    ('1756360986873x427424328437387970', 'Grange West Flow Control', NULL),
    ('1756360986875x326884533149289760', 'Grange West Flow Control', NULL),
    ('1756360986878x752462941026697000', 'Grange West Flow Control', NULL),
    ('1756360986880x976409458109062800', 'Grange West Flow Control', NULL),
    ('1756360986882x748544517417149400', 'Grange West Flow Control', NULL),
    ('1756360986885x503138515445086460', 'Grange West Flow Control', NULL),
    ('1756360986890x669226526278284200', 'Grange West Flow Control', NULL),
    ('1756360986892x558123663264246800', 'Grange West Flow Control', NULL),
    ('1756360986895x238437732897088580', 'Grange West Flow Control', NULL),
    ('1756360986897x487129136053033660', 'Grange West Flow Control', NULL),
    ('1756360986900x996941943874032400', 'Grange West Flow Control', NULL),
    ('1756360986902x314032200101513660', 'Grange West Flow Control', NULL),
    ('1756360986904x759789160369345700', 'Grange West Flow Control', NULL),
    ('1756360986907x162974652699759520', 'Grange West Flow Control', NULL),
    ('1756360986909x808355147847930200', 'Grange West Flow Control', NULL),
    ('1756360986915x745405285227974700', 'Grange West Flow Control', NULL),
    ('1756360987129x199923935775636600', 'Grange West Flow Control', NULL),
    ('1756360987133x608711588510074200', 'Grange West Flow Control', NULL),
    ('1756360987135x694538615192374000', 'Grange West Flow Control', NULL),
    ('1756360987139x351193362843491140', 'Grange West Flow Control', NULL),
    ('1756360987142x114979381334217920', 'Grange West Flow Control', NULL),
    ('1756360987147x191359693396120350', 'Grange West Flow Control', NULL),
    ('1756360987149x417723569779378200', 'Grange West Flow Control', NULL),
    ('1756360987153x835102606035398500', 'Grange West Flow Control', NULL),
    ('1756360987155x880303731844593200', 'Grange West Flow Control', NULL),
    ('1756360987161x291912257341532000', 'Grange West Flow Control', NULL),
    ('1756360987165x642739565545634400', 'Grange West Flow Control', NULL),
    ('1756360987169x536713400331126300', 'Grange West Flow Control', NULL),
    ('1756360987171x531335788737249860', 'Grange West Flow Control', NULL),
    ('1756360987174x700042324758622960', 'Grange West Flow Control', NULL),
    ('1756360987177x813923750864553900', 'Grange West Flow Control', NULL),
    ('1756360987180x559426463442724400', 'Grange West Flow Control', NULL),
    ('1756360987183x334829693130057600', 'Grange West Flow Control', NULL),
    ('1756360987188x315248911366771140', 'Grange West Flow Control', NULL),
    ('1756360987194x593571254501588100', 'Grange West Flow Control', NULL),
    ('1756360987197x236635086978028030', 'Grange West Flow Control', NULL),
    ('1756360987202x159956900644865340', 'Grange West Flow Control', NULL),
    ('1756360987206x448728223358978240', 'Grange West Flow Control', NULL),
    ('1756360987208x762802929491874800', 'Grange West Flow Control', NULL),
    ('1756360987211x460180970066891100', 'Grange West Flow Control', NULL),
    ('1756360987214x854129126355541800', 'Grange West Flow Control', NULL),
    ('1756360987217x706647289685626000', 'Grange West Flow Control', NULL),
    ('1756360987219x912843767551670000', 'Grange West Flow Control', NULL),
    ('1756360987223x635022997750669400', 'Grange West Flow Control', NULL),
    ('1756360987226x476137184896239500', 'Grange West Flow Control', NULL),
    ('1756360987229x722837851614649000', 'Grange West Flow Control', NULL),
    ('1756360987237x534477400604749440', 'Grange West Flow Control', NULL),
    ('1756360987241x299658905144627900', 'Grange West Flow Control', NULL),
    ('1756360987244x272594636287498700', 'Grange West Flow Control', NULL),
    ('1756360987248x961407698795255600', 'Grange West Flow Control', NULL),
    ('1756360987251x294956424358321800', 'Grange West Flow Control', NULL),
    ('1756360987255x828153603873045800', 'Grange West Flow Control', NULL),
    ('1756360987258x846001465241985600', 'Grange West Flow Control', NULL),
    ('1756360987261x575165870716831900', 'Grange West Flow Control', NULL),
    ('1756360987264x367922460660428350', 'Grange West Flow Control', NULL),
    ('1756360987271x778912501874166500', 'Grange West Flow Control', NULL),
    ('1756360987857x720047527852124800', 'Grange West Flow Control', NULL),
    ('1756360987860x183011052096347940', 'Grange West Flow Control', NULL),
    ('1756360987867x888419802249634200', 'Grange West Flow Control', NULL),
    ('1756360987869x703892645201655700', 'Grange West Flow Control', NULL),
    ('1756360987873x754022310652577800', 'Grange West Flow Control', NULL),
    ('1756874632386x860307901186864600', 'Grange West Flow Control', NULL),
    ('1756962897480x825183289740396500', 'Derwent Industries', 'VFF100CC'),
    ('1756962897481x772248319196131500', 'Derwent Industries', 'VFF150CC'),
    ('1756962897544x594287344296742000', 'Derwent Industries', 'DER 875'),
    ('1756962897601x874016535186915100', 'Derwent Industries', 'DER 906'),
    ('1757037408717x671097916342928000', 'Iplex', 'IPL 102'),
    ('1757037408724x238632524610279400', 'Iplex', 'IPL 103'),
    ('1757037408835x727366992736650000', 'Iplex', 'IPL 104'),
    ('1757037408913x277505200890779700', 'Iplex', 'IPL 105'),
    ('1757042688126x161537807665523840', 'AVFI', 'AVFI 102'),
    ('1757042688131x114072571858732540', 'AVFI', 'AVFI 103'),
    ('1757042688168x103263568632088200', 'AVFI', 'AVFI 104'),
    ('1757042688209x231324394799106140', 'AVFI', 'AVFI 105'),
    ('1760326692248x211024246647946620', 'Derwent Industries', 'FFB10011'),
    ('1760326692253x314873948968167360', 'Derwent Industries', 'FFB15011'),
    ('1760326692276x237277129722887700', 'Derwent Industries', 'FFB10022'),
    ('1760326692281x172774797827665020', 'Derwent Industries', 'FFB15022'),
    ('1760326692300x819589923162148600', 'Derwent Industries', 'FFB10045'),
    ('1760326692306x303879026617208000', 'Derwent Industries', 'FFB15045'),
    ('1760326692321x708547462701531500', 'Derwent Industries', 'FFB08090'),
    ('1760326692326x304186710446276740', 'Derwent Industries', 'FFB10090'),
    ('1760326692331x530987322015386430', 'Derwent Industries', 'FFB15090'),
    ('1760332069070x344508066811587650', 'Grange West Flow Control', NULL),
    ('1760332904258x436620587978859140', 'Grange West Flow Control', NULL),
    ('1760332904262x651016159551442600', 'Grange West Flow Control', NULL),
    ('1760332904265x256992880554313120', 'Grange West Flow Control', NULL),
    ('1760332904268x606684742578103000', 'Grange West Flow Control', NULL),
    ('1760332904271x141109227483294130', 'Grange West Flow Control', NULL),
    ('1760332904273x108964043067813820', 'Grange West Flow Control', NULL),
    ('1760334713542x296643417128670900', 'Derwent Industries', 'FS080'),
    ('1760334713544x790731725218616800', 'Derwent Industries', 'FS100'),
    ('1760334713548x924930200315669200', 'Derwent Industries', 'FS150'),
    ('1760334713550x538615898796573900', 'Derwent Industries', 'FS200'),
    ('1760334713553x720037921096885600', 'Derwent Industries', 'FS225'),
    ('1760334713555x108950634637866580', 'Derwent Industries', 'FS250'),
    ('1760334713561x254397378565343070', 'Derwent Industries', 'FS300'),
    ('1760406343198x274741982432971100', 'Grange West Flow Control', NULL),
    ('1760406343202x761444251429213200', 'Grange West Flow Control', NULL),
    ('1760406343205x572788368025608960', 'Grange West Flow Control', NULL),
    ('1760406343209x773322175118847100', 'Grange West Flow Control', NULL),
    ('1760406343212x222486643616421880', 'Grange West Flow Control', NULL),
    ('1760406343215x932662508699649700', 'Grange West Flow Control', NULL),
    ('1760409247166x850808635573617800', 'Derwent Industries', 'FFR100080'),
    ('1760409247169x131769120998115550', 'Derwent Industries', 'FFR150100'),
    ('1760409247172x589988879621114800', 'Derwent Industries', 'FFR200100'),
    ('1760409247175x471889949635633000', 'Derwent Industries', 'FFR200150'),
    ('1760409247179x271856148895380350', 'Derwent Industries', 'FFR225100'),
    ('1760409247182x777587768786315100', 'Derwent Industries', 'FFR225200'),
    ('1760501608463x164476707447242750', 'Derwent Industries', 'FFFT100080'),
    ('1760501712838x315062862198865900', 'Derwent Industries', 'FFFT100100'),
    ('1760501748905x681947449808388100', 'Derwent Industries', 'FFFT150100'),
    ('1760501781548x721220946189090800', 'Derwent Industries', 'FFFT150150'),
    ('1760588684888x283325202169069570', 'Derwent Industries', 'KJC-FAS-0158'),
    ('1760660237356x963876161675591700', 'Grange West Flow Control', NULL),
    ('1760660259761x334069302152396800', 'Derwent Industries', 'KJC-FAS-0109'),
    ('1760665317118x569248758373810200', 'Grange West Flow Control', NULL),
    ('1760665395460x438295821098418200', 'Derwent Industries', 'KJC-FCS-0214'),
    ('1760668922427x295057999796109300', 'Grange West Flow Control', NULL),
    ('1760669084378x514697015547920400', 'Derwent Industries', 'KJC-FCS-0240'),
    ('1760669237977x574929113170575400', 'Grange West Flow Control', NULL),
    ('1760669272591x696743883564908500', 'Derwent Industries', 'KJC-FCS-0272'),
    ('1760669597817x900368727646928900', 'Grange West Flow Control', NULL),
    ('1760669645337x453675442955092000', 'Derwent Industries', 'KJC-FDS-0330'),
    ('1760670056402x740807241601122300', 'Derwent Industries', 'VFF80ACC'),
    ('1760670235914x188125384656289800', 'Derwent Industries', 'VFF100ACC'),
    ('1760670451295x346865298227331100', 'Derwent Industries', 'VFF150ACC'),
    ('1760670615132x299029386121969660', 'Derwent Industries', 'VFF225ACC'),
    ('1760671052191x490628743806058500', 'Derwent Industries', 'SPRING80'),
    ('1760671222285x778025753293619200', 'Derwent Industries', 'SPRING100'),
    ('1760672074793x452919867079917600', 'Derwent Industries', 'SSFT100080'),
    ('1760673229312x512018526017945600', 'Derwent Industries', 'SSFT100100'),
    ('1760673494292x387869309926113300', 'Grange West Flow Control', NULL),
    ('1760673525669x439422601612492800', 'Derwent Industries', 'SSFT150100'),
    ('1760674112264x998047777641988100', 'Derwent Industries', 'SSFT150150'),
    ('1760937693913x549343370371924000', 'Iplex', 'IPLF9080'),
    ('1761107527477x936687461085478900', 'Vinidex', 'VDX1356'),
    ('1761263751493x201706482574032900', 'Iplex', 'IPLDN080'),
    ('1763613439531x595732449381843000', 'Grange West Flow Control', NULL),
    ('1763613470155x104782279676788740', 'Derwent Industries', '1001030'),
    ('1763614288811x598252239629844500', 'Grange West Flow Control', NULL),
    ('1763614299378x686305769263988700', 'Derwent Industries', '1002010'),
    ('1763614437955x103140886044999680', 'Grange West Flow Control', NULL),
    ('1763614442581x299767655315800060', 'Derwent Industries', '1002015'),
    ('1763617249336x740995461200740400', 'Grange West Flow Control', NULL),
    ('1763617268279x842222603521228800', 'Derwent Industries', '1101005'),
    ('1763617439924x482326451633782800', 'Grange West Flow Control', NULL),
    ('1763617443621x205360106650992640', 'Derwent Industries', '1101010'),
    ('1763617569630x425489046315466750', 'Grange West Flow Control', NULL),
    ('1763617584253x184661648521297920', 'Derwent Industries', '1101015'),
    ('1763617804778x711959995759722500', 'Grange West Flow Control', NULL),
    ('1763617809173x835132638345822200', 'Derwent Industries', '1101020'),
    ('1763618047689x692100555485216800', 'Grange West Flow Control', NULL),
    ('1763618056840x185383037712990200', 'Derwent Industries', '1101025'),
    ('1763618236165x425497578756898800', 'Grange West Flow Control', NULL),
    ('1763618239150x130716310561357820', 'Derwent Industries', '1101030'),
    ('1763959373519x171797473900888060', 'Grange West Flow Control', NULL),
    ('1763959610368x877051376462725100', 'Derwent Industries', 'KJC-FFS-0088'),
    ('1763960261615x203003574136602620', 'Grange West Flow Control', NULL),
    ('1763960286606x739485235777896400', 'Derwent Industries', 'KJB-FFS-0109'),
    ('1763960555108x732195614097408000', 'Grange West Flow Control', NULL),
    ('1763960563813x657672677427773400', 'Derwent Industries', 'KJB-FFS-0158'),
    ('1763961034475x255917324404523000', 'Grange West Flow Control', NULL),
    ('1763961053022x364897156989452300', 'Derwent Industries', 'KJC-FCS-0109'),
    ('1763961350281x150298019807887360', 'Grange West Flow Control', NULL),
    ('1763961380016x452521583605710850', 'Derwent Industries', 'KJC-FCS-0158'),
    ('1763962268734x738645017607012400', 'Grange West Flow Control', NULL),
    ('1763962306105x648484815739289600', 'Derwent Industries', 'SOSOB10045'),
    ('1763962767737x336459452362522600', 'Grange West Flow Control', NULL),
    ('1763962803907x980311894753017900', 'Derwent Industries', 'SOSOB10090'),
    ('1763963002119x907673279185289200', 'Grange West Flow Control', NULL),
    ('1763963011854x728074505658564600', 'Derwent Industries', 'SOSOB15022'),
    ('1763964938786x294011923795542000', 'Grange West Flow Control', NULL),
    ('1763964971605x613612056264835100', 'Derwent Industries', 'SOSOB15045'),
    ('1763965092987x253044011056234500', 'Grange West Flow Control', NULL),
    ('1763965118151x258046679593254900', 'Derwent Industries', 'SOSOB15090'),
    ('1763965280115x359509326330855400', 'Grange West Flow Control', NULL),
    ('1763965302922x934345195398365200', 'Derwent Industries', 'SOSOB20045'),
    ('1763965455602x261549670433292300', 'Grange West Flow Control', NULL),
    ('1763965506279x274253898283483140', 'Derwent Industries', 'SOSOB20090'),
    ('1763965870888x459517551643983900', 'Grange West Flow Control', NULL),
    ('1763965897574x702788166894223400', 'Derwent Industries', 'SOSOB22522'),
    ('1763966038913x229367332507484160', 'Grange West Flow Control', NULL),
    ('1763966064734x670995050599546900', 'Derwent Industries', 'SOSOB22590'),
    ('1764029152027x510903558185943000', 'Grange West Flow Control', NULL),
    ('1764029184128x163486954304307200', 'Derwent Industries', 'SOSOB30022'),
    ('1764029308983x407561672618934300', 'Grange West Flow Control', NULL),
    ('1764029334317x584271443753697300', 'Derwent Industries', 'SOSOB30045'),
    ('1764029426637x907189837058277400', 'Grange West Flow Control', NULL),
    ('1764029456200x216308005930270720', 'Derwent Industries', 'SOSOB30090'),
    ('1764029903666x294571418391674900', 'Grange West Flow Control', NULL),
    ('1764029976293x661127598418690000', 'Derwent Industries', 'SOSOFT100080'),
    ('1764030114724x891437923389931500', 'Grange West Flow Control', NULL),
    ('1764030135819x368412875136434200', 'Derwent Industries', 'SOSOFT100100'),
    ('1764031934899x401926227930120200', 'Grange West Flow Control', NULL),
    ('1764031952821x339702631034257400', 'Derwent Industries', 'SOSOFT150080'),
    ('1764032051726x992872527705669600', 'Grange West Flow Control', NULL),
    ('1764032082911x159495928514084860', 'Derwent Industries', 'SOSOFT150100'),
    ('1764032969356x845209047149838300', 'Grange West Flow Control', NULL),
    ('1764032994391x698531168404897800', 'Derwent Industries', 'SOSOFT150150'),
    ('1764033568464x333611964293709800', 'Grange West Flow Control', NULL),
    ('1764033608056x172881389374930940', 'Derwent Industries', 'SOSOR100080'),
    ('1764033714582x330057099789467650', 'Grange West Flow Control', NULL),
    ('1764033735482x300488174366621700', 'Derwent Industries', 'SOSOR150100'),
    ('1764034197296x482535265812873200', 'Grange West Flow Control', NULL),
    ('1764034247502x250310274929655800', 'Derwent Industries', 'SOSOSOT100100'),
    ('1764034885705x415351179637424100', 'Grange West Flow Control', NULL),
    ('1764034907670x149313247059902460', 'Derwent Industries', 'SOSOSOT150100'),
    ('1764035056248x978043464615198700', 'Grange West Flow Control', NULL),
    ('1764035079699x371302226717311000', 'Derwent Industries', 'SOSOSOT150150'),
    ('1764122968268x555569143808786400', 'Grange West Flow Control', NULL),
    ('1764123026257x788138726706380800', 'Derwent Industries', 'SSFT100080'),
    ('1764123176599x219726900876541950', 'Grange West Flow Control', NULL),
    ('1764123303389x279305274142752770', 'Derwent Industries', 'SSFT100100'),
    ('1764123410560x180956922150912000', 'Grange West Flow Control', NULL),
    ('1764123432871x917645195572150300', 'Derwent Industries', 'SSFT150080'),
    ('1764126949648x720081483928698900', 'Grange West Flow Control', NULL),
    ('1764126974456x623514809035915300', 'Derwent Industries', 'SSFT150150'),
    ('1764127074151x366893722040008700', 'Grange West Flow Control', NULL),
    ('1764127094650x609044529427775500', 'Derwent Industries', 'SSFT200100'),
    ('1764127177620x710531144948645900', 'Grange West Flow Control', NULL),
    ('1764127196068x343357221099798500', 'Derwent Industries', 'SSFT200150'),
    ('1764127270094x816847133228924900', 'Grange West Flow Control', NULL),
    ('1764127290636x141984578052030460', 'Derwent Industries', 'SSFT225080'),
    ('1764127460022x905989690723663900', 'Grange West Flow Control', NULL),
    ('1764127509024x751600815534768100', 'Derwent Industries', 'SSFT225100'),
    ('1764127672480x179614294696263680', 'Grange West Flow Control', NULL),
    ('1764127698827x654287968633094100', 'Derwent Industries', 'SSFT225150'),
    ('1764127788500x674882250060070900', 'Grange West Flow Control', NULL),
    ('1764127812942x157473597087285250', 'Derwent Industries', 'SSFT225225'),
    ('1764127880540x556787728885743600', 'Grange West Flow Control', NULL),
    ('1764127902807x264454742811607040', 'Derwent Industries', 'SSFT250100'),
    ('1764127963753x389852909106626560', 'Grange West Flow Control', NULL),
    ('1764127979525x377530627027370000', 'Derwent Industries', 'SSFT250150'),
    ('1764128081734x872314286729855000', 'Grange West Flow Control', NULL),
    ('1764128099862x348477764763910140', 'Derwent Industries', 'SSFT300080'),
    ('1764128153326x463167694628978700', 'Grange West Flow Control', NULL),
    ('1764128179068x607371538612092900', 'Derwent Industries', 'SSFT300100'),
    ('1764128272389x577285926276825100', 'Grange West Flow Control', NULL),
    ('1764128291912x805317432923652100', 'Derwent Industries', 'SSFT300150'),
    ('1764128473821x456875154594070500', 'Grange West Flow Control', NULL),
    ('1764128482278x654077006478049300', 'Derwent Industries', 'SSFT300225'),
    ('1764128562718x376855411079249900', 'Grange West Flow Control', NULL),
    ('1764128583814x224173501877846000', 'Derwent Industries', 'SSFT300300'),
    ('1764128650348x675688283862466600', 'Grange West Flow Control', NULL),
    ('1764128675811x677575512930648000', 'Derwent Industries', 'SSFT375100'),
    ('1764128735076x200134712504614900', 'Grange West Flow Control', NULL),
    ('1764128753750x382869948103917600', 'Derwent Industries', 'SSFT375150'),
    ('1764128824896x512341459857834000', 'Grange West Flow Control', NULL),
    ('1764128841044x473549981501882400', 'Derwent Industries', 'SSFT375200'),
    ('1764128965202x510540849098522600', 'Grange West Flow Control', NULL),
    ('1764128985835x655634522093125600', 'Derwent Industries', 'SSFT375225'),
    ('1768446241553x876139283693174800', 'Grange West Flow Control', NULL),
    ('1768446271460x361610572065931260', 'Derwent Industries', 'SSST100080'),
    ('1768446961790x712136071207714800', 'Grange West Flow Control', NULL),
    ('1768446987268x116846937872793600', 'Derwent Industries', 'SSST100100'),
    ('1768447265490x407284931664805900', 'Grange West Flow Control', NULL),
    ('1768447282437x443979636351434750', 'Derwent Industries', 'SSST150100'),
    ('1768447437556x192333493608382460', 'Grange West Flow Control', NULL),
    ('1768447442738x880401765210521600', 'Derwent Industries', 'SSST150150'),
    ('1768447570006x234853573722112000', 'Grange West Flow Control', NULL),
    ('1768447577626x126753514590044160', 'Derwent Industries', 'SSST225100'),
    ('1768449281980x239061843071729660', 'Derwent Industries', 'VFF200ACC'),
    ('1770613197748x758592103173849100', 'Daemco', NULL),
    ('1770613777043x801079292148842500', 'Daemco', 'RSV0050FLFLCC'),
    ('1770613907438x381675445079244800', 'Daemco', 'RSV008016FLFL'),
    ('1770614044613x232385975882874900', 'Daemco', 'RSV0080FLFLCC'),
    ('1770614203900x106727352401920000', 'Daemco', 'RSV010016FLFL'),
    ('1770614360823x288186562599714800', 'Daemco', 'RSV0100FLFLCC'),
    ('1770614456832x685037680105357300', 'Daemco', 'RSV015016FLFL'),
    ('1770614583837x419914254407434240', 'Daemco', 'RSV0150FLFLCC'),
    ('1770614657796x119877775586492420', 'Daemco', 'RSV020016FLFL'),
    ('1770614817569x270893383737671700', 'Daemco', 'RSV0200FLFLCC'),
    ('1770614904091x559236600502943740', 'Daemco', 'RSV022516FLFL'),
    ('1770615120970x543046604555026400', 'Daemco', 'RSV0225FLFLCC'),
    ('1770615221005x285940505778061300', 'Daemco', 'RSV025016FLFL'),
    ('1770615290067x426446029166739460', 'Daemco', 'RSV0250FLFLCC'),
    ('1770615375319x586332945260216300', 'Daemco', 'RSV030016FLFL'),
    ('1770615482053x608322501022318600', 'Daemco', 'RSV0300FLFLCC'),
    ('1770615559439x485160588888244200', 'Daemco', 'RSV037516FLFL'),
    ('1770615757208x594809933653344300', 'Daemco', 'RSV0375FLFLCC'),
    ('1770683691634x310125932132958200', 'Daemco', 'RSVSP100ACC'),
    ('1770683897719x315099865830653950', 'Daemco', 'RSVSP100CC'),
    ('1770684007378x711766385112645600', 'Daemco', 'RSVSP150ACC'),
    ('1770684067176x680940846768455700', 'Daemco', 'RSVSP150CC'),
    ('1770693989584x630407080947220500', 'Grange West Flow Control', NULL),
    ('1770694105531x910959976280227800', 'Daemco', 'UMC0080316S'),
    ('1770694401913x977579471262187500', 'Grange West Flow Control', NULL),
    ('1770694469276x165967835271266300', 'Daemco', 'UMC0080316L'),
    ('1770697089430x132001164750749700', 'Daemco', 'UMC0100316S'),
    ('1770697204535x921767693977124900', 'Daemco', 'UMC0100316L'),
    ('1770697419771x392706703984689150', 'Daemco', 'UMC0150316S'),
    ('1770697615500x248127734921297920', 'Daemco', 'UMC0150316L'),
    ('1770697827288x205316636439740400', 'Daemco', 'UMC0200316L'),
    ('1770699347158x852525030496010200', 'Daemco', 'UMC0225316L'),
    ('1770699506122x979384721659658200', 'Daemco', 'UMC0250316L'),
    ('1770699728776x861969345614970900', 'Daemco', 'UMC0300316L'),
    ('1770947306044x914240570559561700', 'Derwent Industries', 'VFF80CC'),
    ('1771212138662x341928017636884500', 'Derwent Industries', 'VFF200CC'),
    ('1771216673444x713931556302880800', 'Derwent Industries', 'VFF250CC')
)
INSERT INTO public.product_vendor_map (
  gw_product_id, source_bubble_id, vendor_name, vendor_code, vendor_company_id, updated_at
)
SELECT
  staging.uuid_from_text('gw_products', source_bubble_id),
  source_bubble_id,
  nullif(btrim(vendor_name), ''),
  nullif(btrim(vendor_code), ''),
  c.id,
  now()
FROM src s
LEFT JOIN public.companies c ON c.company_name = nullif(btrim(s.vendor_name), '')
ON CONFLICT (gw_product_id) DO UPDATE
SET
  source_bubble_id = EXCLUDED.source_bubble_id,
  vendor_name = EXCLUDED.vendor_name,
  vendor_code = EXCLUDED.vendor_code,
  vendor_company_id = EXCLUDED.vendor_company_id,
  updated_at = now();


-- ============================================
-- Migration: 014_wa_codes_staging_table.sql
-- ============================================
-- Staging table for raw WA Codes from Bubble CSV
-- Maps data to actual schema: wa_codes + wa_code_alternatives

CREATE TABLE IF NOT EXISTS staging.wa_codes_import (
  id BIGSERIAL PRIMARY KEY,
  -- Raw CSV fields
  available TEXT,
  branch TEXT,
  branch_contact TEXT,
  category TEXT,
  critical TEXT,
  "group" TEXT,
  gw_listing_text TEXT,
  original_gw_uid TEXT,
  type TEXT,
  wa_code TEXT NOT NULL,
  wa_code_alt_1 TEXT,
  wa_code_alt_2 TEXT,
  wa_description TEXT,
  water_authority TEXT NOT NULL,
  zz_sort TEXT,
  creation_date TEXT,
  modified_date TEXT,
  slug TEXT,
  creator TEXT,
  bubble_id TEXT UNIQUE,
  
  -- Processed fields (resolved FKs)
  water_authority_id UUID,
  type_id UUID,
  category_id UUID,
  group_id UUID,
  gw_listing_int INTEGER,
  is_critical BOOLEAN,
  
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_wa_import_water_authority_id ON staging.wa_codes_import(water_authority_id);
CREATE INDEX IF NOT EXISTS idx_wa_import_wa_code ON staging.wa_codes_import(wa_code);


-- ============================================
-- Migration: 015_seed_wa_codes_staging.sql
-- ============================================
-- Create staging table and seed with WA Codes data
-- Ensures table exists before populating

BEGIN;

-- Create staging table if not exists
CREATE TABLE IF NOT EXISTS staging.wa_codes_import (
  id BIGSERIAL PRIMARY KEY,
  -- Raw CSV fields
  available TEXT,
  branch TEXT,
  branch_contact TEXT,
  category TEXT,
  critical TEXT,
  "group" TEXT,
  gw_listing_text TEXT,
  original_gw_uid TEXT,
  type TEXT,
  wa_code TEXT NOT NULL,
  wa_code_alt_1 TEXT,
  wa_code_alt_2 TEXT,
  wa_description TEXT,
  water_authority TEXT NOT NULL,
  zz_sort TEXT,
  creation_date TEXT,
  modified_date TEXT,
  slug TEXT,
  creator TEXT,
  bubble_id TEXT UNIQUE,
  
  -- Processed fields (resolved FKs)
  water_authority_id UUID,
  type_id UUID,
  category_id UUID,
  group_id UUID,
  gw_listing_int INTEGER,
  is_critical BOOLEAN,
  
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Seed with sample WA Codes data
VALUES 
(NULL, NULL, NULL, 'Ductile Iron', false, 'Bend', '500751', '1756360985054x376258620599730940', 'Fitting', '60400', NULL, NULL, '80 FITTING DI BEND FL-FL 90 PN16', 'South East Water', '2000-2000-2000-080', 'Oct 13, 2025 2:18 pm', 'Mar 10, 2026 3:46 pm', NULL, 'App admin', '1760327297721x639603143284628700'),
(NULL, NULL, NULL, 'Gate Valve', false, 'Resilient Seat', '500038', '1756360971914x499453385505133060', 'Valve', '68851', NULL, NULL, '80 GATE VALVE RESILIENT SEAT FL-FL PN16 ACC', 'South East Water', '1000-1000-1000-080', 'Oct 17, 2025 1:32 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1760670133142x613553987584000000'),
(NULL, NULL, NULL, 'Straight', false, 'Stainless Steel', '501042', '1760660237356x963876161675591700', 'Coupling', '63785', NULL, NULL, '100 COUPLING STRAIGHT SS/DI 109-133 SHORT', 'Greater Western Water', '3000-3000-3000-100', 'Oct 17, 2025 10:49 am', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1760660384857x391551984616079360'),
(NULL, NULL, NULL, 'DWV', false, 'SWJ', '501069', '1763613439531x595732449381843000', 'Pipe', 'MAT-00565', NULL, NULL, '100 PIPE DWV SWJ SN6 6M', 'Greater Western Water', '5000---100', 'Nov 20, 2025 3:09 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1763613541015x532235019510874100'),
(false, NULL, NULL, 'Ductile Iron', false, 'Tee', '501153', '1764127177620x710531144948645900', 'Fitting', 'A300-0082', 'SAW03000082N', NULL, '200x150 FITTING DI TEE SP-SP-FL PN16', 'Service Stream', '2000-2000-2001-200', 'Feb 13, 2026 12:05 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1770946523224x525444371555287040');

COMMIT;


-- ============================================
-- Migration: 016_import_wa_codes_to_production.sql
-- ============================================
-- Import WA Codes from staging to production tables
-- Resolves FKs:  
--  - water_authority name â†’ companies.id
--  - type/category/group names â†’ taxonomy IDs
--  - wa_code_alt_1/2 â†’ wa_code_alternatives table

BEGIN;

-- Step 1: Resolve all foreign keys in staging table
UPDATE staging.wa_codes_import raw SET
  water_authority_id = (SELECT id FROM public.companies WHERE company_name = raw.water_authority LIMIT 1),
  type_id = (SELECT id FROM public.product_types WHERE display = TRIM(raw.type) LIMIT 1),
  category_id = (
    SELECT pc.id FROM public.product_categories pc
    WHERE pc.display = TRIM(raw.category)
    AND pc.type_id = (SELECT id FROM public.product_types WHERE display = TRIM(raw.type))
    LIMIT 1
  ),
  group_id = (
    SELECT pg.id FROM public.product_groups pg
    JOIN public.product_categories pc ON pg.category_id = pc.id
    WHERE pg.display = TRIM(raw."group")
    AND pc.display = TRIM(raw.category)
    AND pc.type_id = (SELECT id FROM public.product_types WHERE display = TRIM(raw.type))
    LIMIT 1
  ),
  gw_listing_int = CASE WHEN raw.gw_listing_text ~ '^\d+$' THEN raw.gw_listing_text::INTEGER ELSE NULL END,
  is_critical = (raw.critical IN ('yes', '1', 'true'))
WHERE water_authority_id IS NULL;

-- Step 2: Insert into wa_codes table
INSERT INTO public.wa_codes (
  id,
  created_at,
  updated_at,
  water_authority_id,
  branch_id,
  branch_contact_id,
  wa_code,
  wa_description,
  type_id,
  category_id,
  group_id,
  is_critical,
  gw_listing
)
SELECT
  gen_random_uuid(),
  COALESCE(staging.to_timestamptz(raw.creation_date), NOW()),
  COALESCE(staging.to_timestamptz(raw.modified_date), NOW()),
  raw.water_authority_id,
  NULL, -- branch_id: would need branch name matching
  NULL, -- branch_contact_id: would need auth user lookup
  TRIM(raw.wa_code),
  TRIM(raw.wa_description),
  raw.type_id,
  raw.category_id,
  raw.group_id,
  raw.is_critical,
  raw.gw_listing_int
FROM staging.wa_codes_import raw
WHERE raw.water_authority_id IS NOT NULL
  AND TRIM(raw.wa_code) IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.wa_codes 
    WHERE water_authority_id = raw.water_authority_id 
    AND wa_code = TRIM(raw.wa_code)
  )
ON CONFLICT (water_authority_id, wa_code) DO UPDATE SET
  wa_description = EXCLUDED.wa_description,
  type_id = EXCLUDED.type_id,
  category_id = EXCLUDED.category_id,
  group_id = EXCLUDED.group_id,
  is_critical = EXCLUDED.is_critical,
  gw_listing = EXCLUDED.gw_listing,
  updated_at = NOW();

-- Step 3: Insert alternative codes
INSERT INTO public.wa_code_alternatives (wa_code_id, alt_code, notes)
SELECT
  wc.id,
  TRIM(raw.wa_code_alt_1),
  'From Bubble WA Code Alt 1'
FROM staging.wa_codes_import raw
JOIN public.wa_codes wc ON wc.water_authority_id = raw.water_authority_id
  AND TRIM(wc.wa_code) = TRIM(raw.wa_code)
WHERE raw.wa_code_alt_1 IS NOT NULL
  AND TRIM(raw.wa_code_alt_1) != ''
  AND NOT EXISTS (
    SELECT 1 FROM public.wa_code_alternatives 
    WHERE wa_code_id = wc.id 
    AND alt_code = TRIM(raw.wa_code_alt_1)
  );

INSERT INTO public.wa_code_alternatives (wa_code_id, alt_code, notes)
SELECT
  wc.id,
  TRIM(raw.wa_code_alt_2),
  'From Bubble WA Code Alt 2'
FROM staging.wa_codes_import raw
JOIN public.wa_codes wc ON wc.water_authority_id = raw.water_authority_id
  AND TRIM(wc.wa_code) = TRIM(raw.wa_code)
WHERE raw.wa_code_alt_2 IS NOT NULL
  AND TRIM(raw.wa_code_alt_2) != ''
  AND NOT EXISTS (
    SELECT 1 FROM public.wa_code_alternatives 
    WHERE wa_code_id = wc.id 
    AND alt_code = TRIM(raw.wa_code_alt_2)
  );

-- Verify import
WITH import_summary AS (
  SELECT 
    (SELECT COUNT(*) FROM staging.wa_codes_import WHERE water_authority_id IS NOT NULL) as staged_valid,
    (SELECT COUNT(*) FROM public.wa_codes WHERE created_at >= NOW() - INTERVAL '1 hour') as inserted,
    (SELECT COUNT(*) FROM public.wa_code_alternatives WHERE created_at >= NOW() - INTERVAL '1 hour') as alt_inserted
)
SELECT 
  staged_valid,
  inserted,
  alt_inserted,
  CASE 
    WHEN inserted > 0 THEN 'SUCCESS: WA codes imported'
    ELSE 'WARNING: No rows inserted'
  END as status
FROM import_summary;

COMMIT;


-- ============================================
-- Migration: 017_wa_codes_visibility_and_seed_fix.sql
-- ============================================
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


-- ============================================
-- Migration: 018_seed_wa_price_rows_for_layout.sql
-- ============================================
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


-- ============================================
-- Migration: 019_link_gw_products_and_populate_vendor_products.sql
-- ============================================
-- ============================================================
-- 019: Wire up the GW Code â†” WA Code â†” Vendor Code linkage
--
-- The intended data model:
--   wa_codes.gw_product_id  â†’ gw_products.id   (WA Code â†’ GW Code, UUID FK)
--   gw_products.wa_code_id  â†’ wa_codes.id       (GW Code â†’ WA Code, reverse FK)
--   vendor_products.gw_product_id â†’ gw_products.id  (Vendor Code â†’ GW Code)
--
-- Listing numbers (wa_codes.gw_listing, vendor_products.listing) are
-- informational only â€” all joins use UUID primary keys.
-- ============================================================

-- -------------------------------------------------------
-- Part A: Backfill gw_products.wa_code_id
-- Reads the 41 links already set in wa_codes.gw_product_id
-- and writes the reverse pointer into gw_products.
-- -------------------------------------------------------
UPDATE public.gw_products gp
SET
  wa_code_id = wc.id,
  updated_at = now()
FROM public.wa_codes wc
WHERE wc.gw_product_id = gp.id
  AND gp.wa_code_id IS NULL;


-- -------------------------------------------------------
-- Part B: Populate vendor_products from product_vendor_map
--
-- product_vendor_map holds the Bubble-imported vendor â†” GW product
-- associations (one vendor per GW product in the original export).
-- Migrate these into the normalised vendor_products table so that
-- the standard FK chain wa_codes â†’ gw_products â†’ vendor_products
-- works end-to-end.
-- -------------------------------------------------------
INSERT INTO public.vendor_products (
  gw_product_id,
  vendor_id,
  vendor_code,
  created_at,
  updated_at
)
SELECT
  pvm.gw_product_id,
  pvm.vendor_company_id,
  pvm.vendor_code,
  now(),
  now()
FROM public.product_vendor_map pvm
WHERE pvm.vendor_company_id IS NOT NULL
ON CONFLICT (vendor_id, gw_product_id) DO UPDATE
  SET
    vendor_code = EXCLUDED.vendor_code,
    updated_at  = now();


-- -------------------------------------------------------
-- Part C: Allow authenticated users to read vendor_products
--
-- The original policy limits reads to the owning vendor only,
-- which prevents the WA Codes pricing page from showing vendor
-- info to customers / WA users.  Add a SELECT-only policy so
-- any authenticated session can read pricing rows.
-- -------------------------------------------------------
DROP POLICY IF EXISTS vendor_products_read_authenticated ON public.vendor_products;

CREATE POLICY vendor_products_read_authenticated ON public.vendor_products
  FOR SELECT
  USING (auth.uid() IS NOT NULL);


-- ============================================
-- Migration: 020_add_description_to_vendor_products.sql
-- ============================================
-- ============================================================
-- 020: Add description column to vendor_products
--
-- The Products CSV contains a DESCRIPTION field on vendor rows.
-- This migration adds the column and backfills from staging data
-- (staging.gw_products_raw.description, keyed by bubble_id).
-- ============================================================

ALTER TABLE public.vendor_products
  ADD COLUMN IF NOT EXISTS description TEXT;

-- Backfill from staging via product_vendor_map
UPDATE public.vendor_products vp
SET description = raw.description
FROM public.product_vendor_map pvm
JOIN staging.gw_products_raw raw ON raw.bubble_id = pvm.source_bubble_id
WHERE vp.gw_product_id = pvm.gw_product_id
  AND vp.vendor_id     = pvm.vendor_company_id
  AND raw.description IS NOT NULL
  AND vp.description IS NULL;


-- ============================================
-- Migration: 021_add_description_to_price_table.sql
-- ============================================
-- ============================================================
-- 021: Add description column to price_table
--
-- Some prices are tracked in the old price_table (legacy system).
-- Add description column and backfill from vendor_products via
-- vendor_code and vendor_id matching.
-- ============================================================

ALTER TABLE public.price_table
  ADD COLUMN IF NOT EXISTS description TEXT;

-- Backfill from vendor_products where both vendor_id and vendor_code match
UPDATE public.price_table pt
SET description = vp.description
FROM public.vendor_products vp
WHERE pt.vendor_id = vp.vendor_id
  AND pt.vendor_code = vp.vendor_code
  AND vp.description IS NOT NULL
  AND pt.description IS NULL;


-- ============================================
-- Migration: 022_create_product_images_storage.sql
-- ============================================
-- ============================================================
-- 022: Create product-images storage bucket
--
-- Storage for product images. Images are organized by
-- gw_product_id. Public read access, admin upload/delete.
-- ============================================================

-- Create bucket if it doesn't exist
INSERT INTO storage.buckets (id, name, public, avif_autodetection)
VALUES ('product-images', 'product-images', true, false)
ON CONFLICT (id) DO NOTHING;


-- ============================================
-- Migration: 023_add_product_images_unique_constraint.sql
-- ============================================
-- ============================================================
-- 023: Add unique constraint to product_images
--
-- Ensures only one sort_order per gw_product_id
-- ============================================================

ALTER TABLE public.product_images
  ADD CONSTRAINT product_images_gw_product_id_sort_order_key 
  UNIQUE (gw_product_id, sort_order);


-- ============================================
-- Migration: 024_add_sort_order_to_taxonomy_tables.sql
-- ============================================
-- Migration 024: Add sort_order to product taxonomy tables
-- Allows product_types, product_categories, and product_groups to be
-- ordered by an explicit sort position rather than alphabetically.

ALTER TABLE IF EXISTS public.product_types
  ADD COLUMN IF NOT EXISTS sort_order integer;

ALTER TABLE IF EXISTS public.product_categories
  ADD COLUMN IF NOT EXISTS sort_order integer;

ALTER TABLE IF EXISTS public.product_groups
  ADD COLUMN IF NOT EXISTS sort_order integer;


-- ============================================
-- Migration: 025_seed_product_type_sort_order.sql
-- ============================================
-- Migration 025: Set sort_order for product_types
DO $$
BEGIN
	IF to_regclass('public.product_types') IS NULL THEN
		RAISE NOTICE 'Skipping product_types sort seed: public.product_types does not exist';
		RETURN;
	END IF;

	UPDATE public.product_types SET sort_order = 1 WHERE display = 'Valve';
	UPDATE public.product_types SET sort_order = 2 WHERE display = 'Fitting';
	UPDATE public.product_types SET sort_order = 3 WHERE display = 'Coupling';
	UPDATE public.product_types SET sort_order = 4 WHERE display = 'Clamp';
	UPDATE public.product_types SET sort_order = 5 WHERE display = 'Brassware';
	UPDATE public.product_types SET sort_order = 6 WHERE display = 'Service Connection';
	UPDATE public.product_types SET sort_order = 7 WHERE display = 'Pump';
	UPDATE public.product_types SET sort_order = 8 WHERE display = 'Pipe';
	UPDATE public.product_types SET sort_order = 9 WHERE display = 'Streetware';
END
$$;


-- ============================================
-- Migration: 026_seed_product_category_sort_order.sql
-- ============================================
-- Migration 026: Set sort_order for product_categories
DO $$
BEGIN
	IF to_regclass('public.product_categories') IS NULL THEN
		RAISE NOTICE 'Skipping product_categories sort seed: public.product_categories does not exist';
		RETURN;
	END IF;

	UPDATE public.product_categories SET sort_order = 1  WHERE display = 'Gate Valve';
	UPDATE public.product_categories SET sort_order = 2  WHERE display = 'Butterfly Valve';
	UPDATE public.product_categories SET sort_order = 3  WHERE display = 'Hydrant';
	UPDATE public.product_categories SET sort_order = 4  WHERE display = 'Swing Check Valve';
	UPDATE public.product_categories SET sort_order = 5  WHERE display = 'Ball Check Valve';
	UPDATE public.product_categories SET sort_order = 6  WHERE display = 'Recoil Check Valve';
	UPDATE public.product_categories SET sort_order = 7  WHERE display = 'Accessories';
	UPDATE public.product_categories SET sort_order = 8  WHERE display = 'Ductile Iron';
	UPDATE public.product_categories SET sort_order = 9  WHERE display = 'PE 100';
	UPDATE public.product_categories SET sort_order = 10 WHERE display = 'Mild Steel';
	UPDATE public.product_categories SET sort_order = 11 WHERE display = 'Straight';
	UPDATE public.product_categories SET sort_order = 12 WHERE display = 'Stepped';
	UPDATE public.product_categories SET sort_order = 13 WHERE display = 'Flange Adapter';
	UPDATE public.product_categories SET sort_order = 14 WHERE display = 'End Cap';
	UPDATE public.product_categories SET sort_order = 15 WHERE display = 'High Pressure';
	UPDATE public.product_categories SET sort_order = 16 WHERE display = 'Repair';
	UPDATE public.product_categories SET sort_order = 17 WHERE display = 'Flanged';
	UPDATE public.product_categories SET sort_order = 18 WHERE display = 'Tapped';
	UPDATE public.product_categories SET sort_order = 19 WHERE display = 'Sewer OB';
	UPDATE public.product_categories SET sort_order = 20 WHERE display = 'HDPE';
	UPDATE public.product_categories SET sort_order = 21 WHERE display = 'Tapping Saddle';
	UPDATE public.product_categories SET sort_order = 22 WHERE display = 'DWV';
END
$$;


-- ============================================
-- Migration: 027_seed_product_group_sort_order.sql
-- ============================================
-- Migration 027: Set sort_order for product_groups
DO $$
BEGIN
	IF to_regclass('public.product_groups') IS NULL THEN
		RAISE NOTICE 'Skipping product_groups sort seed: public.product_groups does not exist';
		RETURN;
	END IF;

	UPDATE public.product_groups SET sort_order = 1  WHERE display = 'Resilient Seat';
	UPDATE public.product_groups SET sort_order = 2  WHERE display = 'Metal Seat';
	UPDATE public.product_groups SET sort_order = 3  WHERE display = 'Flanged';
	UPDATE public.product_groups SET sort_order = 4  WHERE display = 'Wafer';
	UPDATE public.product_groups SET sort_order = 5  WHERE display = 'Lugged';
	UPDATE public.product_groups SET sort_order = 6  WHERE display = 'Isolation';
	UPDATE public.product_groups SET sort_order = 7  WHERE display = 'Spring';
	UPDATE public.product_groups SET sort_order = 8  WHERE display = 'SA';
	UPDATE public.product_groups SET sort_order = 9  WHERE display = 'WA';
	UPDATE public.product_groups SET sort_order = 10 WHERE display = 'NT';
	UPDATE public.product_groups SET sort_order = 11 WHERE display = 'NZ Squat';
	UPDATE public.product_groups SET sort_order = 12 WHERE display = 'NZ Tall';
	UPDATE public.product_groups SET sort_order = 13 WHERE display = 'SS Bush';
	UPDATE public.product_groups SET sort_order = 14 WHERE display = 'Handwheel';
	UPDATE public.product_groups SET sort_order = 15 WHERE display = 'Anchor Legs';
	UPDATE public.product_groups SET sort_order = 16 WHERE display = 'Stem Cap';
	UPDATE public.product_groups SET sort_order = 17 WHERE display = 'NBR Ball';
	UPDATE public.product_groups SET sort_order = 18 WHERE display = 'Tee';
	UPDATE public.product_groups SET sort_order = 19 WHERE display = 'Bend';
	UPDATE public.product_groups SET sort_order = 20 WHERE display = 'Washout Bend';
	UPDATE public.product_groups SET sort_order = 21 WHERE display = 'Connector';
	UPDATE public.product_groups SET sort_order = 22 WHERE display = 'Hydrant Riser';
	UPDATE public.product_groups SET sort_order = 23 WHERE display = 'Socket Cap';
	UPDATE public.product_groups SET sort_order = 24 WHERE display = 'Taper';
	UPDATE public.product_groups SET sort_order = 25 WHERE display = 'Blank Flange';
	UPDATE public.product_groups SET sort_order = 26 WHERE display = 'Stainless Steel';
	UPDATE public.product_groups SET sort_order = 27 WHERE display = 'Ductile Iron';
	UPDATE public.product_groups SET sort_order = 28 WHERE display = 'Seal Coat';
	UPDATE public.product_groups SET sort_order = 29 WHERE display = 'MDPE Coating';
	UPDATE public.product_groups SET sort_order = 30 WHERE display = 'Restrained';
	UPDATE public.product_groups SET sort_order = 31 WHERE display = 'Gunmetal';
	UPDATE public.product_groups SET sort_order = 32 WHERE display = 'Blue Stripe';
	UPDATE public.product_groups SET sort_order = 33 WHERE display = 'SWJ';
END
$$;


-- ============================================
-- Migration: 028_direct_seed_taxonomy.sql
-- ============================================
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
-- SORT ORDER â€” types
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
-- SORT ORDER â€” categories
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
-- SORT ORDER â€” groups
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


-- ============================================
-- Migration: 029_fix_sort_order.sql
-- ============================================
-- Migration 029: Fix sort_order values on taxonomy tables
-- Directly updates all three tables using lower(trim()) matching.
-- Safe to re-run (UPDATE is idempotent).

BEGIN;

-- Types
UPDATE public.product_types SET sort_order = 1 WHERE lower(trim(display)) = 'valve';
UPDATE public.product_types SET sort_order = 2 WHERE lower(trim(display)) = 'fitting';
UPDATE public.product_types SET sort_order = 3 WHERE lower(trim(display)) = 'pipe';
UPDATE public.product_types SET sort_order = 4 WHERE lower(trim(display)) = 'coupling';
UPDATE public.product_types SET sort_order = 5 WHERE lower(trim(display)) = 'clamp';
UPDATE public.product_types SET sort_order = 6 WHERE lower(trim(display)) = 'brassware';
UPDATE public.product_types SET sort_order = 7 WHERE lower(trim(display)) = 'service connection';
UPDATE public.product_types SET sort_order = 8 WHERE lower(trim(display)) = 'pump';
UPDATE public.product_types SET sort_order = 9 WHERE lower(trim(display)) = 'streetware';

-- Categories
UPDATE public.product_categories SET sort_order = 1  WHERE lower(trim(display)) = 'gate valve';
UPDATE public.product_categories SET sort_order = 2  WHERE lower(trim(display)) = 'butterfly valve';
UPDATE public.product_categories SET sort_order = 3  WHERE lower(trim(display)) = 'hydrant';
UPDATE public.product_categories SET sort_order = 4  WHERE lower(trim(display)) = 'swing check valve';
UPDATE public.product_categories SET sort_order = 5  WHERE lower(trim(display)) = 'ball check valve';
UPDATE public.product_categories SET sort_order = 6  WHERE lower(trim(display)) = 'recoil check valve';
UPDATE public.product_categories SET sort_order = 7  WHERE lower(trim(display)) = 'accessories';
UPDATE public.product_categories SET sort_order = 8  WHERE lower(trim(display)) = 'ductile iron';
UPDATE public.product_categories SET sort_order = 9  WHERE lower(trim(display)) = 'pe 100';
UPDATE public.product_categories SET sort_order = 10 WHERE lower(trim(display)) = 'mild steel';
UPDATE public.product_categories SET sort_order = 11 WHERE lower(trim(display)) = 'straight';
UPDATE public.product_categories SET sort_order = 12 WHERE lower(trim(display)) = 'stepped';
UPDATE public.product_categories SET sort_order = 13 WHERE lower(trim(display)) = 'flange adapter';
UPDATE public.product_categories SET sort_order = 14 WHERE lower(trim(display)) = 'end cap';
UPDATE public.product_categories SET sort_order = 15 WHERE lower(trim(display)) = 'high pressure';
UPDATE public.product_categories SET sort_order = 16 WHERE lower(trim(display)) = 'repair';
UPDATE public.product_categories SET sort_order = 17 WHERE lower(trim(display)) = 'flanged';
UPDATE public.product_categories SET sort_order = 18 WHERE lower(trim(display)) = 'tapped';
UPDATE public.product_categories SET sort_order = 19 WHERE lower(trim(display)) = 'sewer ob';
UPDATE public.product_categories SET sort_order = 20 WHERE lower(trim(display)) = 'hdpe';
UPDATE public.product_categories SET sort_order = 21 WHERE lower(trim(display)) = 'tapping saddle';
UPDATE public.product_categories SET sort_order = 22 WHERE lower(trim(display)) = 'dwv';

-- Groups
UPDATE public.product_groups SET sort_order = 1  WHERE lower(trim(display)) = 'resilient seat';
UPDATE public.product_groups SET sort_order = 2  WHERE lower(trim(display)) = 'metal seat';
UPDATE public.product_groups SET sort_order = 3  WHERE lower(trim(display)) = 'flanged';
UPDATE public.product_groups SET sort_order = 4  WHERE lower(trim(display)) = 'wafer';
UPDATE public.product_groups SET sort_order = 5  WHERE lower(trim(display)) = 'lugged';
UPDATE public.product_groups SET sort_order = 6  WHERE lower(trim(display)) = 'isolation';
UPDATE public.product_groups SET sort_order = 7  WHERE lower(trim(display)) = 'spring';
UPDATE public.product_groups SET sort_order = 8  WHERE lower(trim(display)) = 'sa';
UPDATE public.product_groups SET sort_order = 9  WHERE lower(trim(display)) = 'wa';
UPDATE public.product_groups SET sort_order = 10 WHERE lower(trim(display)) = 'nt';
UPDATE public.product_groups SET sort_order = 11 WHERE lower(trim(display)) = 'nz squat';
UPDATE public.product_groups SET sort_order = 12 WHERE lower(trim(display)) = 'nz tall';
UPDATE public.product_groups SET sort_order = 13 WHERE lower(trim(display)) = 'ss bush';
UPDATE public.product_groups SET sort_order = 14 WHERE lower(trim(display)) = 'handwheel';
UPDATE public.product_groups SET sort_order = 15 WHERE lower(trim(display)) = 'anchor legs';
UPDATE public.product_groups SET sort_order = 16 WHERE lower(trim(display)) = 'stem cap';
UPDATE public.product_groups SET sort_order = 17 WHERE lower(trim(display)) = 'nbr ball';
UPDATE public.product_groups SET sort_order = 18 WHERE lower(trim(display)) = 'tee';
UPDATE public.product_groups SET sort_order = 19 WHERE lower(trim(display)) = 'bend';
UPDATE public.product_groups SET sort_order = 20 WHERE lower(trim(display)) = 'washout bend';
UPDATE public.product_groups SET sort_order = 21 WHERE lower(trim(display)) = 'connector';
UPDATE public.product_groups SET sort_order = 22 WHERE lower(trim(display)) = 'hydrant riser';
UPDATE public.product_groups SET sort_order = 23 WHERE lower(trim(display)) = 'socket cap';
UPDATE public.product_groups SET sort_order = 24 WHERE lower(trim(display)) = 'taper';
UPDATE public.product_groups SET sort_order = 25 WHERE lower(trim(display)) = 'blank flange';
UPDATE public.product_groups SET sort_order = 26 WHERE lower(trim(display)) = 'stainless steel';
UPDATE public.product_groups SET sort_order = 27 WHERE lower(trim(display)) = 'ductile iron';
UPDATE public.product_groups SET sort_order = 28 WHERE lower(trim(display)) = 'seal coat';
UPDATE public.product_groups SET sort_order = 29 WHERE lower(trim(display)) = 'mdpe coating';
UPDATE public.product_groups SET sort_order = 30 WHERE lower(trim(display)) = 'restrained';
UPDATE public.product_groups SET sort_order = 31 WHERE lower(trim(display)) = 'gunmetal';
UPDATE public.product_groups SET sort_order = 32 WHERE lower(trim(display)) = 'blue stripe';
UPDATE public.product_groups SET sort_order = 33 WHERE lower(trim(display)) = 'swj';

COMMIT;


-- ============================================
-- Migration: 20260416120000_add_locations_and_clearance_schema.sql
-- ============================================
-- Create locations lookup table for clearance products
CREATE TABLE locations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name varchar(255) NOT NULL UNIQUE,
  sort_order integer,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now()
);

-- Add location_id to vendor_products
ALTER TABLE vendor_products
ADD COLUMN location_id uuid REFERENCES locations(id) ON DELETE SET NULL;

-- Insert initial location values (Australian locations)
INSERT INTO locations (name, sort_order) VALUES
  ('Melbourne VIC', 1),
  ('Regional VIC', 2),
  ('Adelaide SA', 3),
  ('Regional SA', 4),
  ('Perth WA', 5),
  ('Regional WA', 6),
  ('Brisbane QLD', 7),
  ('Regional QLD', 8),
  ('Sydney NSW', 9),
  ('Regional NSW', 10),
  ('Canberra ACT', 11),
  ('Regional ACT', 12),
  ('Hobart TAS', 13),
  ('Regional TAS', 14),
  ('Darwin NT', 15),
  ('Regional NT', 16);

-- Enable RLS on locations table
ALTER TABLE locations ENABLE ROW LEVEL SECURITY;

-- RLS policy: anyone can read locations (they're a public lookup)
CREATE POLICY "locations_read_all" ON locations
  FOR SELECT USING (true);

-- RLS policy: only superuser/admin can insert locations
CREATE POLICY "locations_insert_superuser_admin" ON locations
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );

-- RLS policy: only superuser/admin can update locations
CREATE POLICY "locations_update_superuser_admin" ON locations
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );

-- RLS policy: only superuser/admin can delete locations
CREATE POLICY "locations_delete_superuser_admin" ON locations
  FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );



