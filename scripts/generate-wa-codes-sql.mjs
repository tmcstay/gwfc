import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { parse } from 'csv-parse/sync'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

// Read the WA Codes CSV
const csvPath = path.join(__dirname, '../supabase/migrations/bubble/export_All-WA-Codes-modified--_2026-04-28_04-22-54.csv')
const csvContent = fs.readFileSync(csvPath, 'utf-8')
const records = parse(csvContent, {
  columns: true,
  skip_empty_lines: true,
})

// Filter to only rows with required fields
const validRecords = records.filter(row =>
  row['WA Code'] && row['Water Authority']
)

console.log(`Processing ${validRecords.length} WA codes...\n`)

// Generate SQL with nested CTEs for lookups
let sql = `-- WA Codes Import from Bubble.io\n`
sql += `-- Total rows: ${validRecords.length}\n`
sql += `-- Generated: ${new Date().toISOString()}\n\n`

sql += `BEGIN;\n\n`

// Create the main insertion with proper lookups
sql += `WITH water_authorities AS (\n`
sql += `  SELECT id, company_name FROM companies\n`
sql += `  WHERE 'water_authority'::company_type = ANY(company_types)\n`
sql += `),\n`
sql += `wa_data AS (\n`
sql += `  SELECT * FROM (VALUES\n`

// Build values array
const valueRows = validRecords.map(row => {
  const waCode = row['WA Code'].trim().replace(/'/g, "''")
  const waterAuth = row['Water Authority'].trim().replace(/'/g, "''")
  const waDesc = (row['WA Description'] || '').trim().replace(/'/g, "''")
  const typeDisplay = (row['TYPE'] || '').trim().replace(/'/g, "''")
  const categoryDisplay = (row['CATEGORY'] || '').trim().replace(/'/g, "''")
  const groupDisplay = (row['GROUP'] || '').trim().replace(/'/g, "''")
  const isCritical = row['Critical']?.toLowerCase() === 'yes' ? 'true' : 'false'
  const gwListing = row['GW Listing'] ? parseInt(row['GW Listing']) : null

  return `    ('${waCode}', '${waterAuth}', '${waDesc}', '${typeDisplay}', '${categoryDisplay}', '${groupDisplay}', ${isCritical}, ${gwListing})`
})

sql += valueRows.join(',\n')
sql += `\n  ) AS t(wa_code, water_authority, wa_desc, type_display, category_display, group_display, is_critical, gw_listing)\n`
sql += `)\n`
sql += `INSERT INTO wa_codes (\n`
sql += `  water_authority_id, wa_code, wa_description,\n`
sql += `  type_id, category_id, group_id,\n`
sql += `  is_critical, gw_product_id, gw_listing,\n`
sql += `  created_at, updated_at\n`
sql += `)\n`
sql += `SELECT\n`
sql += `  wa.id,\n`
sql += `  wd.wa_code,\n`
sql += `  NULLIF(wd.wa_desc, ''),\n`
sql += `  pt.id,\n`
sql += `  pc.id,\n`
sql += `  pg.id,\n`
sql += `  wd.is_critical,\n`
sql += `  NULL, -- gw_product_id will be populated separately\n`
sql += `  wd.gw_listing,\n`
sql += `  now(),\n`
sql += `  now()\n`
sql += `FROM wa_data wd\n`
sql += `LEFT JOIN water_authorities wa ON wa.company_name = wd.water_authority\n`
sql += `LEFT JOIN product_types pt ON pt.display = wd.type_display\n`
sql += `LEFT JOIN product_categories pc ON pc.display = wd.category_display AND pc.type_id = pt.id\n`
sql += `LEFT JOIN product_groups pg ON pg.display = wd.group_display AND pg.category_id = pc.id\n`
sql += `WHERE wa.id IS NOT NULL\n`
sql += `ON CONFLICT (water_authority_id, wa_code) DO UPDATE SET\n`
sql += `  wa_description = EXCLUDED.wa_description,\n`
sql += `  type_id = EXCLUDED.type_id,\n`
sql += `  category_id = EXCLUDED.category_id,\n`
sql += `  group_id = EXCLUDED.group_id,\n`
sql += `  is_critical = EXCLUDED.is_critical,\n`
sql += `  gw_listing = EXCLUDED.gw_listing,\n`
sql += `  updated_at = now();\n\n`

sql += `COMMIT;\n`

// Write to file
const outputPath = path.join(__dirname, '../wa-codes-import.sql')
fs.writeFileSync(outputPath, sql)

console.log(`✅ SQL generated successfully`)
console.log(`📁 Output file: ${outputPath}`)
console.log(`📊 Total SQL size: ${(sql.length / 1024).toFixed(2)} KB`)
console.log(`📝 WA Codes to import: ${validRecords.length}`)
console.log(`\n⚠️  Note: gw_product_id is set to NULL`)
console.log(`   This will need to be linked separately by matching on type/category/group`)
