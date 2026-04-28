-- Migration 024: Add sort_order to product taxonomy tables
-- Allows product_types, product_categories, and product_groups to be
-- ordered by an explicit sort position rather than alphabetically.

ALTER TABLE IF EXISTS public.product_types
  ADD COLUMN IF NOT EXISTS sort_order integer;

ALTER TABLE IF EXISTS public.product_categories
  ADD COLUMN IF NOT EXISTS sort_order integer;

ALTER TABLE IF EXISTS public.product_groups
  ADD COLUMN IF NOT EXISTS sort_order integer;
