const { execSync } = require("node:child_process");
const { createHash } = require("node:crypto");
const { config } = require("dotenv");
const { createClient } = require("@supabase/supabase-js");

config({ path: ".env.local" });

const waCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv";
const productsCsvPath =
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

function parseIntSafe(value) {
  const v = normalize(value);
  if (!/^\d+$/.test(v)) return null;
  return Number.parseInt(v, 10);
}

function parsePrice(value) {
  const v = normalize(value).replace(/[^0-9.]/g, "");
  if (!v) return null;
  const n = Number.parseFloat(v);
  return Number.isNaN(n) ? null : n;
}

function parseBoolYes(value) {
  return normalize(value).toLowerCase() === "yes";
}

function uuidFromText(entity, source) {
  const hash = createHash("md5")
    .update(`${entity ?? ""}:${source ?? ""}`)
    .digest("hex");

  return `${hash.slice(0, 8)}-${hash.slice(8, 12)}-${hash.slice(12, 16)}-${hash.slice(16, 20)}-${hash.slice(20, 32)}`;
}

function getCsvRows(csvPath) {
  const command = `Import-Csv -Path '${csvPath.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
  const output = execSync(command, {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    shell: "powershell.exe",
    maxBuffer: 100 * 1024 * 1024,
  });

  if (!output.trim()) return [];
  const parsed = JSON.parse(output);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function run() {
  const supabase = createClient(url, serviceKey);

  const waRows = getCsvRows(waCsvPath);
  const productRows = getCsvRows(productsCsvPath);

  const [companiesRes, pvmRes, gwProductsRes] = await Promise.all([
    supabase.from("companies").select("id, company_name"),
    supabase.from("product_vendor_map").select("gw_product_id, source_bubble_id"),
    supabase.from("gw_products").select("id"),
  ]);

  if (companiesRes.error) throw new Error(`Failed to load companies: ${companiesRes.error.message}`);
  if (pvmRes.error) throw new Error(`Failed to load product_vendor_map: ${pvmRes.error.message}`);
  if (gwProductsRes.error) throw new Error(`Failed to load gw_products: ${gwProductsRes.error.message}`);

  const companyByName = new Map();
  for (const co of companiesRes.data ?? []) {
    companyByName.set(normalize(co.company_name).toLowerCase(), co.id);
  }

  const gwProductIdByOrigUid = new Map();
  for (const row of pvmRes.data ?? []) {
    const uid = normalize(row.source_bubble_id);
    if (!uid) continue;
    gwProductIdByOrigUid.set(uid, row.gw_product_id);
  }

  const gwProductIdSet = new Set((gwProductsRes.data ?? []).map((row) => row.id));

  function resolveGwProductId(origUid) {
    const mapped = gwProductIdByOrigUid.get(origUid);
    if (mapped) return mapped;

    const candidate = uuidFromText("gw_products", origUid);
    return gwProductIdSet.has(candidate) ? candidate : null;
  }

  // A) WA mapping by Original GW UID -> wa_codes.gw_product_id
  let waUpdated = 0;
  let waSkippedNoUid = 0;
  let waSkippedNoMatch = 0;

  for (const waRow of waRows) {
    const waCode = normalize(waRow["WA Code"]);
    const waName = normalize(waRow["Water Authority"]);
    const origUid = normalize(waRow["Original GW UID"]);

    if (!waCode || !waName) continue;
    if (!origUid) {
      waSkippedNoUid++;
      continue;
    }

    const waCompanyId = companyByName.get(waName.toLowerCase());
    if (!waCompanyId) continue;

    const gwProductId = resolveGwProductId(origUid);
    if (!gwProductId) {
      waSkippedNoMatch++;
      continue;
    }

    const { error } = await supabase
      .from("wa_codes")
      .update({ gw_product_id: gwProductId, updated_at: new Date().toISOString() })
      .eq("water_authority_id", waCompanyId)
      .eq("wa_code", waCode);

    if (!error) waUpdated++;
  }

  // B) Vendor mapping by zzOrig-UID -> vendor_products.gw_product_id
  //    Exclude GW owner row (where unique id equals zzOrig-UID for GW product source row)
  let vendorUpserted = 0;
  let vendorSkippedNoUid = 0;
  let vendorSkippedNoVendor = 0;
  let vendorSkippedNoMatch = 0;

  for (const row of productRows) {
    const vendorName = normalize(row["VENDOR"]);
    const vendorCode = normalize(row["VENDOR CODE"]) || null;
    const origUid = normalize(row["zzOrig-UID"]);
    const uniqueId = normalize(row["unique id"]);

    if (!origUid) {
      vendorSkippedNoUid++;
      continue;
    }

    // Skip GW owner/source rows; keep only vendor rows mapped to a GW original
    if (vendorName.toLowerCase() === "grange west flow control" && uniqueId === origUid) {
      continue;
    }

    const vendorId = companyByName.get(vendorName.toLowerCase());
    if (!vendorId) {
      vendorSkippedNoVendor++;
      continue;
    }

    const gwProductId = resolveGwProductId(origUid);
    if (!gwProductId) {
      vendorSkippedNoMatch++;
      continue;
    }

    const payload = {
      gw_product_id: gwProductId,
      vendor_id: vendorId,
      vendor_code: vendorCode,
      listing: parseIntSafe(row["LISTING"]),
      sale_price_per_unit: parsePrice(row["SALE PRICE / UNIT"]),
      sale_qty: parseIntSafe(row["SALE QTY"]),
      moq: parseIntSafe(row["MOQ"]),
      hide_vendor: parseBoolYes(row["HIDE VENDOR"]),
      clearance: parseBoolYes(row["zzClearance"]),
      country_of_origin: normalize(row["COUNTRY OF ORIGIN"]) || null,
      comments: normalize(row["COMMENTS"]) || null,
      updated_at: new Date().toISOString(),
    };

    const { error } = await supabase
      .from("vendor_products")
      .upsert(payload, { onConflict: "vendor_id,gw_product_id" });

    if (!error) vendorUpserted++;
  }

  // C) Reverse link backfill: gw_products.wa_code_id from wa_codes.gw_product_id
  const { data: waLinkedRows, error: waLinkedError } = await supabase
    .from("wa_codes")
    .select("id, gw_product_id")
    .not("gw_product_id", "is", null);

  if (waLinkedError) throw new Error(`Failed to load linked wa_codes: ${waLinkedError.message}`);

  let gwReverseUpdated = 0;
  for (const row of waLinkedRows ?? []) {
    const { error } = await supabase
      .from("gw_products")
      .update({ wa_code_id: row.id, updated_at: new Date().toISOString() })
      .eq("id", row.gw_product_id)
      .is("wa_code_id", null);

    if (!error) gwReverseUpdated++;
  }

  // D) Final counts
  const [waCountRes, waLinkedCountRes, vpCountRes] = await Promise.all([
    supabase.from("wa_codes").select("id", { head: true, count: "exact" }),
    supabase.from("wa_codes").select("id", { head: true, count: "exact" }).not("gw_product_id", "is", null),
    supabase.from("vendor_products").select("id", { head: true, count: "exact" }),
  ]);

  console.log(
    JSON.stringify(
      {
        input: {
          waCsvRows: waRows.length,
          productCsvRows: productRows.length,
          gwUidMappings: gwProductIdByOrigUid.size,
          gwProducts: gwProductIdSet.size,
        },
        waLinking: {
          updated: waUpdated,
          skippedNoUid: waSkippedNoUid,
          skippedNoMatch: waSkippedNoMatch,
        },
        vendorLinking: {
          upserted: vendorUpserted,
          skippedNoUid: vendorSkippedNoUid,
          skippedNoVendor: vendorSkippedNoVendor,
          skippedNoMatch: vendorSkippedNoMatch,
        },
        gwReverseLinking: {
          updated: gwReverseUpdated,
        },
        totals: {
          waCodes: waCountRes.count,
          waCodesLinkedToGw: waLinkedCountRes.count,
          vendorProducts: vpCountRes.count,
        },
      },
      null,
      2,
    ),
  );
}

run().catch((error) => {
  console.error("Fatal:", error);
  process.exit(1);
});
