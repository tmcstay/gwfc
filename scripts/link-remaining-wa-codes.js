/**
 * Link the 5 unlinked WA codes to their GW products and vendor products.
 * Codes: 67004, 67102, 67104, 67106, 67107
 * All have Original GW UID in the WA CSV that maps to matching products in Products CSV.
 */
const { execSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const { createClient } = require('@supabase/supabase-js');
const path = require('path');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

const waPath = path.join(process.env.USERPROFILE, 'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv');
const prodPath = path.join(process.env.USERPROFILE, 'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-PRODUCTS--_2026-04-02_00-02-12.csv');

const TARGET_CODES = ['67004', '67102', '67104', '67106', '67107'];
const GW_VENDOR = 'Grange West Flow Control';

function uuidFromText(entity, source) {
  const hash = createHash('md5').update(`${entity}:${source}`).digest('hex');
  return `${hash.slice(0,8)}-${hash.slice(8,12)}-${hash.slice(12,16)}-${hash.slice(16,20)}-${hash.slice(20,32)}`;
}

(async () => {
  try {
    console.log('Loading CSV data...');
    const waRows = JSON.parse(execSync(`Import-Csv -Path '${waPath}' | ConvertTo-Json -Depth 3 -Compress`, { shell: 'powershell.exe', encoding: 'utf8', maxBuffer: 100*1024*1024 }));
    const prodRows = JSON.parse(execSync(`Import-Csv -Path '${prodPath}' | ConvertTo-Json -Depth 3 -Compress`, { shell: 'powershell.exe', encoding: 'utf8', maxBuffer: 100*1024*1024 }));

    const waArray = Array.isArray(waRows) ? waRows : [waRows];
    const prodArray = Array.isArray(prodRows) ? prodRows : [prodRows];

    console.log('Loading existing data from database...');

    // Load current wa_codes
    const { data: dbWaCodes } = await sb.from('wa_codes').select('id, wa_code, gw_product_id').in('wa_code', TARGET_CODES);
    const waDbMap = new Map(dbWaCodes.map(w => [w.wa_code, w]));

    // Load existing gw_products (with pagination)
    let allGwProducts = [];
    let from = 0;
    while (true) {
      const { data } = await sb.from('gw_products').select('id, name').range(from, from + 999);
      if (data.length === 0) break;
      allGwProducts = allGwProducts.concat(data);
      from += 1000;
    }
    const gwProductSet = new Set(allGwProducts.map(g => g.id));

    // Load companies for vendor lookup
    const { data: companies } = await sb.from('companies').select('id, company_name');
    const companyByName = new Map(companies.map(c => [c.company_name.toLowerCase().trim(), c.id]));

    // Load product_vendor_map for lookup
    const { data: pvmRows } = await sb.from('product_vendor_map').select('source_bubble_id, gw_product_id');
    const pvmBySourceUid = new Map(pvmRows.map(r => [r.source_bubble_id, r.gw_product_id]));

    const results = { linked: [], created: [], vendorUpserted: [], errors: [] };

    for (const code of TARGET_CODES) {
      console.log(`\nProcessing ${code}...`);

      const waRow = waArray.find(r => String(r['WA Code'] || '').trim() === code);
      if (!waRow) { results.errors.push({ code, reason: 'Not found in WA CSV' }); continue; }

      const sourceUid = String(waRow['Original GW UID'] || '').trim();
      if (!sourceUid) { results.errors.push({ code, reason: 'No Original GW UID in WA CSV' }); continue; }

      console.log(`  Source UID: ${sourceUid}`);

      // Find the GW source product row in Products CSV (where unique id === zzOrig-UID = sourceUid)
      const sourceProductRow = prodArray.find(r =>
        String(r['unique id'] || '').trim() === sourceUid &&
        String(r['VENDOR'] || '').trim() === GW_VENDOR
      );

      // Find all vendor product rows referencing this source UID
      const vendorProductRows = prodArray.filter(r =>
        String(r['zzOrig-UID'] || '').trim() === sourceUid &&
        String(r['VENDOR'] || '').trim() !== GW_VENDOR
      );

      console.log(`  Source product row found: ${!!sourceProductRow}`);
      console.log(`  Vendor rows found: ${vendorProductRows.length}`);

      // Resolve or create the GW product ID
      let gwProductId = pvmBySourceUid.get(sourceUid);

      if (!gwProductId) {
        gwProductId = uuidFromText('gw_products', sourceUid);
      }

      console.log(`  GW Product ID: ${gwProductId}`);
      console.log(`  Exists in DB: ${gwProductSet.has(gwProductId)}`);

      // Create GW product if it doesn't exist
      if (!gwProductSet.has(gwProductId)) {
        // Use GW source row description if available, otherwise fall back to WA description
        const productName = sourceProductRow
          ? String(sourceProductRow['DESCRIPTION'] || '').trim()
          : String(waRow['WA Description'] || '').trim();

        if (!productName) {
          results.errors.push({ code, reason: `No description available to create gw_product for UID ${sourceUid}` });
          continue;
        }

        const newGwProduct = {
          id: gwProductId,
          name: productName,
          description: productName,
        };

        const { error: insertErr } = await sb.from('gw_products').insert(newGwProduct);
        if (insertErr) {
          results.errors.push({ code, reason: `Failed to insert gw_product: ${insertErr.message}` });
          continue;
        }

        gwProductSet.add(gwProductId);
        results.created.push({ code, gwProductId, name: newGwProduct.name });
        console.log(`  ✓ Created gw_product: ${newGwProduct.name}`);
      }

      // Upsert product_vendor_map for the source UID
      const gwCompanyId = companyByName.get(GW_VENDOR.toLowerCase());
      if (gwCompanyId) {
        await sb.from('product_vendor_map').upsert({
          source_bubble_id: sourceUid,
          gw_product_id: gwProductId,
          vendor_name: GW_VENDOR,
          vendor_company_id: gwCompanyId,
        }, { onConflict: 'source_bubble_id' });
      }

      // Update wa_codes.gw_product_id
      const waDbRow = waDbMap.get(code);
      if (waDbRow && waDbRow.gw_product_id !== gwProductId) {
        const { error: updateErr } = await sb
          .from('wa_codes')
          .update({ gw_product_id: gwProductId })
          .eq('id', waDbRow.id);

        if (updateErr) {
          results.errors.push({ code, reason: `Failed to update wa_codes: ${updateErr.message}` });
          continue;
        }

        results.linked.push({ code, gwProductId });
        console.log(`  ✓ Linked ${code} → ${gwProductId}`);
      } else if (waDbRow && waDbRow.gw_product_id === gwProductId) {
        console.log(`  ✓ ${code} already linked to correct GW product`);
      }

      // Update gw_products.wa_code_id (reverse link)
      if (waDbRow) {
        await sb.from('gw_products').update({ wa_code_id: waDbRow.id }).eq('id', gwProductId);
      }

      // Upsert vendor products
      for (const vRow of vendorProductRows) {
        const vendorName = String(vRow['VENDOR'] || '').trim();
        const vendorCode = String(vRow['VENDOR CODE'] || '').trim() || null;
        const vendorListing = String(vRow['LISTING'] || '').trim() || null;
        const description = String(vRow['DESCRIPTION'] || '').trim() || null;

        const vendorCompanyId = companyByName.get(vendorName.toLowerCase());
        if (!vendorCompanyId) {
          console.log(`  ⚠ Unknown vendor: ${vendorName}`);
          continue;
        }

        const { error: vpErr } = await sb.from('vendor_products').upsert({
          gw_product_id: gwProductId,
          vendor_id: vendorCompanyId,
          vendor_code: vendorCode,
          listing: vendorListing,
          description: description,
        }, { onConflict: 'gw_product_id,vendor_id' });

        if (vpErr) {
          console.log(`  ⚠ Failed to upsert vendor product for ${vendorName}: ${vpErr.message}`);
        } else {
          results.vendorUpserted.push({ code, vendor: vendorName, vendorCode });
          console.log(`  ✓ Upserted vendor product: ${vendorName} (${vendorCode})`);
        }
      }
    }

    console.log('\n' + '='.repeat(80));
    console.log('RESULTS');
    console.log('='.repeat(80));
    console.log(JSON.stringify(results, null, 2));

  } catch (err) {
    console.error('Fatal error:', err.message);
    process.exit(1);
  }
})();
