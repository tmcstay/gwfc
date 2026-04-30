"""
Generate SQL to insert the two categories of missing vendor products:
1. 63 unmatched vendor products (zz_orig_uid = '') → import with gw_id = NULL
2. 4 vendor products whose GW stubs were added after the main import → import with gw_id linked
"""

import csv
import re
from datetime import datetime

CSV_PATH = r"c:\Users\Tony\Documents\gwfc\supabase\migrations\bubble\export_All-PRODUCTS--_2026-04-28_04-22-27.csv"
OUT_PATH = r"c:\Users\Tony\Documents\gwfc\supabase\migrations\20260429150000_import_missing_vendor_products.sql"

C = {
    'ANGLE':0,'APPLICATION':1,'APPROVALS':2,'BARREL':3,'BOLTS_QTY':4,'BOLTS_NUTS':5,
    'BRAND':6,'BYPASS':7,'CATEGORY':8,'CLOSURE':9,'COATING':10,'COMMENTS':11,
    'CONDITION':12,'CONTACT':13,'COUNTRY':14,'DESCRIPTION':15,'DISC':16,'DN':17,
    'END_TYPE':18,'FAMILY':19,'FILES':20,'FLANGE_TYPE':21,'FLANGES':22,'GASKETS':23,
    'GROUP':24,'HIDE_VENDOR':25,'IMAGES':26,'LENGTH':27,'LINER':28,'LISTING':29,
    'LOCATION':30,'MANUFACTURER':31,'MATERIAL':32,'MOQ':33,'OD':34,'OD_END':35,
    'OD_END2':36,'OD_START':37,'OD_START2':38,'OFFSET':39,'OFFTAKE':40,'PRESSURE':41,
    'QTY_SPLIT':42,'RANGE':43,'RANGE1':44,'SALE_PRICE':45,'SALE_QTY':46,'SALE_TYPE':47,
    'SEAL':48,'SEAT':49,'SORT':50,'STANDARD':51,'STEM':52,'TOP_MOUNT':53,'TURNS':54,
    'TYPE':55,'VENDOR':56,'VENDOR_CODE':57,'WEDGE':58,'WEIGHT':59,'ZZ_ARCHIVE':60,
    'ZZ_GWCODE':61,'ZZ_CLEARANCE':62,'ZZ_DISTRIB_APPR':63,'ZZ_DISTRIB_SUB':64,
    'ZZ_ID_CAT':65,'ZZ_ID_GRP':66,'ZZ_ID_KEY':67,'ZZ_ID_TY':68,'ZZ_IMAGE_NO':69,
    'ZZ_ORIG_LISTING':70,'ZZ_ORIG_UID':71,'ZZ_ORIG_VENDOR':72,'ZZ_ORIG_VC':73,
    'WA_CUST':74,'WA_VEND':75,'CREATED':76,'MODIFIED':77,'SLUG':78,'CREATOR':79,'UNIQUE_ID':80
}

def g(row, key):
    return row[C[key]].strip()

def sq(v):
    v = v.strip()
    return 'NULL' if not v else "'" + v.replace("'", "''") + "'"

def si(v):
    v = v.strip()
    if not v: return 'NULL'
    try: return str(int(float(v)))
    except: return 'NULL'

def sd(v):
    v = v.strip()
    if not v: return 'NULL'
    try: return str(round(float(v), 4))
    except: return 'NULL'

def sb(v):
    return 'true' if v.strip().lower() in ('yes','true','1') else 'false'

def dn(v):
    v = v.strip()
    if not v: return 'NULL'
    m = re.search(r'\d+', v)
    return m.group() if m else 'NULL'

def sarr(v):
    v = v.strip()
    if not v or v == '[]': return 'NULL'
    if v.startswith('[') and v.endswith(']'):
        inner = v[1:-1].strip()
        if not inner: return 'NULL'
        parts = [p.strip().strip('"') for p in inner.split(',') if p.strip()]
        if not parts: return 'NULL'
        return 'ARRAY[' + ','.join("'" + p.replace("'","''") + "'" for p in parts) + ']::text[]'
    return "ARRAY['" + v.replace("'","''") + "']::text[]"

def dt(v):
    v = v.strip()
    if not v: return 'NULL'
    for fmt in ('%b %d, %Y %I:%M %p', '%b %d, %Y %I:%M%p'):
        try:
            d = datetime.strptime(v, fmt)
            return "'" + d.strftime('%Y-%m-%d %H:%M:%S+00') + "'"
        except: pass
    return 'NULL'

