const { execSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const { createClient } = require('@supabase/supabase-js');
const path = require('path');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

function uuidFromText(entity, source) {
  const text = `${entity}:${source}`;
  const hash = createHash('md5').update(text).digest('hex');
  return (
    hash.slice(0, 8) +
    '-' +
    hash.slice(8, 12) +
    '-' +
    hash.slice(12, 16) +
    '-' +
    hash.slice(16, 20) +
    '-' +
    hash.slice(20, 32)
  );
}

const waPath = path.join(
  process.env.HOME || process.env.USERPROFILE,
  'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv'
);

const productsPath = path.join(
  process.env.HOME || process.env.USERPROFILE,
  'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-PRODUCTS--_2026-04-02_00-02-12.csv'
);

(async () => {
  try {
    console.log('='.repeat(80));
    console.log('DETAILED DIAGNOSIS: MAT-00102 ORPHANED RECORD');
    console.log('='.repeat(80));

    // 1. Get MAT-00102 from database
    console.log('\n[STEP 1] Checking wa_codes table for MAT-00102...\n');
    const { data: waRecord, error: waErr } = await sb
      .from('wa_codes')
      .select('*')
      .eq('wa_code', 'MAT-00102')
      .single();

    if (waErr) throw waErr;

    console.log('WA Code Record in Database:');
    console.log(JSON.stringify(waRecord, null, 2));

    const orphanedGwProductId = waRecord.gw_product_id;
    console.log(`\n⚠️  This wa_code is trying to link to gw_product_id: ${orphanedGwProductId}`);

    // 2. Check if this gw_product_id exists in gw_products table
    console.log('\n[STEP 2] Checking if that gw_product_id exists in gw_products table...\n');
    const { data: gwRecord, error: gwErr } = await sb
      .from('gw_products')
      .select('*')
      .eq('id', orphanedGwProductId)
      .maybeSingle();

    if (gwRecord) {
      console.log('✓ GW Product FOUND:');
      console.log(JSON.stringify(gwRecord, null, 2));
    } else {
      console.log('✗ GW Product NOT FOUND - THIS IS THE ORPHAN');
      console.log(`  The UUID ${orphanedGwProductId} does not exist in gw_products table`);
    }

    // 3. Now check the source data - read CSV
    console.log(
      '\n[STEP 3] Reading CSV files to find the source data for MAT-00102...\n'
    );
    const waCmd = `Import-Csv -Path '${waPath}' | Where-Object { $_.'WA Code' -eq 'MAT-00102' } | ConvertTo-Json`;
    const waRawOutput = execSync(waCmd, {
      encoding: 'utf8',
      shell: 'powershell.exe',
      maxBuffer: 100 * 1024 * 1024
    });
    const waRow = JSON.parse(waRawOutput);

    console.log('MAT-00102 in WA Codes CSV:');
    console.log(JSON.stringify(waRow, null, 2));

    const sourceUid = String(waRow['Original GW UID'] || '').trim();
    const sourceListing = String(waRow['GW Listing'] || '').trim();

    console.log(`\nSource UID from CSV: ${sourceUid}`);
    console.log(`Source Listing from CSV: ${sourceListing}`);

    // 4. Find that UID in the Products CSV
    console.log('\n[STEP 4] Looking up that UID in Products CSV...\n');
    const prodCmd = `Import-Csv -Path '${productsPath}' | Where-Object { $_.'unique id' -eq '${sourceUid}' -or $_.'zzOrig-UID' -eq '${sourceUid}' } | ConvertTo-Json`;
    const prodRawOutput = execSync(prodCmd, {
      encoding: 'utf8',
      shell: 'powershell.exe',
      maxBuffer: 100 * 1024 * 1024
    });

    let productRows = [];
    try {
      const parsed = JSON.parse(prodRawOutput);
      productRows = Array.isArray(parsed) ? parsed : [parsed];
      productRows = productRows.filter(r => r && r['unique id']);
    } catch {
      console.log('No products found with that UID');
    }

    if (productRows.length > 0) {
      console.log(`Found ${productRows.length} product row(s) with UID ${sourceUid}:`);
      productRows.forEach((row, idx) => {
        console.log(`\n  [Product ${idx + 1}]`);
        console.log(`    unique id: ${row['unique id']}`);
        console.log(`    VENDOR: ${row['VENDOR']}`);
        console.log(`    VENDOR CODE: ${row['VENDOR CODE']}`);
        console.log(`    LISTING: ${row['LISTING']}`);
        console.log(`    zzOrig-UID: ${row['zzOrig-UID']}`);
        console.log(`    zzOrig-Listing: ${row['zzOrig-Listing']}`);
        console.log(`    DESCRIPTION: ${row['DESCRIPTION']}`);
      });
    } else {
      console.log('✗ No products found with that UID in the Products CSV');
    }

    // 5. Check product_vendor_map for this UID
    console.log(
      '\n[STEP 5] Checking product_vendor_map for the source UID...\n'
    );
    const { data: pvmRecords, error: pvmErr } = await sb
      .from('product_vendor_map')
      .select('*')
      .eq('source_bubble_id', sourceUid);

    if (pvmErr) throw pvmErr;

    if (pvmRecords.length > 0) {
      console.log(`Found ${pvmRecords.length} product_vendor_map row(s):`);
      console.log(JSON.stringify(pvmRecords, null, 2));
      console.log(`\n✓ This maps to gw_product_id: ${pvmRecords[0].gw_product_id}`);

      // Check if that gw_product_id exists
      const { data: actualGwRecord } = await sb
        .from('gw_products')
        .select('id, name')
        .eq('id', pvmRecords[0].gw_product_id)
        .single();

      if (actualGwRecord) {
        console.log(`✓ And that gw_product_id DOES exist: ${actualGwRecord.name}`);
      } else {
        console.log(`✗ But that gw_product_id ALSO doesn't exist in gw_products!`);
      }
    } else {
      console.log('✗ No product_vendor_map entries found for this UID');
    }

    // 6. Calculate what the deterministic UUID should be
    console.log(
      '\n[STEP 6] Calculating what the deterministic UUID should be...\n'
    );
    const expectedUuid = uuidFromText('gw_products', sourceUid);
    console.log(`Expected deterministic UUID: ${expectedUuid}`);
    console.log(`Actual orphaned UUID in wa_codes: ${orphanedGwProductId}`);
    console.log(`Match? ${expectedUuid === orphanedGwProductId ? '✓ YES' : '✗ NO'}`);

    // Check if that expected UUID exists
    const { data: expectedGwRecord } = await sb
      .from('gw_products')
      .select('id, name')
      .eq('id', expectedUuid)
      .maybeSingle();

    if (expectedGwRecord) {
      console.log(`✓ The expected UUID DOES exist in gw_products: ${expectedGwRecord.name}`);
    } else {
      console.log(`✗ The expected UUID does NOT exist in gw_products either`);
    }

    // 7. Summary
    console.log('\n' + '='.repeat(80));
    console.log('SUMMARY');
    console.log('='.repeat(80) + '\n');

    const analysis = {
      wa_code: 'MAT-00102',
      source_uid_in_csv: sourceUid,
      source_uid_found_in_products_csv: productRows.length > 0,
      source_uid_in_product_vendor_map: pvmRecords.length > 0,
      orphaned_gw_product_id: orphanedGwProductId,
      orphaned_id_exists_in_db: !!gwRecord,
      expected_deterministic_uuid: expectedUuid,
      expected_uuid_exists_in_db: !!expectedGwRecord,
      product_vendor_map_target_gw_id: pvmRecords.length > 0 ? pvmRecords[0].gw_product_id : 'NONE',
      product_vendor_map_target_exists:
        pvmRecords.length > 0 ? await (async () => {
          const { data: check } = await sb
            .from('gw_products')
            .select('id')
            .eq('id', pvmRecords[0].gw_product_id)
            .maybeSingle();
          return !!check;
        })() : false
    };

    console.log(JSON.stringify(analysis, null, 2));

    console.log('\n' + '='.repeat(80));
    console.log('ROOT CAUSE ANALYSIS');
    console.log('='.repeat(80) + '\n');

    if (!gwRecord && !expectedGwRecord) {
      console.log(
        '❌ PROBLEM: Neither the orphaned UUID nor the expected deterministic UUID exist in gw_products'
      );
      console.log(
        '   The reconciliation script set wa_codes.gw_product_id to a UUID that was never created'
      );
      console.log(`   - Source UID: ${sourceUid}`);
      console.log(`   - Set to UUID: ${orphanedGwProductId}`);
      console.log(`   - Should have been: ${expectedUuid}`);
      console.log('\n🔧 FIX: Create the missing gw_products records, OR clear the orphaned gw_product_id references');
    }

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
