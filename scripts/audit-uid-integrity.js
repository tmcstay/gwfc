const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    // Fetch all WA codes with their original UID and gw_product_id
    const { data: waData, error: waError } = await sb
      .from('wa_codes')
      .select(`
        id,
        wa_code,
        gw_listing,
        gw_product_id,
        original_gw_uid:raw_metadata->>'Original GW UID'
      `)
      .order('wa_code');

    if (waError) throw waError;

    // Fetch all GW products with their IDs
    const { data: gwData, error: gwError } = await sb
      .from('gw_products')
      .select('id, name, description');

    if (gwError) throw gwError;

    // Create a map of GW product IDs for quick lookup
    const gwMap = new Map(gwData.map(gw => [gw.id, gw]));

    // Analyze the data
    const report = {
      total_wa_codes: waData.length,
      linked_to_gw: 0,
      missing_gw_link: [],
      linked_details: []
    };

    waData.forEach(wa => {
      const linkedGw = gwMap.get(wa.gw_product_id);
      
      if (wa.gw_product_id && linkedGw) {
        report.linked_to_gw++;
        report.linked_details.push({
          wa_code: wa.wa_code,
          original_gw_uid: wa.original_gw_uid || 'NULL',
          gw_listing: wa.gw_listing || 'NULL',
          gw_product_id: wa.gw_product_id,
          gw_product_name: linkedGw.name
        });
      } else {
        report.missing_gw_link.push({
          wa_code: wa.wa_code,
          original_gw_uid: wa.original_gw_uid || 'NULL',
          gw_listing: wa.gw_listing || 'NULL',
          gw_product_id: wa.gw_product_id || 'NULL',
          reason: !wa.gw_product_id ? 'No GW product ID set' : 'GW product ID does not exist'
        });
      }
    });

    console.log('\n========== UID INTEGRITY AUDIT ==========\n');
    console.log(`Total WA Codes: ${report.total_wa_codes}`);
    console.log(`Linked to GW Products: ${report.linked_to_gw}`);
    console.log(`Missing GW Link: ${report.missing_gw_link.length}`);
    
    if (report.missing_gw_link.length > 0) {
      console.log('\n========== MISSING LINKAGES ==========\n');
      console.table(report.missing_gw_link);
    }

    console.log('\n========== SAMPLE LINKED ==========\n');
    console.table(report.linked_details.slice(0, 5));

    console.log('\n========== FULL REPORT JSON ==========\n');
    console.log(JSON.stringify(report, null, 2));

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