# GW stubs we added — their unique_ids are now in the products table
STUB_UIDS = {
    '1760671942842x745378764105711600',
    '1760673180845x131296554647552000',
    '1760674080142x635290881851916300',
    '1764126534452x710979272336212000',
}

# Read CSV
gw_uids = set()
unmatched_rows = []   # zz_orig_uid = ''
stub_ref_rows = []    # zz_orig_uid in STUB_UIDS

with open(CSV_PATH, encoding='utf-8') as f:
    reader = csv.reader(f)
    next(reader)
    for row in reader:
        if len(row) < 81:
            row = row + [''] * (81 - len(row))
        vendor = row[C['VENDOR']].strip()
        uid = row[C['UNIQUE_ID']].strip()
        zz_orig = row[C['ZZ_ORIG_UID']].strip()

        if vendor == 'Grange West Flow Control':
            gw_uids.add(uid)
        elif not zz_orig:
            unmatched_rows.append(row)
        elif zz_orig in STUB_UIDS:
            stub_ref_rows.append(row)

print(f"Unmatched vendor products (no GW link): {len(unmatched_rows)}")
print(f"Vendor products referencing GW stubs: {len(stub_ref_rows)}")

def row_vals(row):
    vals = [
        sq(g(row,'TYPE')), sq(g(row,'CATEGORY')), sq(g(row,'GROUP')), sq(g(row,'VENDOR')),
        sq(g(row,'UNIQUE_ID')), sq(g(row,'SLUG')), sq(g(row,'ZZ_ORIG_UID')),
        si(g(row,'ZZ_ORIG_LISTING')), sq(g(row,'ZZ_ORIG_VC')), sq(g(row,'ZZ_GWCODE')),
        sb(g(row,'ZZ_CLEARANCE')), sq(g(row,'ZZ_DISTRIB_APPR')), sq(g(row,'ZZ_DISTRIB_SUB')),
        sq(g(row,'ZZ_ID_CAT')), sq(g(row,'ZZ_ID_GRP')), sq(g(row,'ZZ_ID_KEY')), sq(g(row,'ZZ_ID_TY')),
        sb(g(row,'ZZ_ARCHIVE')), sq(g(row,'VENDOR_CODE')), si(g(row,'LISTING')),
        sq(g(row,'DESCRIPTION')), sq(g(row,'SORT')),
        dn(g(row,'DN')), si(g(row,'OD')),
        sd(g(row,'OD_START')), sd(g(row,'OD_END')), sd(g(row,'OD_START2')), sd(g(row,'OD_END2')),
        sq(g(row,'OFFTAKE')), sd(g(row,'LENGTH')), sd(g(row,'WEIGHT')), sd(g(row,'TURNS')),
        sq(g(row,'RANGE')),
        sq(g(row,'ANGLE')), sq(g(row,'BARREL')), sq(g(row,'BYPASS')), sq(g(row,'CLOSURE')),
        sq(g(row,'COATING')), sq(g(row,'CONDITION')), sq(g(row,'DISC')), sq(g(row,'END_TYPE')),
        sq(g(row,'FLANGE_TYPE')), sq(g(row,'FLANGES')), sq(g(row,'GASKETS')), sq(g(row,'LINER')),
        sq(g(row,'LOCATION')), sq(g(row,'OFFSET')), sq(g(row,'PRESSURE')), sq(g(row,'SALE_TYPE')),
        sq(g(row,'SEAL')), sq(g(row,'SEAT')), sq(g(row,'STEM')), sq(g(row,'TOP_MOUNT')),
        sq(g(row,'WEDGE')),
        sarr(g(row,'MATERIAL')), sarr(g(row,'STANDARD')), sarr(g(row,'APPROVALS')), sarr(g(row,'APPLICATION')),
        si(g(row,'BOLTS_QTY')), sq(g(row,'BOLTS_NUTS')),
        sd(g(row,'SALE_PRICE')), si(g(row,'SALE_QTY')), si(g(row,'MOQ')),
        sb(g(row,'QTY_SPLIT')), sb(g(row,'HIDE_VENDOR')), sb(g(row,'ZZ_CLEARANCE')),
        sq(g(row,'COUNTRY')), sarr(g(row,'WA_CUST')), sarr(g(row,'WA_VEND')), sq(g(row,'COMMENTS')),
        dt(g(row,'CREATED')), dt(g(row,'MODIFIED')),
    ]
    return '  (' + ','.join(vals) + ')'

