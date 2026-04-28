import fs from 'fs'
import path from 'path'
import { parse } from 'csv-parse/sync'
import { createClient } from '@supabase/supabase-js'
import type { Database } from '../lib/supabase/database.types'
import dotenv from 'dotenv'

// Load .env.local
dotenv.config({ path: path.join(process.cwd(), '.env.local') })

function createAdminClient() {
  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY

  if (!supabaseUrl || !serviceRoleKey) {
    throw new Error('Missing Supabase credentials in environment')
  }

  return createClient<Database>(supabaseUrl, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  })
}

interface CompanyRow {
  'COMPANY NAME': string
  'CO SHORT NAME': string
  'COMPANY TYPE': string
  ADDRESS: string
  EMAIL: string
  PHONE: string
  'Creation Date': string
  'Modified Date': string
}

interface BranchRow {
  BRANCH: string
  'Branch Address': string
  'Branch Email': string
  'Branch Phone': string
  PARENT: string
  'Company Level': string
}

interface ProductRow {
  TYPE: string
  CATEGORY: string
  GROUP: string
  VENDOR: string
  'VENDOR CODE': string
  DN: string
  'SALE PRICE / UNIT': string
  LOCATION: string
  CONTACT: string
  zzClearance: string
  'zz-GWCode': string
  DESCRIPTION: string
  BRAND: string
  [key: string]: string
}

interface WACodeRow {
  'WA Code': string
  'Water Authority': string
  TYPE: string
  CATEGORY: string
  GROUP: string
  'GW Listing': string
  'WA Description': string
  Branch: string
  'Branch Contact': string
  Available: string
  Critical: string
}

