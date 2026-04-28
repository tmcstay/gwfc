const { execSync } = require('node:child_process');
const { createClient } = require('@supabase/supabase-js');
const path = require('path');
require('dotenv').config({ path: '.env.local' });

const sb = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

const waPath = path.join(
  process.env.HOME || process.env.USERPROFILE,
  'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv'
);

(async () => {
  try {
    console.log('Reading WA Codes CSV...');
    const cmd = `Import-Csv -Path '${waPath}' | ConvertTo-Json -Depth 3 -Compress`;
    const csvOutput = execSync(cmd, {
      encoding: 'utf8',
      shell: 'powershell.exe',
      maxBuffer: 100 * 1024 * 1024
    });
    const csvRows = JSON.parse(csvOutput);
    const waFromCsv = Array.isArray(csvRows) ? csvRows : [csvRows];

    console.log('Fetching WA codes from database...');
    const { data: waDb, error: waDbError } = await sb
      .from('wa_codes')
      .select('id, wa_code, gw_product_id, gw_listing')
      .order('wa_code');

    if (waDbError) throw waDbError;

    console.log('Fetching GW products...');
    const { data: gwDb, error: gwDbError } = await sb
      .from('gw_products')
      .select('id, name');

    if (gwDbError) throw gwDbError;

    // Create maps
    const waDbMap = new Map(waDb.map(w => [w.wa_code, w]));
    const gwMap = new Map(gwDb.map(gw => [gw.id, gw.name]));

    // Audit results
    const audit = {
      total_wa_codes: waFromCsv.length,
      uid_populated: 0,
      uid_null: 0,
      both_uid_and_gw_linked: 0,
      uid_populated_but_no_gw_link: [],
      uid_null_and_no_gw_link: [],
      mismatches: []
    };

    waFromCsv.forEach(csvRow => {
      const waCode = String(csvRow['WA Code'] || '').trim();
      const originalGwUid = String(csvRow['Original GW UID'] || '').trim();
      const gwListing = String(csvRow['GW Listing'] || '').trim();

      const dbRow = waDbMap.get(waCode);

      if (!dbRow) {
        console.warn(`⚠️  WA Code from CSV not in DB: ${waCode}`);
        return;
      }

      if (originalGwUid) {
        audit.uid_populated++;
        if (dbRow.gw_product_id && gwMap.has(dbRow.gw_product_id)) {
          audit.both_uid_and_gw_linked++;
        } else {
          audit.uid_populated_but_no_gw_link.push({
            wa_code: waCode,
            original_gw_uid: originalGwUid,
            gw_listing: gwListing || 'NULL',
            db_gw_product_id: dbRow.gw_product_id || 'NULL',
            db_gw_listing: dbRow.gw_listing || 'NULL',
            status: 'MISSING_GW_LINK'
          });
        }
      } else {
        audit.uid_null++;
        if (!dbRow.gw_product_id) {
          audit.uid_null_and_no_gw_link.push({
            wa_code: waCode,
            gw_listing: gwListing || 'NULL',
            db_gw_listing: dbRow.gw_listing || 'NULL',
            status: 'NO_UID_NO_GW_LINK'
          });
        }
      }
    });

    // Report
    console.log('\n========== WA CODE UID vs GW PRODUCT INTEGRITY AUDIT ==========\n');
    console.log(`Total WA Codes: ${audit.total_wa_codes}`);
    console.log(`UIDs Populated (CSV): ${audit.uid_populated}`);
    console.log(`UIDs NULL (CSV): ${audit.uid_null}`);
    console.log(`Both UID & GW Link Present: ${audit.both_uid_and_gw_linked}`);
    console.log(`\n⚠️  ISSUES FOUND:`);
    console.log(`  - UID Populated but NO GW Link: ${audit.uid_populated_but_no_gw_link.length}`);
    console.log(`  - UID NULL and NO GW Link: ${audit.uid_null_and_no_gw_link.length}`);

    if (audit.uid_populated_but_no_gw_link.length > 0) {
      console.log('\n========== UID POPULATED BUT NO GW LINK ==========\n');
      console.table(audit.uid_populated_but_no_gw_link);
    }

    if (audit.uid_null_and_no_gw_link.length > 0) {
      console.log('\n========== UID NULL AND NO GW LINK ==========\n');
      console.table(audit.uid_null_and_no_gw_link);
    }

    console.log('\n========== FULL JSON REPORT ==========\n');
    console.log(JSON.stringify(audit, null, 2));

  } catch (error) {
    console.error('Error:', error.message);
    process.exit(1);
  }
})();