COLS_ALIAS = (
    'type_name,cat_name,grp_name,vendor_name,unique_id,slug,zz_orig_uid,zz_orig_listing,'
    'zz_orig_vc,zz_gwcode,zz_clearance,zz_distrib_appr,zz_distrib_sub,zz_id_cat,zz_id_grp,'
    'zz_id_key,zz_id_ty,is_archived,vendor_code,listing,name_val,sort_val,'
    'dn_primary,od_mm,od_start,od_end,od_start2,od_end2,offtake,length_mm,weight_kg,'
    'turns_to_close,range_text,angle,barrel,bypass,closure,coating,cond,disc,end_type,'
    'flange_type,flanges,gaskets,liner,loc,offset_type,pressure,sale_type,seal,seat,'
    'stem,top_mount,wedge,material,standard,approvals,application,bolts_qty,bolts_nuts,'
    'sale_price,sale_qty,moq,qty_split,hide_vendor,clearance,country,wa_cust,wa_vend,'
    'comments,created_at,updated_at'
)

INSERT_COLS = """  vendor_id, gw_id, source,
  unique_id, slug, zz_orig_uid, zz_orig_listing, zz_orig_vendor_code, zz_gw_code,
  zz_clearance, zz_distrib_appr, zz_distrib_sub, zz_id_cat, zz_id_grp, zz_id_key, zz_id_ty,
  is_archived, type_id, category_id, group_id,
  vendor_code, listing, name, sort,
  dn_primary, od_mm, od_start, od_end, od_start2, od_end2,
  offtake, length_mm, weight_kg, turns_to_close, range_text,
  angle, barrel, bypass, closure, coating, condition, disc, end_type,
  flange_type, flanges, gaskets, liner, location, offset_type,
  pressure, sale_type, seal, seat, stem, top_mount, wedge,
  material, standard, approvals, application,
  bolts_qty, bolts_nuts,
  sale_price_per_unit, sale_qty, moq, qty_split, hide_vendor, clearance,
  country_of_origin, wa_customer_codes, wa_vendor_codes, comments,
  created_at, updated_at"""

SELECT_COLS = """  co.id, {gw_id_expr}, 'csv',
  v.unique_id, NULLIF(v.slug,''), NULLIF(v.zz_orig_uid,''),
  NULLIF(v.zz_orig_listing::text,'')::integer, NULLIF(v.zz_orig_vc,''), NULLIF(v.zz_gwcode,''),
  v.zz_clearance::boolean, NULLIF(v.zz_distrib_appr,''), NULLIF(v.zz_distrib_sub,''),
  NULLIF(v.zz_id_cat,''), NULLIF(v.zz_id_grp,''), NULLIF(v.zz_id_key,''), NULLIF(v.zz_id_ty,''),
  v.is_archived::boolean, ty.id, ca.id, gr.id,
  NULLIF(v.vendor_code,''), NULLIF(v.listing::text,'')::integer, NULLIF(v.name_val,''), NULLIF(v.sort_val,''),
  NULLIF(v.dn_primary::text,'')::integer, NULLIF(v.od_mm::text,'')::integer,
  NULLIF(v.od_start::text,'')::decimal, NULLIF(v.od_end::text,'')::decimal,
  NULLIF(v.od_start2::text,'')::decimal, NULLIF(v.od_end2::text,'')::decimal,
  NULLIF(v.offtake,''), NULLIF(v.length_mm::text,'')::decimal,
  NULLIF(v.weight_kg::text,'')::decimal, NULLIF(v.turns_to_close::text,'')::decimal,
  NULLIF(v.range_text,''),
  NULLIF(v.angle,''), NULLIF(v.barrel,''), NULLIF(v.bypass,''), NULLIF(v.closure,''),
  NULLIF(v.coating,''), NULLIF(v.cond,''), NULLIF(v.disc,''), NULLIF(v.end_type,''),
  NULLIF(v.flange_type,''), NULLIF(v.flanges,''), NULLIF(v.gaskets,''), NULLIF(v.liner,''),
  NULLIF(v.loc,''), NULLIF(v.offset_type,''),
  NULLIF(v.pressure,''), NULLIF(v.sale_type,''), NULLIF(v.seal,''), NULLIF(v.seat,''),
  NULLIF(v.stem,''), NULLIF(v.top_mount,''), NULLIF(v.wedge,''),
  v.material::text[], v.standard::text[], v.approvals::text[], v.application::text[],
  NULLIF(v.bolts_qty::text,'')::integer, NULLIF(v.bolts_nuts,''),
  NULLIF(v.sale_price::text,'')::decimal, NULLIF(v.sale_qty::text,'')::integer,
  NULLIF(v.moq::text,'')::integer,
  v.qty_split::boolean, v.hide_vendor::boolean, v.clearance::boolean,
  NULLIF(v.country,''), v.wa_cust::text[], v.wa_vend::text[], NULLIF(v.comments,''),
  COALESCE(v.created_at::timestamptz, now()), COALESCE(v.updated_at::timestamptz, now())"""

