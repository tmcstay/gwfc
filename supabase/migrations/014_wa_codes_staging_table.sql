-- Staging table for raw WA Codes from Bubble CSV
-- Maps data to actual schema: wa_codes + wa_code_alternatives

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

CREATE INDEX IF NOT EXISTS idx_wa_import_water_authority_id ON staging.wa_codes_import(water_authority_id);
CREATE INDEX IF NOT EXISTS idx_wa_import_wa_code ON staging.wa_codes_import(wa_code);
