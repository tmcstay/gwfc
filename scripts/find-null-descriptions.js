const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    const { data, error } = await supabase
      .from('vendor_products')
      .select('id, vendor_code, listing, description, companies(company_name)')
      .is('description', null)
      .limit(20);

    if (error) throw error;

    console.log(`Found ${data.length} vendor products with NULL description:\n`);
    data.forEach(row => {
      console.log(`  ${row.companies?.company_name || 'Unknown'} | ${row.vendor_code} | Listing ${row.listing}`);
    });

  } catch (err) {
    console.error('Error:', err.message);
  }
})();
