const { createClient } = require('@supabase/supabase-js');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    // Get all WA codes with their pricing info
    const { data: waCodes, error: waErr } = await supabase
      .from('wa_codes')
      .select('id, wa_code')
      .limit(5);

    if (waErr) throw waErr;

    console.log('Checking pricing sources for sample WA codes:\n');

    for (const waCode of waCodes) {
      // Check price_table
      const { data: prices } = await supabase
        .from('price_table')
        .select('id, vendor_code, price')
        .eq('wa_code_id', waCode.id);

      // Check vendor_products via wa_codes->gw_products->vendor_products
      const { data: waCodeData } = await supabase
        .from('wa_codes')
        .select('gw_product_id')
        .eq('id', waCode.id)
        .single();

      let vendorProducts = [];
      if (waCodeData?.gw_product_id) {
        const { data: vp } = await supabase
          .from('vendor_products')
          .select('vendor_code, description, sale_price_per_unit')
          .eq('gw_product_id', waCodeData.gw_product_id);
        vendorProducts = vp || [];
      }

      console.log(`${waCode.wa_code}:`);
      if (prices.length > 0) {
        console.log(`  price_table: ${prices.map(p => `${p.vendor_code} ($${p.price})`).join(', ')}`);
      }
      if (vendorProducts.length > 0) {
        console.log(`  vendor_products: ${vendorProducts.map(vp => `${vp.vendor_code} ($${vp.sale_price_per_unit}) - "${vp.description || 'NO DESC'}"`).join(', ')}`);
      }
    }

  } catch (err) {
    console.error('Error:', err.message);
  }
})();
