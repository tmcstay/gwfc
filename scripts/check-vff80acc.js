const { createClient } = require('@supabase/supabase-js');
const { execSync } = require('child_process');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

(async () => {
  try {
    // Get VFF80ACC from database
    const { data: dbData, error: dbErr } = await supabase
      .from('vendor_products')
      .select('id, vendor_code, description, listing, companies(company_name)')
      .eq('vendor_code', 'VFF80ACC');

    console.log('VFF80ACC in database:');
    console.log(JSON.stringify(dbData, null, 2));

    // Get from CSV
    const csvPath = `C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv`;
    const csvOutput = execSync(`powershell -Command "Import-Csv '${csvPath}' | Where-Object { $_.'VENDOR CODE' -eq 'VFF80ACC' } | ConvertTo-Json"`, { encoding: 'utf-8', maxBuffer: 10*1024*1024 });
    const csvData = JSON.parse(csvOutput);

    console.log('\nVFF80ACC in CSV:');
    if (Array.isArray(csvData)) {
      csvData.forEach((row, i) => {
        console.log(`\nRow ${i}:`);
        console.log(`  VENDOR: ${row.VENDOR}`);
        console.log(`  VENDOR CODE: ${row['VENDOR CODE']}`);
        console.log(`  LISTING: ${row.LISTING}`);
        console.log(`  DESCRIPTION: ${row.DESCRIPTION}`);
      });
    } else {
      console.log(`  VENDOR: ${csvData.VENDOR}`);
      console.log(`  VENDOR CODE: ${csvData['VENDOR CODE']}`);
      console.log(`  LISTING: ${csvData.LISTING}`);
      console.log(`  DESCRIPTION: ${csvData.DESCRIPTION}`);
    }
  } catch (err) {
    console.error('Error:', err.message);
  }
})();
