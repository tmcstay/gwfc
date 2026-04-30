import { createClient } from '@/lib/supabase/server'
import Link from 'next/link'
import ProductsClient from './products-client'

export default async function ProductsPage() {
  const supabase = createClient()

  const { data: products, error } = await supabase
    .from('products')
    .select(`
      id, name, listing,
      dn_primary, dn_secondary, od_mm, od_start, od_end, od_start2, od_end2,
      offtake_dn, offtake_mm, length_mm, weight_kg, turns_to_close,
      range, range1_min, range1_max,
      pressure, end_type, material, coating, liner, seat, seal,
      disc, wedge, closure, bypass, barrel, stem, flanges, flange_type,
      offset_type, top_mount, angle, condition, location, sale_type,
      standard, bolts_nuts, gaskets,
      sort, brand, manufacturer, family, description, comments,
      type_id, category_id, group_id,
      product_types ( display ),
      product_categories ( display ),
      product_groups ( display )
    `)
    .is('gw_id', null)
    .eq('is_archived', false)
    .order('listing', { ascending: true })

  if (error) {
    return (
      <div className="min-h-screen bg-gray-50 flex items-center justify-center">
        <div className="text-center max-w-md">
          <h1 className="text-xl font-bold text-red-600 mb-2">Unable to load products</h1>
          <p className="text-gray-500 text-sm">{error.message}</p>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen bg-gray-50">
      {/* Top navigation */}
      <nav className="bg-white border-b border-gray-200 sticky top-0 z-10">
        <div className="max-w-screen-xl mx-auto px-6 h-14 flex items-center justify-between">
          <div className="flex items-center gap-6">
            <Link href="/" className="text-lg font-bold text-gray-900 tracking-tight">
              GWFC
            </Link>
            <span className="text-gray-300">|</span>
            <span className="text-sm font-medium text-gray-700">Product Catalogue</span>
          </div>
          <Link
            href="/login"
            className="text-sm font-medium text-gray-600 hover:text-gray-900 px-4 py-1.5 border border-gray-300 rounded-lg hover:bg-gray-50 transition"
          >
            Sign In
          </Link>
        </div>
      </nav>

      {/* Page header */}
      <div className="bg-white border-b border-gray-200">
        <div className="max-w-screen-xl mx-auto px-6 py-8">
          <h1 className="text-2xl font-bold text-gray-900">Product Catalogue</h1>
          <p className="text-gray-500 text-sm mt-1">
            {products?.length ?? 0} products — valves, fittings, pipes, couplings and more
          </p>
        </div>
      </div>

      {/* Content */}
      <div className="max-w-screen-xl mx-auto px-6 py-6">
        <ProductsClient products={products ?? []} />
      </div>
    </div>
  )
}
