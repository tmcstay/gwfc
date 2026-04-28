-- ============================================================
-- 022: Create product-images storage bucket
--
-- Storage for product images. Images are organized by
-- gw_product_id. Public read access, admin upload/delete.
-- ============================================================

-- Create bucket if it doesn't exist
INSERT INTO storage.buckets (id, name, public, avif_autodetection)
VALUES ('product-images', 'product-images', true, false)
ON CONFLICT (id) DO NOTHING;
