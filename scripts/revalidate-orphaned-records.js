const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    console.log('Re-validating all 16 orphaned records...\n');

    // Get all wa_codes with gw_product_id
    const { data: wa, error: waErr } = await sb
      .from('wa_codes')
      .select('id, wa_code, gw_product_id, gw_listing')
      .not('gw_product_id', 'is', null)
      .order('wa_code');

    if (waErr) throw waErr;

    // Get all gw_products IDs
    const { data: gw, error: gwErr } = await sb
      .from('gw_products')
      .select('id, name');

    if (gwErr) throw gwErr;

    const gwIdMap = new Map(gw.map(g => [g.id, g.name]));

    // Find orphans
    const orphans = wa.filter(w => !gwIdMap.has(w.gw_product_id));
    const valid = wa.filter(w => gwIdMap.has(w.gw_product_id));

    console.log(`Total WA codes with gw_product_id: ${wa.length}`);
    console.log(`Valid links (found in gw_products): ${valid.length}`);
    console.log(`Flagged as orphaned: ${orphans.length}\n`);

    if (orphans.length === 0) {
      console.log('✓ NO ORPHANS FOUND - All gw_product_id references are valid!');
      console.log('\nThe previous check was incorrect.');
      return;
    }

    console.log('Checking each "orphaned" record in detail...\n');
    console.log('='.repeat(100));

    const detailedResults = [];

    for (const orphan of orphans) {
      // Check product_vendor_map for this UUID
      const { data: pvmRecords } = await sb
        .from('product_vendor_map')
        .select('*')
        .eq('gw_product_id', orphan.gw_product_id)
        .limit(1);

      // Check vendor_products
      const { data: vendorProducts } = await sb
        .from('vendor_products')
        .select('*')
        .eq('gw_product_id', orphan.gw_product_id)
        .limit(1);

      const result = {
        wa_code: orphan.wa_code,
        gw_listing: orphan.gw_listing,
        gw_product_id: orphan.gw_product_id,
        exists_in_gw_products: gwIdMap.has(orphan.gw_product_id),
        in_product_vendor_map: pvmRecords && pvmRecords.length > 0,
        has_vendor_products: vendorProducts && vendorProducts.length > 0,
        source_uid: pvmRecords && pvmRecords[0] ? pvmRecords[0].source_bubble_id : null,
        gw_product_name: gwIdMap.get(orphan.gw_product_id)
      };

      detailedResults.push(result);

      console.log(`\n[${orphan.wa_code}]`);
      console.log(`  gw_product_id: ${orphan.gw_product_id}`);
      console.log(
        `  In gw_products table: ${result.exists_in_gw_products ? '✓ YES' : '✗ NO'}`
      );
      console.log(
        `  In product_vendor_map: ${
          result.in_product_vendor_map ? '✓ YES (source: ' + result.source_uid + ')' : '✗ NO'
        }`
      );
      console.log(
        `  Has vendor_products: ${result.has_vendor_products ? '✓ YES' : '✗ NO'}`
      );
      if (result.gw_product_name) {
        console.log(`  GW Product Name: ${result.gw_product_name}`);
      }
    }

    console.log('\n' + '='.repeat(100));
    console.log('SUMMARY OF "ORPHANED" RECORDS\n');

    const actualOrphans = detailedResults.filter(r => !r.exists_in_gw_products);
    const falsePositives = detailedResults.filter(r => r.exists_in_gw_products);

    console.log(`True Orphans (UUID not in gw_products): ${actualOrphans.length}`);
    console.log(`False Positives (UUID exists but was missed): ${falsePositives.length}`);

    if (falsePositives.length > 0) {
      console.log('\n❌ FALSE POSITIVES (UUID EXISTS but initial check missed it):');
      falsePositives.forEach(fp => {
        console.log(`  - ${fp.wa_code} → ${fp.gw_product_id}`);
      });
    }

    if (actualOrphans.length > 0) {
      console.log('\n⚠️  TRUE ORPHANS (UUID does NOT exist):');
      actualOrphans.forEach(ao => {
        console.log(`  - ${ao.wa_code} → ${ao.gw_product_id}`);
      });
    }

    console.log('\n' + '='.repeat(100));
    console.log('FULL JSON REPORT\n');
    console.log(JSON.stringify(detailedResults, null, 2));

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
