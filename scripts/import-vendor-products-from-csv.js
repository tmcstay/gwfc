/**
 * Import vendor products from the Bubble products CSV export into vendor_products.
 *
 * Linkage logic (as per Bubble data model):
 *   - GW products:     zzOrig-UID === their own unique id  (they ARE the originals)
 *   - Vendor products: zzOrig-UID === the GW product's unique id  (they map back to GW)
 *   - WA codes:        Original GW UID === the GW product's unique id
 *
 * So: vendor_products.gw_product_id is resolved by matching
 *     zzOrig-UID  →  product_vendor_map.source_bubble_id  →  gw_product_id
 */

const { execSync } = require("node:child_process");
const { config } = require("dotenv");
const { createClient } = require("@supabase/supabase-js");

config({ path: ".env.local" });

const csvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv";

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!url || !serviceKey) {
  throw new Error("Missing NEXT_PUBLIC_SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY in .env.local");
}

function normalize(value) {
  if (value == null) return "";
  return String(value).trim();
}

function parsePrice(value) {
  const v = normalize(value).replace(/[^0-9.]/g, "");
  if (!v) return null;
  const n = parseFloat(v);
  return isNaN(n) ? null : n;
}

function parseIntSafe(value) {
  const v = normalize(value);
  if (!/^\d+$/.test(v)) return null;
  return parseInt(v, 10);
}

function getCsvRows() {
  const command = `Import-Csv -Path '${csvPath.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
  const output = execSync(command, {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    shell: "powershell.exe",
    maxBuffer: 100 * 1024 * 1024, // 100 MB
  });
  if (!output.trim()) return [];
  const parsed = JSON.parse(output);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function run() {
  const supabase = createClient(url, serviceKey);
  const rows = getCsvRows();

  // -------------------------------------------------------
  // 1. Load companies lookup: name → id
  // -------------------------------------------------------
  const { data: companies, error: coErr } = await supabase
    .from("companies")
    .select("id, company_name");
  if (coErr) throw new Error(`Failed to load companies: ${coErr.message}`);

  const companyByName = new Map();
  for (const co of companies) {
    companyByName.set(co.company_name.trim().toLowerCase(), co.id);
  }

  // -------------------------------------------------------
  // 2. Load product_vendor_map: source_bubble_id → gw_product_id
  //    source_bubble_id is the GW product's Bubble unique id
  // -------------------------------------------------------
  const { data: pvm, error: pvmErr } = await supabase
    .from("product_vendor_map")
    .select("source_bubble_id, gw_product_id");
  if (pvmErr) throw new Error(`Failed to load product_vendor_map: ${pvmErr.message}`);

  const gwProductIdByBubbleId = new Map();
  for (const row of pvm) {
    if (row.source_bubble_id) {
      gwProductIdByBubbleId.set(row.source_bubble_id.trim(), row.gw_product_id);
    }
  }

  console.log(`Loaded ${companies.length} companies, ${pvm.length} GW product mappings`);

  // -------------------------------------------------------
  // 3. Filter to non-GW vendor rows that have zzOrig-UID set
  //    (zzOrig-UID points to the GW product this vendor sells)
  // -------------------------------------------------------
  const GW_VENDOR_NAME = "grange west flow control";

  const vendorRows = rows.filter((r) => {
    const vendor = normalize(r["VENDOR"]).toLowerCase();
    const origUid = normalize(r["zzOrig-UID"]);
    return vendor !== GW_VENDOR_NAME && origUid !== "";
  });

  console.log(`CSV total rows: ${rows.length}, non-GW vendor rows with zzOrig-UID: ${vendorRows.length}`);

  // -------------------------------------------------------
  // 4. Build upsert payloads
  // -------------------------------------------------------
  let upserted = 0;
  let skipped = 0;
  const skipReasons = {};

  for (const row of vendorRows) {
    const vendorName = normalize(row["VENDOR"]);
    const origUid = normalize(row["zzOrig-UID"]);
    const vendorCode = normalize(row["VENDOR CODE"]) || null;
    const listing = parseIntSafe(row["LISTING"]);
    const salePrice = parsePrice(row["SALE PRICE / UNIT"]);
    const saleQty = parseIntSafe(row["SALE QTY"]);
    const moq = parseIntSafe(row["MOQ"]);
    const hideVendor = normalize(row["HIDE VENDOR"]).toLowerCase() === "yes";
    const clearance = normalize(row["zzClearance"]).toLowerCase() === "yes";
    const country = normalize(row["COUNTRY OF ORIGIN"]) || null;
    const comments = normalize(row["COMMENTS"]) || null;

    // Resolve vendor company id
    const vendorId = companyByName.get(vendorName.toLowerCase());
    if (!vendorId) {
      const reason = `Unknown vendor: ${vendorName}`;
      skipReasons[reason] = (skipReasons[reason] || 0) + 1;
      skipped++;
      continue;
    }

    // Resolve GW product id via zzOrig-UID
    const gwProductId = gwProductIdByBubbleId.get(origUid);
    if (!gwProductId) {
      const reason = `No GW product for zzOrig-UID: ${origUid}`;
      skipReasons[reason] = (skipReasons[reason] || 0) + 1;
      skipped++;
      continue;
    }

    const { error } = await supabase
      .from("vendor_products")
      .upsert(
        {
          gw_product_id: gwProductId,
          vendor_id: vendorId,
          vendor_code: vendorCode,
          listing: listing,
          sale_price_per_unit: salePrice,
          sale_qty: saleQty,
          moq: moq,
          hide_vendor: hideVendor,
          clearance: clearance,
          country_of_origin: country,
          comments: comments,
          updated_at: new Date().toISOString(),
        },
        { onConflict: "vendor_id,gw_product_id" }
      );

    if (error) {
      console.error(`Upsert error for vendor=${vendorName}, origUid=${origUid}:`, error.message);
      skipped++;
    } else {
      upserted++;
    }
  }

  console.log("\n=== Import complete ===");
  console.log(JSON.stringify({ csvRows: rows.length, vendorRowsProcessed: vendorRows.length, upserted, skipped }));

  if (Object.keys(skipReasons).length > 0) {
    console.log("\nSkip reasons:");
    for (const [reason, count] of Object.entries(skipReasons)) {
      console.log(`  ${count}x ${reason}`);
    }
  }
}

run().catch((err) => {
  console.error("Fatal:", err);
  process.exit(1);
});
