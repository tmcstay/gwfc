-- Bubble CSV import: company branches -> staging.company_branches_raw
-- Source file: export_All-COMPANY-BRANCHES-modified_2026-04-01_23-57-29.csv

WITH rows_data (
  bubble_id,
  branch_name,
  branch_address,
  branch_email,
  branch_phone,
  company_level,
  parent_company_name,
  created_at,
  updated_at
) AS (
  VALUES
    ('1761084263937x338644176143732700', 'Glen Waverley', '125 Springvale Rd, Glen Waverley VIC 3150, Australia', 'sales_gw@danvor.com.au', '0397255300', 'Branch', 'Derwent Industries', 'Oct 22, 2025 8:34 am', 'Dec 17, 2025 12:36 pm'),
    ('1761084413213x354024683002438500', 'Brighton Depot', '327 Bay St, Brighton VIC 3186, Australia', 'brighton@sbw.com.au', '0382551100', 'Branch', 'South East Water', 'Oct 22, 2025 8:36 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086202749x231162424731928400', 'Eastern Ranges Water HO', '820 Whitehorse Rd, Box Hill VIC 3128, Australia', NULL, NULL, 'Head Office', 'SA Water', 'Oct 22, 2025 9:06 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086310076x653032690533505800', 'Southern Bays Water HO', '135 Bay Rd, Sandringham VIC 3191, Australia', NULL, NULL, 'Head Office', 'South East Water', 'Oct 22, 2025 9:08 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086491113x460705837986390850', 'Pipelines Inc HO', '4/26 College St, Darlinghurst NSW 2010, Australia', NULL, NULL, 'Head Office', 'Vinidex', 'Oct 22, 2025 9:11 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086553012x768157291994177300', 'Grange West Flow Control', '60 Gover St, North Adelaide SA 5006, Australia', NULL, NULL, 'Head Office', 'Grange West Flow Control', 'Oct 22, 2025 9:12 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086624660x335868718692777800', 'Danvor Industries HO', '17 Metcalf St, Dandenong South VIC 3175, Australia', NULL, NULL, 'Head Office', 'Derwent Industries', 'Oct 22, 2025 9:13 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086681495x954550517536674200', 'ALC Valves HO', '54 Enterprise Dr, Bundoora VIC 3083, Australia', NULL, NULL, 'Head Office', 'AVFI', 'Oct 22, 2025 9:14 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086918742x940528784071963400', 'Flexifam HO', '18 Childs Rd, Chipping Norton NSW 2170, Australia', NULL, NULL, 'Head Office', 'Iplex', 'Oct 22, 2025 9:18 am', 'Dec 17, 2025 12:36 pm'),
    ('1761086952908x322218727204981900', 'AC Whalan HO', NULL, NULL, NULL, 'Head Office', 'AC Whalan', 'Oct 22, 2025 9:19 am', 'Dec 17, 2025 12:36 pm'),
    ('1761087047254x339529723669156350', 'Craigieburn', '260 Hume Hwy, Craigieburn VIC 3064, Australia', 'craigieburn@flexifam.com.au', '0392221023', 'Branch', 'Iplex', 'Oct 22, 2025 9:20 am', 'Dec 17, 2025 12:36 pm'),
    ('1761793459196x107784189614179790', 'Western Corridor Water HO', '92 Pier St, Altona VIC 3018, Australia', NULL, NULL, 'Head Office', 'Greater Western Water', 'Oct 30, 2025 1:34 pm', 'Dec 17, 2025 12:36 pm'),
    ('1761793545532x881861001819682700', 'Altona Depot', '92 Pier St, Altona VIC 3018, Australia', 'altona@wcw.com.au', '0382119000', 'Branch', 'Service Stream', 'Oct 30, 2025 1:35 pm', 'Feb 25, 2026 3:52 pm'),
    ('1763935927036x806272432390808300', 'Sandringham Depot', '135 Bay Rd, Sandringham VIC 3191, Australia', 'sandringham@sbw.com.au', '0417225364', 'Branch', 'South East Water', 'Nov 24, 2025 8:42 am', 'Mar 5, 2026 1:59 pm'),
    ('1763947054845x316777097792384700', 'Northern Plains Water HO', '415 Sydney Rd, Brunswick VIC 3056, Australia', NULL, NULL, 'Head Office', 'Yarra Valley Water', 'Nov 24, 2025 11:47 am', 'Dec 17, 2025 12:36 pm'),
    ('1763947512326x484055246185466300', 'Brunswick Depot', '415 Sydney Rd, Brunswick VIC 3056, Australia', 'brunswick@npw.com.au', '0392173157', 'Branch', 'Yarra Valley Water', 'Nov 24, 2025 11:55 am', 'Dec 17, 2025 12:36 pm'),
    ('1765939350177x506325810554297800', 'Preston Depot', '220 High St, Preston VIC 3072, Australia', 'preston@npw.com.au', '0391234120', 'Branch', 'Yarra Valley Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350276x920244875288652700', 'Coburg Depot', '180 Bell St, Coburg VIC 3058, Australia', 'coburg@npw.com.au', '0391234130', 'Branch', 'Yarra Valley Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350400x109977195786807200', 'Ringwood Depot', '171 Maroondah Hwy, Ringwood VIC 3134, Australia', 'ringwood@erw.com.au', '0391234220', 'Branch', 'SA Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350490x950893078062042400', 'Wantirna Depot', '249 Stud Rd, Wantirna South VIC 3152, Australia', 'wantirna@erw.com.au', '0391234230', 'Branch', 'SA Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350637x658523785870722000', 'Cheltenham Depot', '123 Nepean Hwy, Parkdale VIC 3195, Australia', 'cheltenham@sbw.com.au', '0391234330', 'Branch', 'South East Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm'),
    ('1765939350794x793349053470690400', 'Sunshine Depot', '324 Hampshire Rd, Sunshine VIC 3020, Australia', 'sunshine@wcw.com.au', '0391234420', 'Branch', 'Service Stream', 'Dec 17, 2025 1:12 pm', 'Feb 26, 2026 2:14 pm'),
    ('1765939350903x765370684887632000', 'Werribee Depot', '57 Watton St, Werribee VIC 3030, Australia', 'werribee@wcw.com.au', '0391234430', 'Branch', 'Greater Western Water', 'Dec 17, 2025 1:12 pm', 'Dec 17, 2025 1:12 pm')
)
INSERT INTO staging.company_branches_raw (
  bubble_id,
  company_bubble_id,
  branch_name,
  company_level,
  email,
  phone,
  address_line1,
  created_at,
  updated_at
)
SELECT
  r.bubble_id,
  c.bubble_id,
  r.branch_name,
  r.company_level,
  r.branch_email,
  r.branch_phone,
  r.branch_address,
  r.created_at,
  r.updated_at
FROM rows_data r
LEFT JOIN staging.companies_raw c
  ON c.company_name = r.parent_company_name
ON CONFLICT (bubble_id) DO UPDATE
SET
  company_bubble_id = EXCLUDED.company_bubble_id,
  branch_name = EXCLUDED.branch_name,
  company_level = EXCLUDED.company_level,
  email = EXCLUDED.email,
  phone = EXCLUDED.phone,
  address_line1 = EXCLUDED.address_line1,
  created_at = EXCLUDED.created_at,
  updated_at = EXCLUDED.updated_at;
