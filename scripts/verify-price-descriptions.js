const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    const { data } = await supabase
      .from('price_table')
      .select('vendor_code, price, description, companies(company_name)')
      .limit(10);

    if (!data || data.length === 0) {
      console.log('No price_table entries found');
      return;
    }

    console.log('Sample price_table entries with descriptions:\n');
    data.forEach(row => {
      console.log(`  ${row.companies?.company_name} (${row.vendor_code}): "${ row.description || 'NULL'}" - $${row.price}`);
    });

    const { count } = await supabase
      .from('price_table')
      .select('id', { count: 'exact', head: true })
      .is('description', null);

    console.log(`\nPrice_table rows with NULL descriptions: ${count}`);
  } catch (err) {
    console.error('Error:', err.message);
  }
})();
