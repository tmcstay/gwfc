-- Migration 026: Set sort_order for product_categories
DO $$
BEGIN
	IF to_regclass('public.product_categories') IS NULL THEN
		RAISE NOTICE 'Skipping product_categories sort seed: public.product_categories does not exist';
		RETURN;
	END IF;

	UPDATE public.product_categories SET sort_order = 1  WHERE display = 'Gate Valve';
	UPDATE public.product_categories SET sort_order = 2  WHERE display = 'Butterfly Valve';
	UPDATE public.product_categories SET sort_order = 3  WHERE display = 'Hydrant';
	UPDATE public.product_categories SET sort_order = 4  WHERE display = 'Swing Check Valve';
	UPDATE public.product_categories SET sort_order = 5  WHERE display = 'Ball Check Valve';
	UPDATE public.product_categories SET sort_order = 6  WHERE display = 'Recoil Check Valve';
	UPDATE public.product_categories SET sort_order = 7  WHERE display = 'Accessories';
	UPDATE public.product_categories SET sort_order = 8  WHERE display = 'Ductile Iron';
	UPDATE public.product_categories SET sort_order = 9  WHERE display = 'PE 100';
	UPDATE public.product_categories SET sort_order = 10 WHERE display = 'Mild Steel';
	UPDATE public.product_categories SET sort_order = 11 WHERE display = 'Straight';
	UPDATE public.product_categories SET sort_order = 12 WHERE display = 'Stepped';
	UPDATE public.product_categories SET sort_order = 13 WHERE display = 'Flange Adapter';
	UPDATE public.product_categories SET sort_order = 14 WHERE display = 'End Cap';
	UPDATE public.product_categories SET sort_order = 15 WHERE display = 'High Pressure';
	UPDATE public.product_categories SET sort_order = 16 WHERE display = 'Repair';
	UPDATE public.product_categories SET sort_order = 17 WHERE display = 'Flanged';
	UPDATE public.product_categories SET sort_order = 18 WHERE display = 'Tapped';
	UPDATE public.product_categories SET sort_order = 19 WHERE display = 'Sewer OB';
	UPDATE public.product_categories SET sort_order = 20 WHERE display = 'HDPE';
	UPDATE public.product_categories SET sort_order = 21 WHERE display = 'Tapping Saddle';
	UPDATE public.product_categories SET sort_order = 22 WHERE display = 'DWV';
END
$$;
