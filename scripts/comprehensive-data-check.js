const { execSync } = require('node:child_process');
const { createClient } = require('@supabase/supabase-js');
const { createHash } = require('node:crypto');
const path = require('path');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

function uuidFromText(entity, source) {
  const text = `${entity}:${source}`;
  const hash = createHash('md5').update(text).digest('hex');
  return (
    hash.slice(0, 8) +
    '-' +
    hash.slice(8, 12) +
    '-' +
    hash.slice(12, 16) +
    '-' +
    hash.slice(16, 20) +
    '-' +
    hash.slice(20, 32)
  );
}

(async () => {
  try {
    console.log('='.repeat(100));
    console.log('COMPREHENSIVE DATA INTEGRITY CHECK');
    console.log('='.repeat(100) + '\n');

    // 1. Load all data
    console.log('[1] Loading all data...\n');

    const { data: allWa } = await sb.from('wa_codes').select('id, wa_code, gw_product_id, gw_listing').order('wa_code');
    console.log(`  Loaded ${allWa.length} wa_codes`);

    // Load all gw_products with pagination
    let allGwProducts = [];
    let from = 0;
    while (true) {
      const { data } = await sb
        .from('gw_products')
        .select('id, name')
        .range(from, from + 999);
      if (data.length === 0) break;
      allGwProducts = allGwProducts.concat(data);
      from += 1000;
    }
    console.log(`  Loaded ${allGwProducts.length} gw_products`);
    const gwProductSet = new Set(allGwProducts.map(g => g.id));

    const { data: allPvm } = await sb.from('product_vendor_map').select('*');
    console.log(`  Loaded ${allPvm.length} product_vendor_map entries`);
    const pvmBySourceUid = new Map();
    allPvm.forEach(entry => {
      const uid = String(entry.source_bubble_id || '').trim();
      if (!pvmBySourceUid.has(uid)) {
        pvmBySourceUid.set(uid, []);
      }
      pvmBySourceUid.get(uid).push(entry);
    });

    const { data: allVendorProducts } = await sb.from('vendor_products').select('*');
    console.log(`  Loaded ${allVendorProducts.length} vendor_products\n`);

    // 2. Analyze each WA code
    console.log('[2] Analyzing WA codes...\n');

    const analysis = {
      total_wa_codes: allWa.length,
      linked_with_gw_id: {
        count: 0,
        valid: [],
        invalid: []
      },
      unlinked_no_gw_id: {
        count: 0,
        codes: []
      },
      analysis_detail: {}
    };

    for (const wa of allWa) {
      const waCode = wa.wa_code;
      const detail = {
        wa_code: waCode,
        gw_product_id_in_wa: wa.gw_product_id,
        gw_product_id_exists: gwProductSet.has(wa.gw_product_id),
        in_product_vendor_map: pvmBySourceUid.has(wa.gw_product_id),
        has_vendor_products: allVendorProducts.some(vp => vp.gw_product_id === wa.gw_product_id),
        pvm_source_uids: [],
        vendor_count: 0
      };

      if (wa.gw_product_id) {
        // Has gw_product_id set
        analysis.linked_with_gw_id.count++;

        // Check if it's actually valid (exists in gw_products)
        if (gwProductSet.has(wa.gw_product_id)) {
          analysis.linked_with_gw_id.valid.push({
            wa_code: waCode,
            gw_product_id: wa.gw_product_id,
            has_vendor_products: detail.has_vendor_products
          });
        } else {
          analysis.linked_with_gw_id.invalid.push({
            wa_code: waCode,
            gw_product_id: wa.gw_product_id
          });
        }

        // Track if gw_product_id is used as a PVM key (unusual situation)
        if (pvmBySourceUid.has(wa.gw_product_id)) {
          detail.pvm_source_uids = pvmBySourceUid.get(wa.gw_product_id).map(e => e.source_bubble_id);
        }

        detail.vendor_count = allVendorProducts.filter(vp => vp.gw_product_id === wa.gw_product_id).length;
      } else {
        // No gw_product_id set
        analysis.unlinked_no_gw_id.count++;
        analysis.unlinked_no_gw_id.codes.push(waCode);
      }

      analysis.analysis_detail[waCode] = detail;
    }

    // 3. Print summary
    console.log('='.repeat(100));
    console.log('SUMMARY');
    console.log('='.repeat(100) + '\n');

    console.log(`Total WA codes: ${analysis.total_wa_codes}`);
    console.log(`\nLinked (have gw_product_id): ${analysis.linked_with_gw_id.count}`);
    console.log(`  ├─ Valid (gw_product_id exists in DB): ${analysis.linked_with_gw_id.valid.length}`);
    console.log(`  ├─ Invalid (gw_product_id NOT in DB): ${analysis.linked_with_gw_id.invalid.length}`);
    console.log(`  └─ With vendor products: ${analysis.linked_with_gw_id.valid.filter(v => v.has_vendor_products).length}`);

    console.log(`\nUnlinked (no gw_product_id): ${analysis.unlinked_no_gw_id.count}`);
    console.log(`  └─ Codes: ${analysis.unlinked_no_gw_id.codes.join(', ')}`);

    if (analysis.linked_with_gw_id.invalid.length > 0) {
      console.log('\n⚠️  ORPHANED GW PRODUCT IDS (set but not in DB):');
      analysis.linked_with_gw_id.invalid.forEach(inv => {
        console.log(`  - ${inv.wa_code}: ${inv.gw_product_id}`);
      });
    }

    // 4. Check the 6 unlinked codes
    if (analysis.unlinked_no_gw_id.count > 0) {
      console.log('\n' + '='.repeat(100));
      console.log('UNLINKED WA CODE DETAILS');
      console.log('='.repeat(100) + '\n');

      for (const code of analysis.unlinked_no_gw_id.codes) {
        const detail = analysis.analysis_detail[code];
        const waRow = allWa.find(w => w.wa_code === code);
        
        console.log(`[${code}]`);
        console.log(`  GW Listing: ${waRow.gw_listing}`);
        console.log(`  gw_product_id set in DB: ${waRow.gw_product_id || 'NULL'}`);
        console.log(`  Exists in gw_products: ${detail.gw_product_id_exists}`);
        console.log(`  In product_vendor_map: ${detail.in_product_vendor_map}`);
        console.log(`  Vendor products count: ${detail.vendor_count}`);
        if (detail.pvm_source_uids.length > 0) {
          console.log(`  PVM source UIDs: ${detail.pvm_source_uids.join('; ')}`);
        }
        console.log();
      }
    }

    // 5. Output JSON report
    console.log('='.repeat(100));
    console.log('FULL JSON REPORT');
    console.log('='.repeat(100) + '\n');
    console.log(JSON.stringify(analysis, null, 2));

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
