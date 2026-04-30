import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { parse } from 'csv-parse/sync'
import dotenv from 'dotenv'

// Load environment variables
const __dirname = path.dirname(fileURLToPath(import.meta.url))
const envPath = path.join(__dirname, '../.env.local')
dotenv.config({ path: envPath })

const bubbleDir = path.join(__dirname, '../supabase/migrations/bubble')
const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY

// Helper to make REST API calls
async function supabaseRest(method, table, data = null, options = {}) {
  const url = new URL(`${supabaseUrl}/rest/v1/${table}`)

  if (options.select) {
    url.searchParams.set('select', options.select)
  }
  if (options.eq) {
    Object.entries(options.eq).forEach(([key, value]) => {
      url.searchParams.set(`${key}=eq.${value}`)
    })
  }

  const headers = {
    'apikey': serviceRoleKey,
    'Authorization': `Bearer ${serviceRoleKey}`,
    'Content-Type': 'application/json',
  }

  const config = {
    method,
    headers,
  }

  if (data) {
    config.body = JSON.stringify(data)
  }

  const response = await fetch(url, config)
  const responseData = await response.json()

  if (!response.ok) {
    throw new Error(`${response.status}: ${JSON.stringify(responseData)}`)
  }

  return responseData
}

// Parse CSV file
function parseCSV(filePath) {
  const content = fs.readFileSync(filePath, 'utf-8')
  return parse(content, {
    columns: true,
    skip_empty_lines: true,
  })
}

// Import companies
async function importCompanies() {
  console.log('📦 Importing companies...')
  const filePath = path.join(bubbleDir, 'export_All-COMPANIES-modified_2026-04-28_02-27-17.csv')
  const data = await parseCSV(filePath)

  const companies = data
    .filter(row => row['COMPANY NAME'])
    .map(row => ({
      company_name: row['COMPANY NAME'],
      co_short_name: row['CO SHORT NAME'] || null,
      company_types: row['COMPANY TYPE'] ? [row['COMPANY TYPE'].toLowerCase()] : null,
      domain: row['DOMAIN'] || null,
      email: row['EMAIL'] || null,
      phone: row['PHONE'] || null,
      index: row['INDEX'] ? parseInt(row['INDEX']) : null,
      address_line1: row['Address'] || null,
      city: null,
      state: null,
      country: 'Australia',
      logo_color_url: row['LOGO_COLOR'] || null,
      logo_white_url: row['LOGO_WHITE'] || null,
    }))

  console.log(`  Found ${companies.length} companies`)

  if (companies.length > 0) {
    try {
      await supabaseRest('POST', 'companies', companies)
      console.log('  ✅ Companies imported')
    } catch (error) {
      console.error('  ❌ Error inserting companies:', error.message)
      throw error
    }
  }

  return companies
}

// Import company branches
async function importBranches() {
  console.log('📦 Importing company branches...')
  const filePath = path.join(bubbleDir, 'export_All-COMPANY-BRANCHES-modified_2026-04-28_04-20-26.csv')
  const data = await parseCSV(filePath)

  // Get company mapping
  const companies = await supabaseRest('GET', 'companies?select=id,company_name')
  const companyMap = new Map(companies.map(c => [c.company_name, c.id]))

  const branches = data
    .filter(row => row['BRANCH NAME'] && row['COMPANY'])
    .map(row => ({
      company_id: companyMap.get(row['COMPANY']),
      branch_name: row['BRANCH NAME'],
      company_level: 'branch',
      email: row['EMAIL'] || null,
      phone: row['PHONE'] || null,
      address_line1: row['Address'] || null,
      city: null,
      state: null,
      country: 'Australia',
    }))
    .filter(b => b.company_id)

  console.log(`  Found ${branches.length} branches`)

  if (branches.length > 0) {
    try {
      await supabaseRest('POST', 'company_branches', branches)
      console.log('  ✅ Branches imported')
    } catch (error) {
      console.error('  ❌ Error inserting branches:', error.message)
      throw error
    }
  }
}

