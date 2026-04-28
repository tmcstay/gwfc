const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    // Find vendor products with price but NO description
    const { data, error } = await supabase
      .from('vendor_products')
      .select('id, vendor_code, listing, sale_price_per_unit, description, companies(company_name)')
      .not('sale_price_per_unit', 'is', null)
      .is('description', null);

    if (error) throw error;

    console.log(`Found ${data.length} vendor products with PRICE but NO description:\n`);
    data.forEach(row => {
      console.log(`  ${row.companies?.company_name} | ${row.vendor_code} | Listing ${row.listing} | Price: $${row.sale_price_per_unit}`);
    });

  } catch (err) {
    console.error('Error:', err.message);
  }
})();
