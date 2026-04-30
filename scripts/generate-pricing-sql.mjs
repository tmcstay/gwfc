import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { parse } from 'csv-parse/sync'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

// Read the Pricing CSV
const csvPath = path.join(__dirname, '../supabase/migrations/bubble/export_All-Price-Tables-modified_2026-04-28_04-21-44.csv')
const csvContent = fs.readFileSync(csvPath, 'utf-8')
const records = parse(csvContent, {
  columns: true,
  skip_empty_lines: true,
})

// Filter to only rows with required fields
const validRecords = records.filter(row =>
  row['Vendor'] && row['WA Code unique id'] && row['Price']
)

console.log(`Processing ${validRecords.length} pricing rows...\n`)

// Generate SQL with nested CTEs for lookups
let sql = `-- Pricing Import from Bubble.io\n`
sql += `-- Total rows: ${validRecords.length}\n`
sql += `-- Generated: ${new Date().toISOString()}\n\n`

sql += `BEGIN;\n\n`

// Create the main insertion with proper lookups
sql += `WITH vendors AS (\n`
sql += `  SELECT id, company_name FROM companies\n`
sql += `  WHERE 'vendor'::company_type = ANY(company_types)\n`
sql += `),\n`
sql += `water_authorities AS (\n`
sql += `  SELECT id, company_name FROM companies\n`
sql += `  WHERE 'water_authority'::company_type = ANY(company_types)\n`
sql += `),\n`
sql += `pricing_data AS (\n`
sql += `  SELECT * FROM (VALUES\n`

// Build values array
const valueRows = validRecords.map(row => {
  const vendor = row['Vendor'].trim().replace(/'/g, "''")
  const customer = row['Customer'].trim().replace(/'/g, "''")
  const waCode = row['WA Code unique id'].trim().replace(/'/g, "''")
  const price = parseFloat(row['Price'])
  const vendorCode = (row['Vendor Code'] || '').trim().replace(/'/g, "''")
  const customerCode = (row['Customer Code'] || '').trim().replace(/'/g, "''")

  return `    ('${vendor}', '${customer}', '${waCode}', ${price}, '${vendorCode}', '${customerCode}')`
})

sql += valueRows.join(',\n')
sql += `\n  ) AS t(vendor_name, customer_name, wa_code, price, vendor_code, customer_code)\n`
sql += `)\n`
sql += `INSERT INTO price_table (\n`
sql += `  vendor_id, wa_code_id, vendor_code, customer_code, price,\n`
sql += `  created_at, updated_at\n`
sql += `)\n`
sql += `SELECT\n`
sql += `  v.id,\n`
sql += `  wc.id,\n`
sql += `  NULLIF(pd.vendor_code, ''),\n`
sql += `  NULLIF(pd.customer_code, ''),\n`
sql += `  pd.price,\n`
sql += `  now(),\n`
sql += `  now()\n`
sql += `FROM pricing_data pd\n`
sql += `LEFT JOIN vendors v ON v.company_name = pd.vendor_name\n`
sql += `LEFT JOIN water_authorities wa ON wa.company_name = pd.customer_name\n`
sql += `LEFT JOIN wa_codes wc ON wc.water_authority_id = wa.id AND wc.wa_code = pd.wa_code\n`
sql += `WHERE v.id IS NOT NULL AND wc.id IS NOT NULL\n`
sql += `ON CONFLICT (vendor_id, wa_code_id) DO UPDATE SET\n`
sql += `  vendor_code = EXCLUDED.vendor_code,\n`
sql += `  customer_code = EXCLUDED.customer_code,\n`
sql += `  price = EXCLUDED.price,\n`
sql += `  updated_at = now();\n\n`

sql += `COMMIT;\n`

// Write to file
const outputPath = path.join(__dirname, '../pricing-import.sql')
fs.writeFileSync(outputPath, sql)

console.log(`✅ SQL generated successfully`)
console.log(`📁 Output file: ${outputPath}`)
console.log(`📊 Total SQL size: ${(sql.length / 1024).toFixed(2)} KB`)
console.log(`📝 Pricing rows to import: ${validRecords.length}`)
