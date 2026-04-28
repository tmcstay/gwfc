-- Import WA Codes from staging to production tables
-- Resolves FKs:  
--  - water_authority name → companies.id
--  - type/category/group names → taxonomy IDs
--  - wa_code_alt_1/2 → wa_code_alternatives table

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
