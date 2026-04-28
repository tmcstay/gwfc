const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    console.log('Checking GW Product orphans in wa_codes table...\n');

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
      .select('id');

    if (gwErr) throw gwErr;

    const gwIdSet = new Set(gw.map(g => g.id));

    // Find orphans
    const orphans = wa.filter(w => !gwIdSet.has(w.gw_product_id));
    const valid = wa.filter(w => gwIdSet.has(w.gw_product_id));

    console.log(`Total WA codes with gw_product_id set: ${wa.length}`);
    console.log(`Total GW products in DB: ${gw.length}`);
    console.log(`Valid wa_codes → gw_products links: ${valid.length}`);
    console.log(`ORPHANED wa_codes (gw_product_id not in DB): ${orphans.length}`);

    if (orphans.length > 0) {
      console.log('\n========== ORPHANED GW PRODUCT IDS ==========\n');
      console.table(orphans.slice(0, 20));
      console.log(`\n... and ${orphans.length - 20} more` + (orphans.length > 20 ? '' : ''));
    }

    console.log(JSON.stringify(
      {
        total_wa_with_gw_id: wa.length,
        total_gw_products: gw.length,
        valid_links: valid.length,
        orphaned_count: orphans.length,
        orphaned_percentage: ((orphans.length / wa.length) * 100).toFixed(2) + '%'
      },
      null,
      2
    ));

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
