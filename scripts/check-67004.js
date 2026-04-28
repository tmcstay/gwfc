const { execSync } = require('node:child_process');
const path = require('path');

const waPath = path.join(process.env.USERPROFILE, 'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv');
const prodPath = path.join(process.env.USERPROFILE, 'OneDrive/AWM/GWFC/GWFC/Marketplace/Supabase Transition/export_All-PRODUCTS--_2026-04-02_00-02-12.csv');

const wa = JSON.parse(execSync(`Import-Csv -Path '${waPath}' | ConvertTo-Json -Depth 3 -Compress`, { shell: 'powershell.exe', encoding: 'utf8', maxBuffer: 100*1024*1024 }));
const prod = JSON.parse(execSync(`Import-Csv -Path '${prodPath}' | ConvertTo-Json -Depth 3 -Compress`, { shell: 'powershell.exe', encoding: 'utf8', maxBuffer: 100*1024*1024 }));

const waArray = Array.isArray(wa) ? wa : [wa];
const prodArray = Array.isArray(prod) ? prod : [prod];

const wa67004 = waArray.find(r => String(r['WA Code'] || '').trim() === '67004');
console.log('--- 67004 from WA CSV ---');
console.log({
  waCode: wa67004['WA Code'],
  originalGwUid: wa67004['Original GW UID'],
  gwListing: wa67004['GW Listing'],
  uniqueId: wa67004['unique id'],
});

const uid1 = '1760406343212x222486643616421880';
const uid2 = '1760409407620x540992271224871800';

for (const uid of [uid1, uid2]) {
  const matches = prodArray.filter(r =>
    String(r['unique id'] || '').trim() === uid ||
    String(r['zzOrig-UID'] || '').trim() === uid
  );
  console.log(`\n--- Products matching UID ${uid} ---`);
  if (matches.length === 0) {
    console.log('  NOT FOUND');
  } else {
    matches.forEach(m => console.log({ uid: m['unique id'], vendor: m['VENDOR'], code: m['VENDOR CODE'], listing: m['LISTING'], zzOrig: m['zzOrig-UID'], desc: m['DESCRIPTION'] }));
  }
}

console.log('\n--- Products matching listing 501029 ---');
const byListing = prodArray.filter(r =>
  String(r['LISTING'] || '').trim() === '501029' ||
  String(r['zzOrig-Listing'] || '').trim() === '501029'
);
if (byListing.length === 0) {
  console.log('  NOT FOUND');
} else {
  byListing.forEach(m => console.log({ uid: m['unique id'], vendor: m['VENDOR'], code: m['VENDOR CODE'], listing: m['LISTING'], zzOrig: m['zzOrig-UID'], zzOrigListing: m['zzOrig-Listing'], desc: m['DESCRIPTION'] }));
}
