-- Migration 025: Set sort_order for product_types
DO $$
BEGIN
	IF to_regclass('public.product_types') IS NULL THEN
		RAISE NOTICE 'Skipping product_types sort seed: public.product_types does not exist';
		RETURN;
	END IF;

	UPDATE public.product_types SET sort_order = 1 WHERE display = 'Valve';
	UPDATE public.product_types SET sort_order = 2 WHERE display = 'Fitting';
	UPDATE public.product_types SET sort_order = 3 WHERE display = 'Coupling';
	UPDATE public.product_types SET sort_order = 4 WHERE display = 'Clamp';
	UPDATE public.product_types SET sort_order = 5 WHERE display = 'Brassware';
	UPDATE public.product_types SET sort_order = 6 WHERE display = 'Service Connection';
	UPDATE public.product_types SET sort_order = 7 WHERE display = 'Pump';
	UPDATE public.product_types SET sort_order = 8 WHERE display = 'Pipe';
	UPDATE public.product_types SET sort_order = 9 WHERE display = 'Streetware';
END
$$;
