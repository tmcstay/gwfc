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
