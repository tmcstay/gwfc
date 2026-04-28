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

const unlinkedWaCodes = ['63785', '67004', '67102', '67104', '67106', '67107'];

try {
  console.log('Reading CSV files...\n');
  
  const waCmd = `Import-Csv -Path '${waPath}' | ConvertTo-Json -Depth 3 -Compress`;
  const waOutput = execSync(waCmd, {
    encoding: 'utf8',
    shell: 'powershell.exe',
    maxBuffer: 100 * 1024 * 1024
  });
  const waRows = JSON.parse(waOutput);
  const waArray = Array.isArray(waRows) ? waRows : [waRows];

  const prodCmd = `Import-Csv -Path '${productsPath}' | ConvertTo-Json -Depth 3 -Compress`;
  const prodOutput = execSync(prodCmd, {
    encoding: 'utf8',
    shell: 'powershell.exe',
    maxBuffer: 100 * 1024 * 1024
  });
  const prodRows = JSON.parse(prodOutput);
  const prodArray = Array.isArray(prodRows) ? prodRows : [prodRows];

  console.log('='.repeat(100));
  console.log('UNLINKED WA CODES ANALYSIS');
  console.log('='.repeat(100) + '\n');

  const report = [];

  unlinkedWaCodes.forEach(code => {
    const waRow = waArray.find(w => String(w['WA Code'] || '').trim() === code);

    if (!waRow) {
      console.log(`❌ ${code}: NOT FOUND in WA CSV`);
      return;
    }

    const sourceUid = String(waRow['Original GW UID'] || '').trim();
    const gwListing = String(waRow['GW Listing'] || '').trim();
    const waDesc = String(waRow['WA Description'] || '').trim();

    const matchingProducts = prodArray.filter(
      p =>
        String(p['unique id'] || '').trim() === sourceUid ||
        String(p['zzOrig-UID'] || '').trim() === sourceUid
    );

    report.push({
      wa_code: code,
      original_gw_uid: sourceUid || 'NULL',
      gw_listing: gwListing || 'NULL',
      wa_description: waDesc,
      products_found: matchingProducts.length,
      product_vendors: matchingProducts.map(p => p['VENDOR']).join('; ')
    });

    console.log(`✓ ${code}:`);
    console.log(`  Original GW UID: ${sourceUid || 'NULL'}`);
    console.log(`  GW Listing: ${gwListing || 'NULL'}`);
    console.log(`  Description: ${waDesc}`);
    console.log(`  Products in CSV: ${matchingProducts.length}`);
    if (matchingProducts.length > 0) {
      matchingProducts.forEach((p, i) => {
        console.log(`    [${i + 1}] ${p['VENDOR']} (${p['VENDOR CODE']})`);
      });
    }
    console.log();
  });

  console.log('='.repeat(100));
  console.log('SUMMARY TABLE');
  console.log('='.repeat(100) + '\n');
  console.table(report);

} catch (error) {
  console.error('Error:', error.message);
  process.exit(1);
}
