const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });
const sb = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY);

(async () => {
  const { data: all } = await sb.from('wa_codes').select('wa_code, gw_product_id, gw_listing').order('wa_code');
  const withId = all.filter(w => w.gw_product_id);
  const withoutId = all.filter(w => !w.gw_product_id);
  
  console.log('TOTAL WA Codes: ' + all.length);
  console.log('WITH gw_product_id: ' + withId.length);
  console.log('WITHOUT gw_product_id: ' + withoutId.length);
  
  if (withoutId.length > 0) {
    console.log('\nWA codes missing gw_product_id:');
    console.table(withoutId);
  }
})();
