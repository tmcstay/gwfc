const { execSync } = require("node:child_process");

const waCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv";
const productsCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv";

function normalize(v) {
  if (v == null) return "";
  return String(v).trim();
}

function csv(path) {
  const cmd = `Import-Csv -Path '${path.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
  const out = execSync(cmd, { encoding: "utf8", shell: "powershell.exe", maxBuffer: 100 * 1024 * 1024 });
  const p = JSON.parse(out);
  return Array.isArray(p) ? p : [p];
}

const waRows = csv(waCsvPath);
const pRows = csv(productsCsvPath);

const wa = waRows.find((r) => normalize(r["WA Code"]) === "MAT-00850");
console.log("WA MAT-00850:", JSON.stringify(wa, null, 2));

const listing = normalize(wa?.["GW Listing"]);
const origUid = normalize(wa?.["Original GW UID"]);
const waDesc = normalize(wa?.["WA Description"]);

const byListing = pRows.filter((r) => normalize(r["LISTING"]) === listing || normalize(r["zzOrig-Listing"]) === listing);
const byOrigUid = pRows.filter((r) => normalize(r["unique id"]) === origUid || normalize(r["zzOrig-UID"]) === origUid);
const byDesc = pRows.filter((r) => normalize(r["DESCRIPTION"]).toLowerCase() === waDesc.toLowerCase());

function short(rows) {
  return rows.slice(0, 10).map((r) => ({
    uid: normalize(r["unique id"]),
    vendor: normalize(r["VENDOR"]),
    listing: normalize(r["LISTING"]),
    origUid: normalize(r["zzOrig-UID"]),
    origListing: normalize(r["zzOrig-Listing"]),
    vendorCode: normalize(r["VENDOR CODE"]),
    description: normalize(r["DESCRIPTION"]),
  }));
}

console.log("By listing:", JSON.stringify(short(byListing), null, 2));
console.log("By orig uid:", JSON.stringify(short(byOrigUid), null, 2));
console.log("By exact description:", JSON.stringify(short(byDesc), null, 2));
