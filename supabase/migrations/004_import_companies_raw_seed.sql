-- Bubble CSV import: companies -> staging.companies_raw
-- Source file: export_All-COMPANIES-modified--_2026-04-01_23-42-00.csv

INSERT INTO staging.companies_raw (
  bubble_id,
  company_name,
  co_short_name,
  company_types,
  domain,
  email,
  phone,
  sort_index,
  address_line1,
  logo_color_url,
  logo_white_url,
  created_at,
  updated_at
)
VALUES
  ('1740625447309x368992186983706300', 'AC Whalan', 'ACW', 'VENDOR', 'acwhalan.com.au', NULL, NULL, '100', NULL, NULL, NULL, 'Feb 27, 2025 1:34 pm', 'Mar 10, 2026 3:29 pm'),
  ('1747281654957x782509343876160500', 'Iplex', 'IPL', 'VENDOR', 'iplex.com.au', NULL, '131086', '40', '18 Childs Rd, Chipping Norton NSW 2170, Australia', NULL, NULL, 'May 15, 2025 1:30 pm', 'Mar 10, 2026 3:29 pm'),
  ('1747871112854x653370147082600400', 'AVFI', 'AVF', 'VENDOR', 'derwentindustries.com.au', NULL, '397221021', '60', '54 Enterprise Dr, Bundoora VIC 3083, Australia', NULL, NULL, 'May 22, 2025 9:15 am', 'Mar 10, 2026 3:29 pm'),
  ('1748501032593x909652727253972500', 'Derwent Industries', 'DER', 'VENDOR', 'derwent.com.au', 'sales@derwent.com.au', '397255303', '20', '19 Antonella Ct, Dandenong South VIC 3175, Australia', NULL, NULL, 'May 29, 2025 4:13 pm', 'Mar 10, 2026 3:29 pm'),
  ('1750056473963x436092016607135170', 'Grange West Flow Control', 'GWF', 'VENDOR , CUSTOMER', 'grangewest.com.au', NULL, NULL, '10', '60 Gover St, North Adelaide SA 5006, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1750147699058x241062000717440450/BlueLogo_Transparent_NoBuffer.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1754367351436x176130036917463420/WhiteLogo_Transparent_NoBuffer.png', 'Jun 16, 2025 4:17 pm', 'Mar 10, 2026 3:29 pm'),
  ('1753426702237x395173364656121540', 'Vinidex', 'VIN', 'VENDOR', 'vinidex.com.au', NULL, '131169', '50', '4/26 College St, Darlinghurst NSW 2010, Australia', NULL, NULL, 'Jul 25, 2025 4:28 pm', 'Mar 10, 2026 3:29 pm'),
  ('1754991350826x450612579777252000', 'South East Water', 'SEW', 'WATER AUTHORITY', 'sew.com.au', NULL, NULL, NULL, '101 Wells St, Frankston VIC 3199, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765941015689x580359000006649900/sbw.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765941015689x580359000006649900/sbw.png', 'Aug 12, 2025 7:05 pm', 'Mar 10, 2026 3:29 pm'),
  ('1755649724261x320301564796206200', 'SA Water', 'SAW', 'WATER AUTHORITY', 'sawater.com.au', NULL, NULL, NULL, '250 Victoria Square, Adelaide SA 5000, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1757027012241x609623446536816600/SA%20Water%20Colour.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1757027046280x780541854988484900/SA%20Water%20Colour.png', 'Aug 20, 2025 9:58 am', 'Mar 10, 2026 3:29 pm'),
  ('1761793384049x697232033977772700', 'Greater Western Water', 'GWW', 'WATER AUTHORITY', 'gww.com.au', NULL, NULL, NULL, '36 Macedon St, Sunbury VIC 3429, Australia', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765940231657x397783491823850100/wcw.png', '//7624375186f784fc38e9b931bc23dbd9.cdn.bubble.io/f1765940231657x397783491823850100/wcw.png', 'Oct 30, 2025 1:33 pm', 'Mar 10, 2026 3:29 pm'),
  ('1763946985666x738143750831310800', 'Yarra Valley Water', 'YVW', 'WATER AUTHORITY', 'yvw.com.au', NULL, NULL, NULL, '25-35 Lucknow St, Mitcham VIC 3132, Australia', NULL, NULL, 'Nov 24, 2025 11:46 am', 'Mar 10, 2026 3:29 pm'),
  ('1770613165843x845270223830424600', 'Daemco', 'DAE', 'VENDOR', NULL, NULL, NULL, '2', '65 Assembly Dr, Tullamarine VIC 3043, Australia', NULL, NULL, 'Feb 9, 2026 3:29 pm', 'Mar 10, 2026 3:29 pm'),
  ('1770945734447x694608673748106400', 'Service Stream', 'SST', 'CUSTOMER , WATER AUTHORITY', NULL, NULL, NULL, NULL, 'level 5/655 Collins St, Docklands VIC 3008, Australia', NULL, NULL, 'Feb 13, 2026 11:52 am', 'Mar 10, 2026 3:29 pm')
ON CONFLICT (bubble_id) DO UPDATE
SET
  company_name = EXCLUDED.company_name,
  co_short_name = EXCLUDED.co_short_name,
  company_types = EXCLUDED.company_types,
  domain = EXCLUDED.domain,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  sort_index = EXCLUDED.sort_index,
  address_line1 = EXCLUDED.address_line1,
  logo_color_url = EXCLUDED.logo_color_url,
  logo_white_url = EXCLUDED.logo_white_url,
  created_at = EXCLUDED.created_at,
  updated_at = EXCLUDED.updated_at;
