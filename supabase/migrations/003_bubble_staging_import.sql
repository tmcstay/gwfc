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
