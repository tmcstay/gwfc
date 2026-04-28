-- Promote user and broaden key RLS policies for admin/superuser access.

-- Promote the most recently created auth user profile to superuser.
UPDATE public.profiles p
SET role = 'superuser', updated_at = now(), is_active = true
WHERE p.id = (
  SELECT u.id
  FROM auth.users u
  ORDER BY u.created_at DESC
  LIMIT 1
);

-- GW products: allow admin + superuser.
DROP POLICY IF EXISTS gw_products_admin_only ON public.gw_products;
DROP POLICY IF EXISTS gw_products_admin_or_superuser ON public.gw_products;
CREATE POLICY gw_products_admin_or_superuser ON public.gw_products
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- Vendor products: owner company or admin/superuser.
DROP POLICY IF EXISTS vendor_own_products ON public.vendor_products;
DROP POLICY IF EXISTS vendor_products_access ON public.vendor_products;
CREATE POLICY vendor_products_access ON public.vendor_products
  USING (
    vendor_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- Price table: owner company or admin/superuser.
DROP POLICY IF EXISTS vendor_own_prices ON public.price_table;
DROP POLICY IF EXISTS price_table_access ON public.price_table;
CREATE POLICY price_table_access ON public.price_table
  USING (
    vendor_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );

-- WA stock: original sharing logic or admin/superuser.
DROP POLICY IF EXISTS wa_stock_own ON public.wa_stock_availability;
DROP POLICY IF EXISTS wa_stock_access ON public.wa_stock_availability;
CREATE POLICY wa_stock_access ON public.wa_stock_availability
  USING (
    reported_by_wa_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.wa_stock_visibility wsv
      WHERE wsv.sharing_wa_id = reported_by_wa_id
        AND wsv.visible_to_wa_id = (SELECT company_id FROM public.profiles WHERE id = auth.uid())
    )
    OR EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND role IN ('admin', 'superuser')
    )
  );
