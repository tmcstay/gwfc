const { execSync } = require("node:child_process");
const { createHash } = require("node:crypto");
const { config } = require("dotenv");
const { createClient } = require("@supabase/supabase-js");

config({ path: ".env.local" });

const waCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv";
const productsCsvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv";

const GW_VENDOR_NAME = "grange west flow control";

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
  const v = normalize(value).replace(/[^0-9.\-]/g, "");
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

  const parsed = JSON.parse(output);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function run() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceKey) {
    throw new Error("Missing NEXT_PUBLIC_SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY in .env.local");
  }

  const supabase = createClient(url, serviceKey);
  const waCsvRows = getCsvRows(waCsvPath);
  const productCsvRows = getCsvRows(productsCsvPath);

  const waCsvByCode = new Map();
  for (const row of waCsvRows) {
    waCsvByCode.set(normalize(row["WA Code"]), row);
  }

  const gwSourceByUid = new Map();
  const gwSourceByListing = new Map();
  const vendorRowsByOrigUid = new Map();

  for (const row of productCsvRows) {
    const vendor = normalize(row["VENDOR"]).toLowerCase();
    const uniqueId = normalize(row["unique id"]);
    const listing = normalize(row["LISTING"]);
    const origUid = normalize(row["zzOrig-UID"]);

    if (vendor === GW_VENDOR_NAME) {
      if (uniqueId) gwSourceByUid.set(uniqueId, row);
      if (listing) gwSourceByListing.set(listing, row);
      continue;
    }

    if (origUid) {
      const list = vendorRowsByOrigUid.get(origUid) ?? [];
      list.push(row);
      vendorRowsByOrigUid.set(origUid, list);
    }
  }

  const [waDbRes, companiesRes, gwProductsRes] = await Promise.all([
    supabase.from("wa_codes").select("id, wa_code, water_authority_id, gw_product_id, gw_listing").ilike("wa_code", "MAT-%"),
    supabase.from("companies").select("id, company_name"),
    supabase.from("gw_products").select("id"),
  ]);

  if (waDbRes.error) throw new Error(`Failed to load MAT wa_codes: ${waDbRes.error.message}`);
  if (companiesRes.error) throw new Error(`Failed to load companies: ${companiesRes.error.message}`);
  if (gwProductsRes.error) throw new Error(`Failed to load gw_products: ${gwProductsRes.error.message}`);

  const companyByName = new Map();
  for (const co of companiesRes.data ?? []) {
    companyByName.set(normalize(co.company_name).toLowerCase(), co.id);
  }
  const gwCompanyId = companyByName.get("grange west flow control") ?? null;

  const gwProductSet = new Set((gwProductsRes.data ?? []).map((r) => r.id));

  let createdGwProducts = 0;
  let linkedWaRows = 0;
  let upsertedVendorRows = 0;
  let upsertedPvmRows = 0;
  const unresolved = [];

  for (const wa of waDbRes.data ?? []) {
    const waCode = normalize(wa.wa_code);
    const waCsv = waCsvByCode.get(waCode);
    const waOrigUid = normalize(waCsv?.["Original GW UID"]);
    const waListing = normalize(waCsv?.["GW Listing"]) || (wa.gw_listing == null ? "" : String(wa.gw_listing));

    let sourceUid = waOrigUid;
    let gwSource = sourceUid ? gwSourceByUid.get(sourceUid) : undefined;

    if (!gwSource && waListing) {
      gwSource = gwSourceByListing.get(waListing);
      if (gwSource) {
        sourceUid = normalize(gwSource["unique id"]);
      }
    }

    if (!gwSource || !sourceUid) {
      unresolved.push({ waCode, reason: "No GW source product row found by Original UID or GW Listing", waOrigUid, waListing });
      continue;
    }

    const gwProductId = uuidFromText("gw_products", sourceUid);

    if (!gwProductSet.has(gwProductId)) {
      const name = normalize(gwSource["zz-GWCode"]) || normalize(gwSource["DESCRIPTION"]) || `GW Product ${sourceUid}`;
      const description = normalize(gwSource["DESCRIPTION"]) || null;

      const { error: gwInsertError } = await supabase.from("gw_products").upsert(
        {
          id: gwProductId,
          name,
          description,
          is_archived: parseBoolYes(gwSource["zz-archive"]),
          updated_at: new Date().toISOString(),
        },
        { onConflict: "id" },
      );

      if (gwInsertError) {
        unresolved.push({ waCode, reason: `Failed creating gw_product: ${gwInsertError.message}`, waOrigUid, waListing });
        continue;
      }

      gwProductSet.add(gwProductId);
      createdGwProducts++;
    }

    const { error: waUpdateError } = await supabase
      .from("wa_codes")
      .update({ gw_product_id: gwProductId, updated_at: new Date().toISOString() })
      .eq("id", wa.id);

    if (waUpdateError) {
      unresolved.push({ waCode, reason: `Failed linking wa_code: ${waUpdateError.message}`, waOrigUid, waListing });
      continue;
    }
    linkedWaRows++;

    if (gwCompanyId) {
      const { error: pvmError } = await supabase.from("product_vendor_map").upsert(
        {
          gw_product_id: gwProductId,
          source_bubble_id: sourceUid,
          vendor_name: "Grange West Flow Control",
          vendor_code: null,
          vendor_company_id: gwCompanyId,
          updated_at: new Date().toISOString(),
        },
        { onConflict: "source_bubble_id" },
      );

      if (!pvmError) {
        upsertedPvmRows++;
      }
    }

    const vendorRows = vendorRowsByOrigUid.get(sourceUid) ?? [];
    for (const vr of vendorRows) {
      const vendorName = normalize(vr["VENDOR"]);
      const vendorId = companyByName.get(vendorName.toLowerCase());
      if (!vendorId) continue;

      const { error: vpError } = await supabase.from("vendor_products").upsert(
        {
          gw_product_id: gwProductId,
          vendor_id: vendorId,
          vendor_code: normalize(vr["VENDOR CODE"]) || null,
          listing: parseIntSafe(vr["LISTING"]),
          sale_price_per_unit: parsePrice(vr["SALE PRICE / UNIT"]),
          sale_qty: parseIntSafe(vr["SALE QTY"]),
          moq: parseIntSafe(vr["MOQ"]),
          hide_vendor: parseBoolYes(vr["HIDE VENDOR"]),
          clearance: parseBoolYes(vr["zzClearance"]),
          country_of_origin: normalize(vr["COUNTRY OF ORIGIN"]) || null,
          comments: normalize(vr["COMMENTS"]) || null,
          updated_at: new Date().toISOString(),
        },
        { onConflict: "vendor_id,gw_product_id" },
      );

      if (!vpError) upsertedVendorRows++;
    }

    await supabase
      .from("gw_products")
      .update({ wa_code_id: wa.id, updated_at: new Date().toISOString() })
      .eq("id", gwProductId)
      .is("wa_code_id", null);
  }

  const { data: waFinal } = await supabase
    .from("wa_codes")
    .select("wa_code, gw_product_id")
    .ilike("wa_code", "MAT-%");

  const gwIds = [...new Set((waFinal ?? []).map((r) => r.gw_product_id).filter(Boolean))];
  const { data: vpFinal } = gwIds.length
    ? await supabase.from("vendor_products").select("gw_product_id").in("gw_product_id", gwIds)
    : { data: [] };

  const vpSet = new Set((vpFinal ?? []).map((r) => r.gw_product_id));
  const missing = (waFinal ?? []).filter((r) => !r.gw_product_id || !vpSet.has(r.gw_product_id));

  console.log(
    JSON.stringify(
      {
        processedMatWaCodes: (waDbRes.data ?? []).length,
        createdGwProducts,
        linkedWaRows,
        upsertedPvmRows,
        upsertedVendorRows,
        final: {
          totalMatWaCodes: (waFinal ?? []).length,
          linkedWithVendor: (waFinal ?? []).length - missing.length,
          missingCount: missing.length,
          missing,
        },
        unresolved,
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
