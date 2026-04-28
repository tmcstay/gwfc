const { execSync } = require("node:child_process");
const { config } = require("dotenv");
const { createClient } = require("@supabase/supabase-js");

config({ path: ".env.local" });

const waCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv";
const productsCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv";

const sb = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY);

function normalize(v) {
  if (v == null) return "";
  return String(v).trim();
}

function csv(path) {
  const command = `Import-Csv -Path '${path.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
  const out = execSync(command, {
    encoding: "utf8",
    shell: "powershell.exe",
    stdio: ["ignore", "pipe", "pipe"],
    maxBuffer: 100 * 1024 * 1024,
  });
  const parsed = JSON.parse(out);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function run() {
  const waRows = csv(waCsvPath);
  const productRows = csv(productsCsvPath);

  const { data: waDb } = await sb
    .from("wa_codes")
    .select("wa_code,gw_product_id")
    .ilike("wa_code", "MAT-%");

  const missing = (waDb ?? []).filter((r) => !r.gw_product_id).map((r) => r.wa_code);

  const waByCode = new Map(waRows.map((r) => [normalize(r["WA Code"]), r]));
  const productByUid = new Map(productRows.map((r) => [normalize(r["unique id"]), r]));
  const vendorsByOrigUid = new Map();

  for (const p of productRows) {
    const orig = normalize(p["zzOrig-UID"]);
    if (!orig) continue;
    const vendor = normalize(p["VENDOR"]);
    if (vendor.toLowerCase() === "grange west flow control") continue;
    const list = vendorsByOrigUid.get(orig) ?? [];
    list.push({ vendor, vendorCode: normalize(p["VENDOR CODE"]) });
    vendorsByOrigUid.set(orig, list);
  }

  const { data: pvm } = await sb.from("product_vendor_map").select("source_bubble_id,gw_product_id");
  const pvmSet = new Set((pvm ?? []).map((r) => normalize(r.source_bubble_id)));

  const report = missing.map((code) => {
    const row = waByCode.get(code);
    const origUid = normalize(row?.["Original GW UID"]);
    const gwListing = normalize(row?.["GW Listing"]);
    const inProductsUnique = productByUid.has(origUid);
    const inPvm = pvmSet.has(origUid);
    const vendors = vendorsByOrigUid.get(origUid) ?? [];

    return {
      waCode: code,
      originalGwUid: origUid,
      gwListing,
      hasGwSourceProductRowInCsv: inProductsUnique,
      hasPvmMapping: inPvm,
      vendorRowsReferencingUid: vendors.length,
      sampleVendors: vendors.slice(0, 3),
    };
  });

  console.log(JSON.stringify(report, null, 2));
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
