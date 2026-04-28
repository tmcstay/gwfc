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
