import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

// Strategy: Match wa_codes to gw_products by type/category/group
// This assumes each combo is mostly unique per product (valid for water industry products)

let sql = `-- Link gw_products to wa_codes by type/category/group matching
-- This works because water industry products are typically unique per type/category/group combo
-- Generated: ${new Date().toISOString()}

BEGIN;

UPDATE wa_codes
SET gw_product_id = (
  SELECT id FROM gw_products
  WHERE gw_products.type_id = wa_codes.type_id
    AND gw_products.category_id = wa_codes.category_id
    AND gw_products.group_id = wa_codes.group_id
  LIMIT 1
)
WHERE gw_product_id IS NULL
  AND type_id IS NOT NULL
  AND category_id IS NOT NULL
  AND group_id IS NOT NULL;

-- Verify the linking worked
SELECT
  COUNT(*) as total_wa_codes,
  SUM(CASE WHEN gw_product_id IS NOT NULL THEN 1 ELSE 0 END) as linked,
  SUM(CASE WHEN gw_product_id IS NULL THEN 1 ELSE 0 END) as unlinked
FROM wa_codes;

COMMIT;
`

const outputPath = path.join(__dirname, '../gw-linking.sql')
fs.writeFileSync(outputPath, sql)

console.log(`✅ Linking SQL generated`)
console.log(`📁 Output file: ${outputPath}`)
console.log(`\n⚠️  This matches WA codes to gw_products by type/category/group.`)
console.log(`   If multiple products share the same taxonomy, only the first match is used.`)
console.log(`   Run the verification query to see how many were successfully linked.`)
