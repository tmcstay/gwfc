/**
 * Populate vendor_products.description from Products CSV
 * 
 * For each vendor product in the database, find the matching row in the CSV
 * and update the description field.
 */

const { execSync } = require('child_process');
const { createClient } = require('@supabase/supabase-js');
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

    // Build a map: (vendor_code, vendor_name, listing) -> description
    // For vendor products: zzOrig-UID + listing -> description
    const descByVendorKey = new Map();
    
    for (const row of products) {
      const vendor = String(row['VENDOR'] || '').trim();
      const vendorCode = String(row['VENDOR CODE'] || '').trim() || null;
      const listing = String(row['LISTING'] || '').trim() || null;
      const description = String(row['DESCRIPTION'] || '').trim() || null;

      if (description && vendor && vendorCode && listing) {
        const key = `${vendor}|${vendorCode}|${listing}`;
        descByVendorKey.set(key, description);
      }
    }

    console.log(`Built mapping for ${descByVendorKey.size} vendor products\n`);

    // Get all vendor products from DB
    console.log('Fetching vendor_products from database...');
    const { data: vendorProducts, error: vpErr } = await supabase
      .from('vendor_products')
      .select('id, gw_product_id, vendor_id, vendor_code, listing, description, companies(company_name)');

    if (vpErr) throw new Error(`Failed to load vendor_products: ${vpErr.message}`);
    console.log(`  Found ${vendorProducts.length} vendor products\n`);

    // Update descriptions
    let updated = 0;
    let skipped = 0;

    for (const vp of vendorProducts) {
      const vendorName = vp.companies?.company_name || 'Unknown';
      const vendorCode = vp.vendor_code || '';
      const listing = vp.listing?.toString() || '';
      const key = `${vendorName}|${vendorCode}|${listing}`;

      const csvDescription = descByVendorKey.get(key);

      if (!csvDescription) {
        skipped++;
        continue;
      }

      if (vp.description === csvDescription) {
        // Already correct
        skipped++;
        continue;
      }

      // Update
      const { error: updateErr } = await supabase
        .from('vendor_products')
        .update({ description: csvDescription })
        .eq('id', vp.id);

      if (updateErr) {
        console.log(`  ✗ Failed to update ${vp.id}: ${updateErr.message}`);
      } else {
        updated++;
        console.log(`  ✓ Updated ${vendorName} (${vendorCode}) listing ${listing}`);
      }
    }

    console.log('\n' + '='.repeat(80));
    console.log('RESULTS');
    console.log('='.repeat(80));
    console.log(`Updated: ${updated}\nSkipped/Already correct: ${skipped}`);

  } catch (err) {
    console.error('Fatal error:', err.message);
    process.exit(1);
  }
})();
