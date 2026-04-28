-- Migration 029: Fix sort_order values on taxonomy tables
-- Directly updates all three tables using lower(trim()) matching.
-- Safe to re-run (UPDATE is idempotent).

BEGIN;

-- Types
UPDATE public.product_types SET sort_order = 1 WHERE lower(trim(display)) = 'valve';
UPDATE public.product_types SET sort_order = 2 WHERE lower(trim(display)) = 'fitting';
UPDATE public.product_types SET sort_order = 3 WHERE lower(trim(display)) = 'pipe';
UPDATE public.product_types SET sort_order = 4 WHERE lower(trim(display)) = 'coupling';
UPDATE public.product_types SET sort_order = 5 WHERE lower(trim(display)) = 'clamp';
UPDATE public.product_types SET sort_order = 6 WHERE lower(trim(display)) = 'brassware';
UPDATE public.product_types SET sort_order = 7 WHERE lower(trim(display)) = 'service connection';
UPDATE public.product_types SET sort_order = 8 WHERE lower(trim(display)) = 'pump';
UPDATE public.product_types SET sort_order = 9 WHERE lower(trim(display)) = 'streetware';

-- Categories
UPDATE public.product_categories SET sort_order = 1  WHERE lower(trim(display)) = 'gate valve';
UPDATE public.product_categories SET sort_order = 2  WHERE lower(trim(display)) = 'butterfly valve';
UPDATE public.product_categories SET sort_order = 3  WHERE lower(trim(display)) = 'hydrant';
UPDATE public.product_categories SET sort_order = 4  WHERE lower(trim(display)) = 'swing check valve';
UPDATE public.product_categories SET sort_order = 5  WHERE lower(trim(display)) = 'ball check valve';
UPDATE public.product_categories SET sort_order = 6  WHERE lower(trim(display)) = 'recoil check valve';
UPDATE public.product_categories SET sort_order = 7  WHERE lower(trim(display)) = 'accessories';
UPDATE public.product_categories SET sort_order = 8  WHERE lower(trim(display)) = 'ductile iron';
UPDATE public.product_categories SET sort_order = 9  WHERE lower(trim(display)) = 'pe 100';
UPDATE public.product_categories SET sort_order = 10 WHERE lower(trim(display)) = 'mild steel';
UPDATE public.product_categories SET sort_order = 11 WHERE lower(trim(display)) = 'straight';
UPDATE public.product_categories SET sort_order = 12 WHERE lower(trim(display)) = 'stepped';
UPDATE public.product_categories SET sort_order = 13 WHERE lower(trim(display)) = 'flange adapter';
UPDATE public.product_categories SET sort_order = 14 WHERE lower(trim(display)) = 'end cap';
UPDATE public.product_categories SET sort_order = 15 WHERE lower(trim(display)) = 'high pressure';
UPDATE public.product_categories SET sort_order = 16 WHERE lower(trim(display)) = 'repair';
UPDATE public.product_categories SET sort_order = 17 WHERE lower(trim(display)) = 'flanged';
UPDATE public.product_categories SET sort_order = 18 WHERE lower(trim(display)) = 'tapped';
UPDATE public.product_categories SET sort_order = 19 WHERE lower(trim(display)) = 'sewer ob';
UPDATE public.product_categories SET sort_order = 20 WHERE lower(trim(display)) = 'hdpe';
UPDATE public.product_categories SET sort_order = 21 WHERE lower(trim(display)) = 'tapping saddle';
UPDATE public.product_categories SET sort_order = 22 WHERE lower(trim(display)) = 'dwv';

-- Groups
UPDATE public.product_groups SET sort_order = 1  WHERE lower(trim(display)) = 'resilient seat';
UPDATE public.product_groups SET sort_order = 2  WHERE lower(trim(display)) = 'metal seat';
UPDATE public.product_groups SET sort_order = 3  WHERE lower(trim(display)) = 'flanged';
UPDATE public.product_groups SET sort_order = 4  WHERE lower(trim(display)) = 'wafer';
UPDATE public.product_groups SET sort_order = 5  WHERE lower(trim(display)) = 'lugged';
UPDATE public.product_groups SET sort_order = 6  WHERE lower(trim(display)) = 'isolation';
UPDATE public.product_groups SET sort_order = 7  WHERE lower(trim(display)) = 'spring';
UPDATE public.product_groups SET sort_order = 8  WHERE lower(trim(display)) = 'sa';
UPDATE public.product_groups SET sort_order = 9  WHERE lower(trim(display)) = 'wa';
UPDATE public.product_groups SET sort_order = 10 WHERE lower(trim(display)) = 'nt';
UPDATE public.product_groups SET sort_order = 11 WHERE lower(trim(display)) = 'nz squat';
UPDATE public.product_groups SET sort_order = 12 WHERE lower(trim(display)) = 'nz tall';
UPDATE public.product_groups SET sort_order = 13 WHERE lower(trim(display)) = 'ss bush';
UPDATE public.product_groups SET sort_order = 14 WHERE lower(trim(display)) = 'handwheel';
UPDATE public.product_groups SET sort_order = 15 WHERE lower(trim(display)) = 'anchor legs';
UPDATE public.product_groups SET sort_order = 16 WHERE lower(trim(display)) = 'stem cap';
UPDATE public.product_groups SET sort_order = 17 WHERE lower(trim(display)) = 'nbr ball';
UPDATE public.product_groups SET sort_order = 18 WHERE lower(trim(display)) = 'tee';
UPDATE public.product_groups SET sort_order = 19 WHERE lower(trim(display)) = 'bend';
UPDATE public.product_groups SET sort_order = 20 WHERE lower(trim(display)) = 'washout bend';
UPDATE public.product_groups SET sort_order = 21 WHERE lower(trim(display)) = 'connector';
UPDATE public.product_groups SET sort_order = 22 WHERE lower(trim(display)) = 'hydrant riser';
UPDATE public.product_groups SET sort_order = 23 WHERE lower(trim(display)) = 'socket cap';
UPDATE public.product_groups SET sort_order = 24 WHERE lower(trim(display)) = 'taper';
UPDATE public.product_groups SET sort_order = 25 WHERE lower(trim(display)) = 'blank flange';
UPDATE public.product_groups SET sort_order = 26 WHERE lower(trim(display)) = 'stainless steel';
UPDATE public.product_groups SET sort_order = 27 WHERE lower(trim(display)) = 'ductile iron';
UPDATE public.product_groups SET sort_order = 28 WHERE lower(trim(display)) = 'seal coat';
UPDATE public.product_groups SET sort_order = 29 WHERE lower(trim(display)) = 'mdpe coating';
UPDATE public.product_groups SET sort_order = 30 WHERE lower(trim(display)) = 'restrained';
UPDATE public.product_groups SET sort_order = 31 WHERE lower(trim(display)) = 'gunmetal';
UPDATE public.product_groups SET sort_order = 32 WHERE lower(trim(display)) = 'blue stripe';
UPDATE public.product_groups SET sort_order = 33 WHERE lower(trim(display)) = 'swj';

COMMIT;
