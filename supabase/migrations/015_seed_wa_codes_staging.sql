-- Create staging table and seed with WA Codes data
-- Ensures table exists before populating

BEGIN;

-- Create staging table if not exists
CREATE TABLE IF NOT EXISTS staging.wa_codes_import (
  id BIGSERIAL PRIMARY KEY,
  -- Raw CSV fields
  available TEXT,
  branch TEXT,
  branch_contact TEXT,
  category TEXT,
  critical TEXT,
  "group" TEXT,
  gw_listing_text TEXT,
  original_gw_uid TEXT,
  type TEXT,
  wa_code TEXT NOT NULL,
  wa_code_alt_1 TEXT,
  wa_code_alt_2 TEXT,
  wa_description TEXT,
  water_authority TEXT NOT NULL,
  zz_sort TEXT,
  creation_date TEXT,
  modified_date TEXT,
  slug TEXT,
  creator TEXT,
  bubble_id TEXT UNIQUE,
  
  -- Processed fields (resolved FKs)
  water_authority_id UUID,
  type_id UUID,
  category_id UUID,
  group_id UUID,
  gw_listing_int INTEGER,
  is_critical BOOLEAN,
  
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Seed with sample WA Codes data
VALUES 
(NULL, NULL, NULL, 'Ductile Iron', false, 'Bend', '500751', '1756360985054x376258620599730940', 'Fitting', '60400', NULL, NULL, '80 FITTING DI BEND FL-FL 90 PN16', 'South East Water', '2000-2000-2000-080', 'Oct 13, 2025 2:18 pm', 'Mar 10, 2026 3:46 pm', NULL, 'App admin', '1760327297721x639603143284628700'),
(NULL, NULL, NULL, 'Gate Valve', false, 'Resilient Seat', '500038', '1756360971914x499453385505133060', 'Valve', '68851', NULL, NULL, '80 GATE VALVE RESILIENT SEAT FL-FL PN16 ACC', 'South East Water', '1000-1000-1000-080', 'Oct 17, 2025 1:32 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1760670133142x613553987584000000'),
(NULL, NULL, NULL, 'Straight', false, 'Stainless Steel', '501042', '1760660237356x963876161675591700', 'Coupling', '63785', NULL, NULL, '100 COUPLING STRAIGHT SS/DI 109-133 SHORT', 'Greater Western Water', '3000-3000-3000-100', 'Oct 17, 2025 10:49 am', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1760660384857x391551984616079360'),
(NULL, NULL, NULL, 'DWV', false, 'SWJ', '501069', '1763613439531x595732449381843000', 'Pipe', 'MAT-00565', NULL, NULL, '100 PIPE DWV SWJ SN6 6M', 'Greater Western Water', '5000---100', 'Nov 20, 2025 3:09 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1763613541015x532235019510874100'),
(false, NULL, NULL, 'Ductile Iron', false, 'Tee', '501153', '1764127177620x710531144948645900', 'Fitting', 'A300-0082', 'SAW03000082N', NULL, '200x150 FITTING DI TEE SP-SP-FL PN16', 'Service Stream', '2000-2000-2001-200', 'Feb 13, 2026 12:05 pm', 'Mar 10, 2026 3:46 pm', NULL, 'tmcstay@gmail.com', '1770946523224x525444371555287040');

COMMIT;
