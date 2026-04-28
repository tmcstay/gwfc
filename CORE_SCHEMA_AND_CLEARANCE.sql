-- ============================================
-- GWFC CORE SCHEMA + CLEARANCE MODULE
-- ============================================
-- This script:
-- 1. Drops all existing tables, types, and functions in public schema
-- 2. Applies core schema migrations (001-007)
-- 3. Applies clearance module migration
--
-- Skips data import migrations (008-029) to avoid dependency issues
--
-- WARNING: All data in public schema will be deleted
-- Run this in Supabase SQL Editor to initialize database schema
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



