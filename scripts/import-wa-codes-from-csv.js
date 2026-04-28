const { execSync } = require("node:child_process");
const { config } = require("dotenv");
const { createClient } = require("@supabase/supabase-js");

config({ path: ".env.local" });

const csvPath =
  "C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv";

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!url || !serviceKey) {
  throw new Error("Missing NEXT_PUBLIC_SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY in .env.local");
}

function normalize(value) {
  if (value == null) return "";
  return String(value).trim();
}

function parseBool(value) {
  const v = normalize(value).toLowerCase();
  return v === "yes" || v === "true" || v === "1";
}

function parseIntSafe(value) {
  const digits = normalize(value);
  if (!/^\d+$/.test(digits)) return null;
  return Number.parseInt(digits, 10);
}

function getCsvRows() {
  const command = `Import-Csv -Path '${csvPath.replace(/'/g, "''")}' | ConvertTo-Json -Depth 3 -Compress`;
  const output = execSync(command, {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    shell: "powershell.exe",
  });

  if (!output.trim()) return [];

  const parsed = JSON.parse(output);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function run() {
  const supabase = createClient(url, serviceKey);
  const rows = getCsvRows();

  const { data: companies, error: companyError } = await supabase
    .from("companies")
    .select("id, company_name");
  if (companyError) throw new Error(`Failed loading companies: ${companyError.message}`);

  const { data: types, error: typeError } = await supabase
    .from("product_types")
    .select("id, display");
  if (typeError) throw new Error(`Failed loading product types: ${typeError.message}`);

  const { data: categories, error: categoryError } = await supabase
    .from("product_categories")
    .select("id, display, type_id");
  if (categoryError) throw new Error(`Failed loading product categories: ${categoryError.message}`);

  const { data: groups, error: groupError } = await supabase
    .from("product_groups")
    .select("id, display, category_id");
  if (groupError) throw new Error(`Failed loading product groups: ${groupError.message}`);

  const { data: vendorMapRows, error: vendorMapError } = await supabase
    .from("product_vendor_map")
    .select("source_bubble_id, gw_product_id");
  if (vendorMapError) throw new Error(`Failed loading product vendor map: ${vendorMapError.message}`);

  const companyByName = new Map(companies.map((c) => [normalize(c.company_name).toLowerCase(), c.id]));
  const typeByName = new Map(types.map((t) => [normalize(t.display).toLowerCase(), t.id]));

  const categoryByTypeAndName = new Map();
  for (const c of categories) {
    categoryByTypeAndName.set(`${c.type_id}::${normalize(c.display).toLowerCase()}`, c.id);
  }

  const groupByCategoryAndName = new Map();
  for (const g of groups) {
    groupByCategoryAndName.set(`${g.category_id}::${normalize(g.display).toLowerCase()}`, g.id);
  }

  const gwProductIdByOriginalUid = new Map();
  for (const row of vendorMapRows) {
    const key = normalize(row.source_bubble_id);
    if (key && row.gw_product_id && !gwProductIdByOriginalUid.has(key)) {
      gwProductIdByOriginalUid.set(key, row.gw_product_id);
    }
  }

  let upserted = 0;
  let skipped = 0;
  let altInserted = 0;

  for (const row of rows) {
    const waterAuthority = normalize(row["Water Authority"]);
    const waCode = normalize(row["WA Code"]);
    const waDescription = normalize(row["WA Description"]) || null;
    const originalGwUid = normalize(row["Original GW UID"]);

    if (!waterAuthority || !waCode) {
      skipped += 1;
      continue;
    }

    const waterAuthorityId = companyByName.get(waterAuthority.toLowerCase());
    if (!waterAuthorityId) {
      skipped += 1;
      continue;
    }

    const typeName = normalize(row.TYPE).toLowerCase();
    const categoryName = normalize(row.CATEGORY).toLowerCase();
    const groupName = normalize(row.GROUP).toLowerCase();

    const typeId = typeByName.get(typeName) ?? null;
    const categoryId = typeId ? categoryByTypeAndName.get(`${typeId}::${categoryName}`) ?? null : null;
    const groupId = categoryId ? groupByCategoryAndName.get(`${categoryId}::${groupName}`) ?? null : null;

    const payload = {
      water_authority_id: waterAuthorityId,
      wa_code: waCode,
      wa_description: waDescription,
      type_id: typeId,
      category_id: categoryId,
      group_id: groupId,
      gw_product_id: gwProductIdByOriginalUid.get(originalGwUid) ?? null,
      is_critical: parseBool(row.Critical),
      gw_listing: parseIntSafe(row["GW Listing"]),
      updated_at: new Date().toISOString(),
    };

    const { data: waUpsert, error: waError } = await supabase
      .from("wa_codes")
      .upsert(payload, { onConflict: "water_authority_id,wa_code" })
      .select("id")
      .single();

    if (waError || !waUpsert) {
      throw new Error(`Upsert failed for WA code ${waCode}: ${waError?.message ?? "no row returned"}`);
    }

    upserted += 1;

    const alternatives = [normalize(row["WA Code Alt 1"]), normalize(row["WA Code Alt 2"])].filter(Boolean);

    for (const alt of alternatives) {
      const { data: existingAlt, error: altLookupError } = await supabase
        .from("wa_code_alternatives")
        .select("id")
        .eq("wa_code_id", waUpsert.id)
        .eq("alt_code", alt)
        .maybeSingle();

      if (altLookupError) {
        throw new Error(`Alt lookup failed for ${waCode}/${alt}: ${altLookupError.message}`);
      }

      if (!existingAlt) {
        const { error: altInsertError } = await supabase
          .from("wa_code_alternatives")
          .insert({ wa_code_id: waUpsert.id, alt_code: alt, notes: "Imported from Bubble CSV" });

        if (altInsertError) {
          throw new Error(`Alt insert failed for ${waCode}/${alt}: ${altInsertError.message}`);
        }

        altInserted += 1;
      }
    }
  }

  console.log(
    JSON.stringify(
      {
        csvRows: rows.length,
        waCodesUpserted: upserted,
        waCodeAlternativesInserted: altInserted,
        skipped,
      },
      null,
      2,
    ),
  );
}

run().catch((error) => {
  console.error(error);
  process.exit(1);
});
