-- ============================================================
-- 023: Add unique constraint to product_images
--
-- Ensures only one sort_order per gw_product_id
-- ============================================================

ALTER TABLE public.product_images
  ADD CONSTRAINT product_images_gw_product_id_sort_order_key 
  UNIQUE (gw_product_id, sort_order);
