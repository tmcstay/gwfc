const { execSync } = require("node:child_process");

const productsCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv";

const uid = process.argv[2];
if (!uid) {
  console.error("Usage: node scripts/debug-uid-linkage.js <uid>");
  process.exit(1);
}

const command = `Import-Csv -Path '${productsCsvPath.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
const output = execSync(command, {
  encoding: "utf8",
  stdio: ["ignore", "pipe", "pipe"],
  shell: "powershell.exe",
  maxBuffer: 100 * 1024 * 1024,
});

const parsed = JSON.parse(output);
const rows = Array.isArray(parsed) ? parsed : [parsed];

const hits = rows
  .filter((row) => {
    const rowUid = String(row["unique id"] ?? "").trim();
    const origUid = String(row["zzOrig-UID"] ?? "").trim();
    return rowUid === uid || origUid === uid;
  })
  .map((row) => ({
    uid: row["unique id"],
    vendor: row["VENDOR"],
    vendorCode: row["VENDOR CODE"],
    origUid: row["zzOrig-UID"],
    listing: row["LISTING"],
    origListing: row["zzOrig-Listing"],
    description: row["DESCRIPTION"],
  }));

console.log(JSON.stringify(hits, null, 2));