// Import products
async function importProducts() {
  console.log('📦 Importing products...')
  const filePath = path.join(bubbleDir, 'export_All-PRODUCTS--_2026-04-28_04-22-27.csv')
  const data = await parseCSV(filePath)

  // Get taxonomy
  const types = await supabaseRest('GET', 'product_types?select=id,display')
  const categories = await supabaseRest('GET', 'product_categories?select=id,display,type_id')
  const groups = await supabaseRest('GET', 'product_groups?select=id,display,category_id')
  const companies = await supabaseRest('GET', 'companies?select=id,company_name')

  const typeMap = new Map(types.map(t => [t.display, t.id]))
  const categoryMap = new Map(categories.map(c => [`${c.type_id}|${c.display}`, c.id]))
  const groupMap = new Map(groups.map(g => [`${g.category_id}|${g.display}`, g.id]))
  const companyMap = new Map(companies.map(c => [c.company_name, c.id]))

  const gwProducts = []
  const vendorProducts = []

  for (const row of data) {
    if (!row['BRAND'] && !row['CATEGORY']) continue

    const typeDisplay = row['TYPE']
    const categoryDisplay = row['CATEGORY']
    const groupDisplay = row['GROUP']

    const typeId = typeDisplay ? typeMap.get(typeDisplay) : null
    const categoryId = categoryDisplay && typeId ? categoryMap.get(`${typeId}|${categoryDisplay}`) : null
    const groupId = groupDisplay && categoryId ? groupMap.get(`${categoryId}|${groupDisplay}`) : null

    const gwProduct = {
      name: row['BRAND'] || 'Unknown',
      description: row['DESCRIPTION'] || null,
      brand: row['BRAND'] || null,
      family: row['FAMILY'] || null,
      type_id: typeId,
      category_id: categoryId,
      group_id: groupId,
      dn_primary: row['DN'] ? parseInt(row['DN']) : null,
      end_type: row['END TYPE'] || null,
      pressure: row['PRESSURE'] || null,
      flange_type: row['FLANGE TYPE'] || null,
      flanges: row['FLANGES'] || null,
      coating: row['COATING'] || null,
      liner: row['LINER'] || null,
      seat: row['SEAT'] || null,
      stem: row['STEM'] || null,
      disc: row['DISC'] || null,
      comments: row['COMMENTS'] || null,
      length_mm: row['LENGTH (mm)'] ? parseFloat(row['LENGTH (mm)']) : null,
      weight_kg: row['WEIGHT (kg)'] ? parseFloat(row['WEIGHT (kg)']) : null,
      is_archived: false,
    }

    gwProducts.push(gwProduct)

    if (row['VENDOR']) {
      vendorProducts.push({
        gw_product: gwProduct,
        vendor_name: row['VENDOR'],
        vendor_code: row['VENDOR CODE'] || null,
        sale_price_per_unit: row['PRICE'] ? parseFloat(row['PRICE']) : null,
        hide_vendor: row['HIDE VENDOR'] === 'yes',
      })
    }
  }

  console.log(`  Found ${gwProducts.length} GW products`)
  console.log(`  Found ${vendorProducts.length} vendor product mappings`)

  if (gwProducts.length > 0) {
    try {
      const insertedGwProducts = await supabaseRest('POST', 'gw_products', gwProducts)
      console.log('  ✅ GW products imported')

      const gwProductMap = new Map()
      insertedGwProducts.forEach((gw, idx) => {
        const key = `${gwProducts[idx].name}|${gwProducts[idx].brand}`
        gwProductMap.set(key, gw.id)
      })

      const vendorProductsToInsert = vendorProducts
        .map(vp => {
          const key = `${vp.gw_product.name}|${vp.gw_product.brand}`
          const gwProductId = gwProductMap.get(key)
          if (!gwProductId) return null

          return {
            gw_product_id: gwProductId,
            vendor_id: companyMap.get(vp.vendor_name),
            vendor_code: vp.vendor_code,
            sale_price_per_unit: vp.sale_price_per_unit,
            hide_vendor: vp.hide_vendor,
          }
        })
        .filter(vp => vp && vp.vendor_id && vp.gw_product_id)

      if (vendorProductsToInsert.length > 0) {
        await supabaseRest('POST', 'vendor_products', vendorProductsToInsert)
        console.log(`  ✅ ${vendorProductsToInsert.length} vendor products imported`)
      }
    } catch (error) {
      console.error('  ❌ Error inserting products:', error.message)
      throw error
    }
  }
}

