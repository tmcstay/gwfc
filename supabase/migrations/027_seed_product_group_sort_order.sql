-- Migration 027: Set sort_order for product_groups
DO $$
BEGIN
	IF to_regclass('public.product_groups') IS NULL THEN
		RAISE NOTICE 'Skipping product_groups sort seed: public.product_groups does not exist';
		RETURN;
	END IF;

	UPDATE public.product_groups SET sort_order = 1  WHERE display = 'Resilient Seat';
	UPDATE public.product_groups SET sort_order = 2  WHERE display = 'Metal Seat';
	UPDATE public.product_groups SET sort_order = 3  WHERE display = 'Flanged';
	UPDATE public.product_groups SET sort_order = 4  WHERE display = 'Wafer';
	UPDATE public.product_groups SET sort_order = 5  WHERE display = 'Lugged';
	UPDATE public.product_groups SET sort_order = 6  WHERE display = 'Isolation';
	UPDATE public.product_groups SET sort_order = 7  WHERE display = 'Spring';
	UPDATE public.product_groups SET sort_order = 8  WHERE display = 'SA';
	UPDATE public.product_groups SET sort_order = 9  WHERE display = 'WA';
	UPDATE public.product_groups SET sort_order = 10 WHERE display = 'NT';
	UPDATE public.product_groups SET sort_order = 11 WHERE display = 'NZ Squat';
	UPDATE public.product_groups SET sort_order = 12 WHERE display = 'NZ Tall';
	UPDATE public.product_groups SET sort_order = 13 WHERE display = 'SS Bush';
	UPDATE public.product_groups SET sort_order = 14 WHERE display = 'Handwheel';
	UPDATE public.product_groups SET sort_order = 15 WHERE display = 'Anchor Legs';
	UPDATE public.product_groups SET sort_order = 16 WHERE display = 'Stem Cap';
	UPDATE public.product_groups SET sort_order = 17 WHERE display = 'NBR Ball';
	UPDATE public.product_groups SET sort_order = 18 WHERE display = 'Tee';
	UPDATE public.product_groups SET sort_order = 19 WHERE display = 'Bend';
	UPDATE public.product_groups SET sort_order = 20 WHERE display = 'Washout Bend';
	UPDATE public.product_groups SET sort_order = 21 WHERE display = 'Connector';
	UPDATE public.product_groups SET sort_order = 22 WHERE display = 'Hydrant Riser';
	UPDATE public.product_groups SET sort_order = 23 WHERE display = 'Socket Cap';
	UPDATE public.product_groups SET sort_order = 24 WHERE display = 'Taper';
	UPDATE public.product_groups SET sort_order = 25 WHERE display = 'Blank Flange';
	UPDATE public.product_groups SET sort_order = 26 WHERE display = 'Stainless Steel';
	UPDATE public.product_groups SET sort_order = 27 WHERE display = 'Ductile Iron';
	UPDATE public.product_groups SET sort_order = 28 WHERE display = 'Seal Coat';
	UPDATE public.product_groups SET sort_order = 29 WHERE display = 'MDPE Coating';
	UPDATE public.product_groups SET sort_order = 30 WHERE display = 'Restrained';
	UPDATE public.product_groups SET sort_order = 31 WHERE display = 'Gunmetal';
	UPDATE public.product_groups SET sort_order = 32 WHERE display = 'Blue Stripe';
	UPDATE public.product_groups SET sort_order = 33 WHERE display = 'SWJ';
END
$$;