async function loadData() {
  const client = createAdminClient()

  console.log('📂 Loading CSV files...')
  const dataDir = path.join(process.cwd(), 'data')

  // Read CSV files
  const companiesData = fs.readFileSync(path.join(dataDir, 'companies.csv'), 'utf-8')
  const branchesData = fs.readFileSync(path.join(dataDir, 'branches.csv'), 'utf-8')
  const productsData = fs.readFileSync(path.join(dataDir, 'products.csv'), 'utf-8')
  const wacodesData = fs.readFileSync(path.join(dataDir, 'wacodes.csv'), 'utf-8')

  const companies = parse(companiesData, { columns: true }) as CompanyRow[]
  const branches = parse(branchesData, { columns: true }) as BranchRow[]
  const products = parse(productsData, { columns: true }) as ProductRow[]
  const wacodes = parse(wacodesData, { columns: true }) as WACodeRow[]

  console.log(`✓ Parsed ${companies.length} companies, ${branches.length} branches, ${products.length} products, ${wacodes.length} WA codes\n`)

  // 0. Fetch taxonomy IDs (needed for GW products)
  console.log('🔍 Fetching taxonomy...')
  const { data: types } = await client.from('product_types').select('id, display')
  const { data: categories } = await client.from('product_categories').select('id, display')
  const { data: groups } = await client.from('product_groups').select('id, display')

  const typeMap = new Map(types?.map(t => [t.display.toLowerCase(), t.id]) || [])
  const categoryMap = new Map(categories?.map(c => [c.display.toLowerCase(), c.id]) || [])
  const groupMap = new Map(groups?.map(g => [g.display.toLowerCase(), g.id]) || [])
  console.log(`  ✓ ${types?.length || 0} types, ${categories?.length || 0} categories, ${groups?.length || 0} groups\n`)

  // 0a. Load companies
  console.log('🏢 Loading companies...')
  const companyMap = new Map<string, string>() // name -> id

  for (const row of companies) {
    const companyName = row['COMPANY NAME'].trim()
    const companyTypeStr = row['COMPANY TYPE'].toLowerCase().trim()
    // Map company types: vendor, customer, water_authority
    const companyType = companyTypeStr === 'vendor' ? 'vendor' : companyTypeStr === 'water authority' ? 'water_authority' : 'customer'

    const { data, error } = await client
      .from('companies')
      .insert({
        company_name: companyName,
        company_types: [companyType],
      })
      .select('id')
      .single()

    if (error) {
      console.warn(`⚠️ Error inserting company "${companyName}":`, error.message)
    } else if (data) {
      companyMap.set(companyName, data.id)
      console.log(`  ✓ ${companyName}`)
    }
  }
  console.log()

  // 0b. Load branches
  console.log('🏪 Loading branches...')

  for (const row of branches) {
    const parentName = row.PARENT.trim()
    const companyId = companyMap.get(parentName)

    if (!companyId) {
      console.warn(`⚠️ Parent company "${parentName}" not found for branch "${row.BRANCH}"`)
      continue
    }

    const { error } = await client
      .from('company_branches')
      .insert({
        company_id: companyId,
        branch_name: row.BRANCH.trim(),
        address_line1: row['Branch Address'].trim() || null,
        email: row['Branch Email'].trim() || null,
        phone: row['Branch Phone'].trim() || null,
        company_level: (row['Company Level'].toLowerCase() === 'head office' ? 'head_office' : 'branch') as any,
      })

    if (error) {
      console.warn(`⚠️ Error inserting branch "${row.BRANCH}":`, error.message)
    } else {
      console.log(`  ✓ ${row.BRANCH}`)
    }
  }
  console.log()

  // 0c. Create GW Products from WA Codes
  console.log('🎯 Creating GW Products...')
  const gwProductMap = new Map<string, string>() // GW Listing -> gw_product id
  const uniqueGWProducts = new Map<string, WACodeRow>() // GW Listing -> first row with that listing

  for (const row of wacodes) {
    const gwListing = row['GW Listing']?.trim()
    if (gwListing && !uniqueGWProducts.has(gwListing)) {
      uniqueGWProducts.set(gwListing, row)
    }
  }

  for (const [gwListing, row] of Array.from(uniqueGWProducts.entries())) {
    const typeId = typeMap.get(row.TYPE?.toLowerCase())
    const categoryId = categoryMap.get(row.CATEGORY?.toLowerCase())
    const groupId = groupMap.get(row.GROUP?.toLowerCase())

    if (!typeId || !categoryId || !groupId) {
      console.warn(`⚠️ Taxonomy not found for GW product "${gwListing}" (${row.TYPE}/${row.CATEGORY}/${row.GROUP})`)
      continue
    }

    const { data, error } = await client
      .from('gw_products')
      .insert({
        name: gwListing,
        type_id: typeId,
        category_id: categoryId,
        group_id: groupId,
        description: row['WA Description']?.trim() || gwListing,
      })
      .select('id')
      .single()

    if (error) {
      console.warn(`⚠️ Error creating GW product "${gwListing}":`, error.message)
    } else if (data) {
      gwProductMap.set(gwListing, data.id)
      console.log(`  ✓ ${gwListing}`)
    }
  }
  console.log()

  // 1. Create catch-all GW product for unmatched vendor products
  console.log('📦 Creating catch-all GW product...')
  let catchAllGWProductId = ''

  // Check if catch-all already exists
  const { data: existingCatchAll } = await client
    .from('gw_products')
    .select('id')
    .eq('name', 'UNMATCHED_PRODUCTS')
    .single()

  if (existingCatchAll?.id) {
    catchAllGWProductId = existingCatchAll.id
    console.log(`  ✓ Using existing catch-all GW product\n`)
  } else {
    // Create new catch-all
    const { data: newCatchAll, error: catchAllError } = await client
      .from('gw_products')
      .insert({
        name: 'UNMATCHED_PRODUCTS',
        type_id: types?.[0]?.id || '', // Use first type as placeholder
        category_id: categories?.[0]?.id || '',
        group_id: groups?.[0]?.id || '',
        description: 'Catch-all for vendor products without matching GW codes',
      })
      .select('id')
      .single()

    if (newCatchAll?.id) {
      catchAllGWProductId = newCatchAll.id
      console.log(`  ✓ Created catch-all GW product\n`)
    } else {
      console.error(`❌ Failed to create catch-all GW product:`, catchAllError)
      throw new Error('Cannot proceed without catch-all GW product')
    }
  }

  // 2. Build GW products index by type/category/group
  console.log('📦 Indexing GW products by taxonomy...')
  const gwProductsByTaxonomy = new Map<string, string>() // "type_id|category_id|group_id" -> gw_product_id

  const { data: allGWProducts } = await client
    .from('gw_products')
    .select('id, type_id, category_id, group_id')

  for (const gwp of allGWProducts || []) {
    const key = `${gwp.type_id}|${gwp.category_id}|${gwp.group_id}`
    if (!gwProductsByTaxonomy.has(key)) {
      gwProductsByTaxonomy.set(key, gwp.id)
    }
  }
  console.log(`  ✓ Indexed ${allGWProducts?.length || 0} GW products\n`)

  // 3. Load vendor products
  console.log('📦 Loading vendor products...')
  let productsLoaded = 0
  let productsUnmatched = 0
  let productsSkipped = 0

  for (const row of products) {
    if (!row.VENDOR || !row['VENDOR CODE']) {
      productsSkipped++
      continue
    }

    const vendorName = row.VENDOR.trim()
    const vendorId = companyMap.get(vendorName)

    if (!vendorId) {
      productsSkipped++
      continue
    }

    let gwProductId = catchAllGWProductId

    // Try to match by taxonomy if type/category/group are available
    if (row.TYPE && row.CATEGORY && row.GROUP) {
      const typeId = typeMap.get(row.TYPE.toLowerCase())
      const categoryId = categoryMap.get(row.CATEGORY.toLowerCase())
      const groupId = groupMap.get(row.GROUP.toLowerCase())

      if (typeId && categoryId && groupId) {
        const taxonomyKey = `${typeId}|${categoryId}|${groupId}`
        const matchedGwId = gwProductsByTaxonomy.get(taxonomyKey)
        if (matchedGwId) {
          gwProductId = matchedGwId
        } else {
          productsUnmatched++
        }
      } else {
        productsUnmatched++
      }
    } else {
      productsUnmatched++
    }

    const { error } = await client
      .from('vendor_products')
      .insert({
        vendor_id: vendorId,
        gw_product_id: gwProductId,
        vendor_code: row['VENDOR CODE'].trim(),
        sale_price_per_unit: row['SALE PRICE / UNIT'] ? parseFloat(row['SALE PRICE / UNIT']) : null,
        clearance: row.zzClearance?.toLowerCase() === 'yes',
        hide_vendor: true,
        // location_id: null (left blank for now)
      })

    if (error) {
      console.warn(`⚠️ Error inserting product "${row['VENDOR CODE']}"`, error.message)
      productsSkipped++
    } else {
      productsLoaded++
      if (productsLoaded % 100 === 0) {
        console.log(`  ✓ ${productsLoaded} products loaded...`)
      }
    }
  }
  console.log(`  ✓ Loaded ${productsLoaded} vendor products (${productsUnmatched} unmatched, ${productsSkipped} skipped)\n`)

  // 2. Load WA codes
  console.log('📋 Loading WA codes...')

  for (const row of wacodes) {
    if (!row['WA Code'] || !row['Water Authority']) continue

    const waName = row['Water Authority'].trim()
    const waId = companyMap.get(waName)

    if (!waId) {
      console.warn(`⚠️ Water Authority "${waName}" not found`)
      continue
    }

    const gwListing = row['GW Listing']?.trim()
    const gwProductId = gwListing ? gwProductMap.get(gwListing) : null

    if (!gwProductId) {
      console.warn(`⚠️ GW product not found for WA code "${row['WA Code']}" (GW Listing: ${gwListing})`)
      continue
    }

    const { error } = await client
      .from('wa_codes')
      .insert({
        water_authority_id: waId,
        gw_product_id: gwProductId,
        wa_code: row['WA Code'].trim(),
        wa_description: row['WA Description']?.trim() || null,
        is_critical: row.Critical?.toLowerCase() === 'yes',
      })

    if (error) {
      console.warn(`⚠️ Error inserting WA code "${row['WA Code']}"`, error.message)
    } else {
      console.log(`  ✓ ${row['WA Code']}`)
    }
  }

  console.log('\n✅ Data load complete!')
}

loadData().catch(console.error)
