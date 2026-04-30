/* eslint-disable @typescript-eslint/no-explicit-any */
import { createClient } from '@/lib/supabase/server'
import Link from 'next/link'
import ProductsClient from './products-client'

export default async function VendorProductsPage() {
  const supabase = createClient()

  // Query all products with all fields
  const { data: products, error: productsError } = await supabase
    .from('vendor_products')
    .select(`
      *,
      gw_products(
        *,
        product_types(display),
        product_categories(display),
        product_groups(display)
      )
    `)

  if (productsError) {
    return (
      <div className="p-8">
        <h1 className="text-3xl font-bold text-red-600 mb-4">Error Loading Products</h1>
        <pre className="bg-red-50 p-4 rounded text-sm">{JSON.stringify(productsError, null, 2)}</pre>
      </div>
    )
  }

  return (
    <div className="p-8">
      <div className="flex justify-between items-center mb-8">
        <div>
          <h1 className="text-3xl font-bold text-gray-900">Products</h1>
          <p className="text-gray-600 mt-2">Manage your vendor products</p>
        </div>
        <Link
          href="/vendor/products/new"
          className="px-6 py-2 bg-blue-600 text-white rounded-lg hover:bg-blue-700"
        >
          Add Product
        </Link>
      </div>

      <ProductsClient products={products || []} />
    </div>
  )
}
