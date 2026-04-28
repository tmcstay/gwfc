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
