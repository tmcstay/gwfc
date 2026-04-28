const { execSync } = require('node:child_process');
const path = require('path');

const waPath = path.join(
  process.env.HOME || process.env.USERPROFILE,
  'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv'
);

const productsPath = path.join(
  process.env.HOME || process.env.USERPROFILE,
  'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-PRODUCTS--_2026-04-02_00-02-12.csv'
);

try {
  console.log('Reading WA Codes CSV...');
  const waCmd = `Import-Csv -Path '${waPath}' | ConvertTo-Json -Depth 3 -Compress`;
  const waOutput = execSync(waCmd, {
    encoding: 'utf8',
    shell: 'powershell.exe',
    maxBuffer: 100 * 1024 * 1024
  });
  const waRows = JSON.parse(waOutput);
  const waArray = Array.isArray(waRows) ? waRows : [waRows];

  console.log('Reading Products CSV...');
  const prodCmd = `Import-Csv -Path '${productsPath}' | ConvertTo-Json -Depth 3 -Compress`;
  const prodOutput = execSync(prodCmd, {
    encoding: 'utf8',
    shell: 'powershell.exe',
    maxBuffer: 100 * 1024 * 1024
  });
  const prodRows = JSON.parse(prodOutput);
  const prodArray = Array.isArray(prodRows) ? prodRows : [prodRows];

  // Extract UIDs
  const waUids = waArray
    .map(row => ({
      wa_code: String(row['WA Code'] || '').trim(),
      original_gw_uid: String(row['Original GW UID'] || '').trim(),
      gw_listing: String(row['GW Listing'] || '').trim()
    }))
    .filter(row => row.original_gw_uid);

  const productUniqueIds = new Set(
    prodArray
      .map(row => String(row['unique id'] || '').trim())
      .filter(Boolean)
  );

  const productZzOrigUids = new Set(
    prodArray
      .map(row => String(row['zzOrig-UID'] || '').trim())
      .filter(Boolean)
  );

  // Compare
  const report = {
    total_wa_codes: waArray.length,
    total_unique_original_gw_uids: new Set(waUids.map(w => w.original_gw_uid)).size,
    total_product_unique_ids: productUniqueIds.size,
    total_product_zzorig_uids: productZzOrigUids.size,
    wa_uids_found_as_product_unique_id: 0,
    wa_uids_found_as_product_zzorig_uid: 0,
    wa_uids_missing_from_products: [],
    found_as_unique_id: [],
    found_as_zzorig_uid: [],
    missing_analysis: {}
  };

  waUids.forEach(wa => {
    const uid = wa.original_gw_uid;
    const foundAsUniqueId = productUniqueIds.has(uid);
    const foundAsZzOrigUid = productZzOrigUids.has(uid);

    if (foundAsUniqueId) {
      report.wa_uids_found_as_product_unique_id++;
      report.found_as_unique_id.push({
        wa_code: wa.wa_code,
        original_gw_uid: uid,
        gw_listing: wa.gw_listing,
        found_in: 'Products.unique id'
      });
    } else if (foundAsZzOrigUid) {
      report.wa_uids_found_as_product_zzorig_uid++;
      report.found_as_zzorig_uid.push({
        wa_code: wa.wa_code,
        original_gw_uid: uid,
        gw_listing: wa.gw_listing,
        found_in: 'Products.zzOrig-UID'
      });
    } else {
      report.wa_uids_missing_from_products.push({
        wa_code: wa.wa_code,
        original_gw_uid: uid,
        gw_listing: wa.gw_listing,
        status: 'NOT_FOUND_IN_PRODUCTS_CSV'
      });
    }
  });

  report.missing_analysis = {
    total_missing: report.wa_uids_missing_from_products.length,
    percentage_missing: (
      (report.wa_uids_missing_from_products.length / waUids.length) * 100
    ).toFixed(2) + '%'
  };

  console.log('\n========== WA UID vs PRODUCTS DATA VALIDATION ==========\n');
  console.log(`Total WA Codes: ${report.total_wa_codes}`);
  console.log(`Unique WA "Original GW UID" values: ${report.total_unique_original_gw_uids}`);
  console.log(`Total Product "unique id" values: ${report.total_product_unique_ids}`);
  console.log(`Total Product "zzOrig-UID" values: ${report.total_product_zzorig_uids}`);

  console.log('\n========== MATCHING RESULTS ==========\n');
  console.log(
    `✓ WA UIDs found in Products.unique id: ${report.wa_uids_found_as_product_unique_id}`
  );
  console.log(
    `✓ WA UIDs found in Products.zzOrig-UID: ${report.wa_uids_found_as_product_zzorig_uid}`
  );
  console.log(
    `✗ WA UIDs NOT found in Products CSV: ${report.wa_uids_missing_from_products.length} (${report.missing_analysis.percentage_missing})`
  );

  if (report.wa_uids_missing_from_products.length > 0) {
    console.log('\n========== MISSING FROM PRODUCTS CSV ==========\n');
    console.table(report.wa_uids_missing_from_products);
  }

  console.log('\n========== SAMPLE: FOUND AS UNIQUE ID ==========\n');
  console.table(report.found_as_unique_id.slice(0, 10));

  console.log('\n========== SAMPLE: FOUND AS ZZORIG-UID ==========\n');
  console.table(report.found_as_zzorig_uid.slice(0, 10));

  console.log('\n========== FULL JSON REPORT ==========\n');
  console.log(JSON.stringify(report, null, 2));

} catch (error) {
  console.error('Error:', error.message);
  process.exit(1);
}
