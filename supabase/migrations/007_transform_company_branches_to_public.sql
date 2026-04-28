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