CTE_BASE = """WITH
  ty AS (SELECT id, display FROM product_types),
  ca AS (SELECT pc.id, pc.display AS cat_name, pt.display AS type_name
         FROM product_categories pc JOIN product_types pt ON pc.type_id = pt.id),
  gr AS (SELECT pg.id, pg.display AS grp_name, pc.display AS cat_name, pt.display AS type_name
         FROM product_groups pg
         JOIN product_categories pc ON pg.category_id = pc.id
         JOIN product_types pt ON pc.type_id = pt.id),
  co AS (SELECT id, company_name FROM companies)"""

JOIN_BASE = """JOIN co ON co.company_name = v.vendor_name
LEFT JOIN ty ON ty.display = v.type_name
LEFT JOIN ca ON ca.cat_name = v.cat_name AND ca.type_name = v.type_name
LEFT JOIN gr ON gr.grp_name = v.grp_name AND gr.cat_name = v.cat_name AND gr.type_name = v.type_name"""

lines = []
lines.append('-- ============================================================')
lines.append('-- Import missing vendor products')
lines.append(f'-- Part 1: {len(unmatched_rows)} unmatched (no GW link) → gw_id = NULL')
lines.append(f'-- Part 2: {len(stub_ref_rows)} referencing newly-added GW stubs → gw_id linked')
lines.append('-- ============================================================')
lines.append('')
lines.append('BEGIN;')
lines.append('')

# Part 1: unmatched vendor products
lines.append('-- ============================================================')
lines.append('-- Part 1: Unmatched vendor products (gw_id = NULL, pending match)')
lines.append('-- ============================================================')
lines.append(CTE_BASE)
lines.append('INSERT INTO products (')
lines.append(INSERT_COLS)
lines.append(')')
lines.append('SELECT')
lines.append(SELECT_COLS.format(gw_id_expr='NULL'))
lines.append('FROM (VALUES')
lines.append(',\n'.join(row_vals(r) for r in unmatched_rows))
lines.append(f') AS v({COLS_ALIAS})')
lines.append(JOIN_BASE + ';')
lines.append('')

# Part 2: vendor products referencing GW stubs
lines.append('-- ============================================================')
lines.append('-- Part 2: Vendor products referencing newly-added GW stubs')
lines.append('-- ============================================================')
lines.append(CTE_BASE + ',')
lines.append('  gw_ref AS (SELECT id, unique_id FROM products WHERE gw_id IS NULL)')
lines.append('INSERT INTO products (')
lines.append(INSERT_COLS)
lines.append(')')
lines.append('SELECT')
lines.append(SELECT_COLS.format(gw_id_expr='gw_ref.id'))
lines.append('FROM (VALUES')
lines.append(',\n'.join(row_vals(r) for r in stub_ref_rows))
lines.append(f') AS v({COLS_ALIAS})')
lines.append(JOIN_BASE)
lines.append('JOIN gw_ref ON gw_ref.unique_id = v.zz_orig_uid;')
lines.append('')

lines.append('-- Summary')
lines.append("SELECT 'Total products' AS status, COUNT(*) AS n FROM products;")
lines.append("SELECT 'GW originals' AS status, COUNT(*) AS n FROM products WHERE gw_id IS NULL;")
lines.append("SELECT 'Vendor copies (linked)' AS status, COUNT(*) AS n FROM products WHERE gw_id IS NOT NULL;")
lines.append("SELECT 'Vendor unmatched (gw_id=NULL, not GW)' AS status, COUNT(*) AS n")
lines.append("  FROM products p JOIN companies c ON c.id = p.vendor_id")
lines.append("  WHERE p.gw_id IS NULL AND c.company_name != 'Grange West Flow Control';")
lines.append('')
lines.append('COMMIT;')

sql = '\n'.join(lines)
with open(OUT_PATH, 'w', encoding='utf-8') as f:
    f.write(sql)

print(f"Written: {OUT_PATH}")
print(f"Size: {len(sql):,} bytes")