// Import WA codes
async function importWACodes() {
  console.log('📦 Importing WA codes...')
  const filePath = path.join(bubbleDir, 'export_All-WA-Codes-modified--_2026-04-28_04-22-54.csv')
  const data = await parseCSV(filePath)

  const types = await supabaseRest('GET', 'product_types?select=id,display')
  const categories = await supabaseRest('GET', 'product_categories?select=id,display,type_id')
  const groups = await supabaseRest('GET', 'product_groups?select=id,display,category_id')
  const companies = await supabaseRest('GET', 'companies?select=id,company_name')
  const gwProducts = await supabaseRest('GET', 'gw_products?select=id,name')

  const typeMap = new Map(types.map(t => [t.display, t.id]))
  const categoryMap = new Map(categories.map(c => [`${c.type_id}|${c.display}`, c.id]))
  const groupMap = new Map(groups.map(g => [`${g.category_id}|${g.display}`, g.id]))
  const companyMap = new Map(companies.map(c => [c.company_name, c.id]))
  const gwProductMap = new Map(gwProducts.map(g => [g.name, g.id]))

  const waCodes = data
    .filter(row => row['WA Code'] && row['Water Authority'])
    .map(row => {
      const typeDisplay = row['TYPE']
      const categoryDisplay = row['CATEGORY']
      const groupDisplay = row['GROUP']

      const typeId = typeDisplay ? typeMap.get(typeDisplay) : null
      const categoryId = categoryDisplay && typeId ? categoryMap.get(`${typeId}|${categoryDisplay}`) : null
      const groupId = groupDisplay && categoryId ? groupMap.get(`${categoryId}|${groupDisplay}`) : null

      return {
        water_authority_id: companyMap.get(row['Water Authority']),
        wa_code: row['WA Code'],
        wa_description: row['WA Description'] || null,
        type_id: typeId,
        category_id: categoryId,
        group_id: groupId,
        is_critical: row['Critical'] === 'yes',
        gw_product_id: row['Original GW UID'] ? gwProductMap.get(row['Original GW UID']) : null,
        gw_listing: row['GW Listing'] ? parseInt(row['GW Listing']) : null,
      }
    })
    .filter(wa => wa.water_authority_id)

  console.log(`  Found ${waCodes.length} WA codes`)

  if (waCodes.length > 0) {
    try {
      await supabaseRest('POST', 'wa_codes', waCodes)
      console.log('  ✅ WA codes imported')
    } catch (error) {
      console.error('  ❌ Error inserting WA codes:', error.message)
      throw error
    }
  }
}

// Import pricing
async function importPricing() {
  console.log('📦 Importing pricing...')
  const filePath = path.join(bubbleDir, 'export_All-Price-Tables-modified_2026-04-28_04-21-44.csv')
  const data = await parseCSV(filePath)

  const companies = await supabaseRest('GET', 'companies?select=id,company_name')
  const waCodes = await supabaseRest('GET', 'wa_codes?select=id,wa_code,water_authority_id')

  const companyMap = new Map(companies.map(c => [c.company_name, c.id]))
  const waCodeMap = new Map()
  waCodes.forEach(wa => {
    waCodeMap.set(`${wa.water_authority_id}|${wa.wa_code}`, wa.id)
  })

  const prices = data
    .filter(row => row['Vendor'] && row['WA Code'] && row['Price'])
    .map(row => ({
      vendor_id: companyMap.get(row['Vendor']),
      wa_code_id: waCodeMap.get(`${companyMap.get(row['Water Authority'])}|${row['WA Code']}`),
      vendor_code: row['Vendor Code'] || null,
      customer_code: row['Customer Code'] || null,
      price: parseFloat(row['Price']),
    }))
    .filter(p => p.vendor_id && p.wa_code_id)

  console.log(`  Found ${prices.length} pricing rows`)

  if (prices.length > 0) {
    try {
      await supabaseRest('POST', 'price_table', prices)
      console.log('  ✅ Pricing imported')
    } catch (error) {
      console.error('  ❌ Error inserting pricing:', error.message)
      throw error
    }
  }
}

// Main import
async function main() {
  console.log('\n🚀 Starting Bubble.io data import...\n')

  try {
    await importCompanies()
    await importBranches()
    await importProducts()
    await importWACodes()
    await importPricing()

    console.log('\n✅ All data imported successfully!\n')
  } catch (error) {
    console.error('\n❌ Import failed:', error.message)
    process.exit(1)
  }
}

main()
