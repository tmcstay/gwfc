import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { parse } from 'csv-parse/sync'
import dotenv from 'dotenv'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
dotenv.config({ path: path.join(__dirname, '../.env.local') })

const bubbleDir = path.join(__dirname, '../supabase/migrations/bubble')
const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY

async function executeSql(sql) {
  const response = await fetch(`${supabaseUrl}/rest/v1/rpc/exec_sql`, {
    method: 'POST',
    headers: {
      'apikey': serviceRoleKey,
      'Authorization': `Bearer ${serviceRoleKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ sql }),
  })

  if (!response.ok) {
    const error = await response.json()
    throw new Error(`${response.status}: ${JSON.stringify(error)}`)
  }

  return await response.json()
}

async function query(sql) {
  const response = await fetch(`${supabaseUrl}/rest/v1/rpc/exec_sql`, {
    method: 'POST',
    headers: {
      'apikey': serviceRoleKey,
      'Authorization': `Bearer ${serviceRoleKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ sql }),
  })

  if (!response.ok) {
    const error = await response.json()
    throw new Error(`${response.status}: ${JSON.stringify(error)}`)
  }

  return await response.json()
}

function parseCSV(filePath) {
  const content = fs.readFileSync(filePath, 'utf-8')
  return parse(content, {
    columns: true,
    skip_empty_lines: true,
  })
}

function escapeSql(value) {
  if (value === null || value === undefined) return 'NULL'
  if (typeof value === 'boolean') return value ? 'true' : 'false'
  if (typeof value === 'number') return value.toString()
  if (typeof value === 'object') return `'${JSON.stringify(value).replace(/'/g, "''")}'`
  return `'${value.toString().replace(/'/g, "''")}'`
}

async function importCompanies() {
  console.log('📦 Importing companies...')
  const filePath = path.join(bubbleDir, 'export_All-COMPANIES-modified_2026-04-28_02-27-17.csv')
  const data = await parseCSV(filePath)

  const companies = data.filter(row => row['COMPANY NAME'])
  console.log(`  Found ${companies.length} companies`)

  for (const row of companies) {
    const sql = `
      INSERT INTO companies (company_name, co_short_name, company_types, domain, email, phone, index, address_line1, country)
      VALUES (
        ${escapeSql(row['COMPANY NAME'])},
        ${escapeSql(row['CO SHORT NAME'])},
        ${escapeSql(row['COMPANY TYPE'] ? [row['COMPANY TYPE'].toLowerCase()] : null)},
        ${escapeSql(row['DOMAIN'])},
        ${escapeSql(row['EMAIL'])},
        ${escapeSql(row['PHONE'])},
        ${row['INDEX'] ? parseInt(row['INDEX']) : 'NULL'},
        ${escapeSql(row['Address'])},
        'Australia'
      )
    `
    try {
      await executeSql(sql)
    } catch (error) {
      console.error('  Error inserting company:', row['COMPANY NAME'], error.message)
    }
  }

  console.log('  ✅ Companies imported')
}

async function main() {
  console.log('\n🚀 Starting Bubble.io data import...\n')
  try {
    await importCompanies()
    console.log('\n✅ Import complete!\n')
  } catch (error) {
    console.error('\n❌ Import failed:', error.message)
    process.exit(1)
  }
}

main()
