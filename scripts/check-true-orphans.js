const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    console.log('Checking all WA codes for true orphaned gw_product_id references...\n');

    // Fetch all wa_codes with gw_product_id set  
    const { data: wa, error: waErr } = await sb
      .from('wa_codes')
      .select('id, wa_code, gw_product_id, gw_listing')
      .not('gw_product_id', 'is', null)
      .order('wa_code');

    if (waErr) throw waErr;

    console.log(`Loaded ${wa.length} WA codes with gw_product_id set\n`);

    // Fetch ALL gw_products with proper pagination
    console.log('Loading all gw_products (with pagination)...');
    let allGwProducts = [];
    let from = 0;
    const pageSize = 1000;

    while (true) {
      const { data, error } = await sb
        .from('gw_products')
        .select('id, name')
        .range(from, from + pageSize - 1);

      if (error) throw error;
      if (data.length === 0) break;

      allGwProducts = allGwProducts.concat(data);
      from += pageSize;
      console.log(`  Loaded ${allGwProducts.length} gw_products so far...`);
    }

    console.log(`\nTotal gw_products loaded: ${allGwProducts.length}\n`);

    const gwMap = new Map();
    allGwProducts.forEach(gw => {
      gwMap.set(gw.id, gw.name);
    });

    // Check each one individually
    const orphans = [];
    const valid = [];

    for (const waRecord of wa) {
      if (gwMap.has(waRecord.gw_product_id)) {
        valid.push({
          wa_code: waRecord.wa_code,
          gw_listing: waRecord.gw_listing,
          gw_product_id: waRecord.gw_product_id,
          gw_name: gwMap.get(waRecord.gw_product_id)
        });
      } else {
        orphans.push({
          wa_code: waRecord.wa_code,
          gw_listing: waRecord.gw_listing,
          gw_product_id: waRecord.gw_product_id
        });
      }
    }

    console.log('='.repeat(80));
    console.log('ORPHANED GW PRODUCT REFERENCES');
    console.log('='.repeat(80) + '\n');
    console.log(`Valid links: ${valid.length}`);
    console.log(`Orphaned links: ${orphans.length}`);
    console.log(`Orphan rate: ${((orphans.length / wa.length) * 100).toFixed(2)}%\n`);

    if (orphans.length > 0) {
      console.log('ORPHANED WA CODES (gw_product_id does not exist in gw_products table):\n');
      console.table(orphans);

      console.log('\n' + '='.repeat(80));
      console.log('FULL JSON REPORT');
      console.log('='.repeat(80) + '\n');
      console.log(JSON.stringify({
        summary: {
          total_wa_with_gw_id: wa.length,
          total_gw_products: gwMap.size,
          valid_links: valid.length,
          orphaned_links: orphans.length,
          orphan_percentage: ((orphans.length / wa.length) * 100).toFixed(2) + '%'
        },
        orphaned_wa_codes: orphans
      }, null, 2));
    } else {
      console.log('✓ NO ORPHANS FOUND! All gw_product_id references are valid.');
      console.log('\nAll ' + valid.length + ' WA codes are properly linked to existing GW products.');
    }

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
