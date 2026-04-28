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
