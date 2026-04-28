const { createClient } = require('@supabase/supabase-js');
const { execSync } = require('child_process');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

const PRODUCTS_CSV = `C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv`;

(async () => {
  try {
    console.log('Loading Products CSV...');
    const csvData = execSync(`powershell -Command "Import-Csv '${PRODUCTS_CSV}' | ConvertTo-Json"`, {
      encoding: 'utf-8',
      maxBuffer: 10 * 1024 * 1024
    });
    const products = JSON.parse(csvData);
    console.log(`  Loaded ${products.length} product rows from CSV`);

    // Build a map: vendor_code -> description
    const descByVendorCode = new Map();
    
    for (const row of products) {
      const vendorCode = String(row['VENDOR CODE'] || '').trim();
      const description = String(row['DESCRIPTION'] || '').trim();

      if (description && vendorCode) {
        // For each vendor code, store the first (most common) description found
        if (!descByVendorCode.has(vendorCode)) {
          descByVendorCode.set(vendorCode, description);
        }
      }
    }

    console.log(`Built mapping for ${descByVendorCode.size} unique vendor codes\n`);

    // Get all price_table rows with NULL vendor_code (can't improve these)
    console.log('Fetching price_table entries...');
    const { data: priceRows, error: priceErr } = await supabase
      .from('price_table')
      .select('id, vendor_code, wa_code_id, vendor_id, companies(company_name)');

    if (priceErr) throw new Error(`Failed to load price_table: ${priceErr.message}`);
    console.log(`  Found ${priceRows.length} price_table entries\n`);

    // For each price_table row, look up description from vendor_products
    let updated = 0;
    let skipped = 0;

    for (const priceRow of priceRows) {
      const vendorCode = priceRow.vendor_code;
      
      if (!vendorCode) {
        skipped++;
        continue;
      }

      // Find matching vendor_products entry
      const { data: vpData } = await supabase
        .from('vendor_products')
        .select('description')
        .eq('vendor_id', priceRow.vendor_id)
        .eq('vendor_code', vendorCode)
        .maybeSingle();

      let description = vpData?.description;
      
      // If not found in vendor_products, try CSV
      if (!description) {
        description = descByVendorCode.get(vendorCode);
      }

      if (!description) {
        skipped++;
        continue;
      }

      console.log(`  ✓ ${priceRow.companies?.company_name} (${vendorCode}): "${description}"`);
      updated++;
    }

    console.log('\n' + '='.repeat(80));
    console.log('INFO: price_table does not have a description column');
    console.log('The catalog function should look up descriptions from vendor_products');
    console.log('using the vendor_code and vendor_id as keys.');
    console.log('='.repeat(80));
    console.log(`\nReview showing: ${updated} entries with descriptions available, ${skipped} without`);

  } catch (err) {
    console.error('Fatal error:', err.message);
    process.exit(1);
  }
})();
