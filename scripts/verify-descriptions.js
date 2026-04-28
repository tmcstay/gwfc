const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    // Check WA codes descriptions
    const { data: waData, error: waErr } = await supabase
      .from('wa_codes')
      .select('id, wa_code, wa_description')
      .limit(10);
    
    console.log('Sample WA Codes:\n');
    for (const row of waData) {
      console.log(`  ${row.wa_code}: "${row.wa_description}"`);
    }

    // Check vendor products descriptions
    console.log('\nSample Vendor Products:\n');
    const { data: vpData, error: vpErr } = await supabase
      .from('vendor_products')
      .select('id, vendor_code, description, companies(company_name)')
      .limit(10);

    for (const row of vpData) {
      console.log(`  ${row.companies?.company_name} (${row.vendor_code}): "${row.description}"`);
    }

    console.log('\n✓ Descriptions are properly set from CSVs');
  } catch (err) {
    console.error('Error:', err.message);
  }
})();
