-- ============================================================
-- 019: Wire up the GW Code ↔ WA Code ↔ Vendor Code linkage
--
-- The intended data model:
--   wa_codes.gw_product_id  → gw_products.id   (WA Code → GW Code, UUID FK)
--   gw_products.wa_code_id  → wa_codes.id       (GW Code → WA Code, reverse FK)
--   vendor_products.gw_product_id → gw_products.id  (Vendor Code → GW Code)
--
-- Listing numbers (wa_codes.gw_listing, vendor_products.listing) are
-- informational only — all joins use UUID primary keys.
-- ============================================================

-- -------------------------------------------------------
-- Part A: Backfill gw_products.wa_code_id
-- Reads the 41 links already set in wa_codes.gw_product_id
-- and writes the reverse pointer into gw_products.
-- -------------------------------------------------------
UPDATE public.gw_products gp
SET
  wa_code_id = wc.id,
  updated_at = now()
FROM public.wa_codes wc
WHERE wc.gw_product_id = gp.id
  AND gp.wa_code_id IS NULL;


-- -------------------------------------------------------
-- Part B: Populate vendor_products from product_vendor_map
--
-- product_vendor_map holds the Bubble-imported vendor ↔ GW product
-- associations (one vendor per GW product in the original export).
-- Migrate these into the normalised vendor_products table so that
-- the standard FK chain wa_codes → gw_products → vendor_products
-- works end-to-end.
-- -------------------------------------------------------
INSERT INTO public.vendor_products (
  gw_product_id,
  vendor_id,
  vendor_code,
  created_at,
  updated_at
)
SELECT
  pvm.gw_product_id,
  pvm.vendor_company_id,
  pvm.vendor_code,
  now(),
  now()
FROM public.product_vendor_map pvm
WHERE pvm.vendor_company_id IS NOT NULL
ON CONFLICT (vendor_id, gw_product_id) DO UPDATE
  SET
    vendor_code = EXCLUDED.vendor_code,
    updated_at  = now();


-- -------------------------------------------------------
-- Part C: Allow authenticated users to read vendor_products
--
-- The original policy limits reads to the owning vendor only,
-- which prevents the WA Codes pricing page from showing vendor
-- info to customers / WA users.  Add a SELECT-only policy so
-- any authenticated session can read pricing rows.
-- -------------------------------------------------------
DROP POLICY IF EXISTS vendor_products_read_authenticated ON public.vendor_products;

CREATE POLICY vendor_products_read_authenticated ON public.vendor_products
  FOR SELECT
  USING (auth.uid() IS NOT NULL);
