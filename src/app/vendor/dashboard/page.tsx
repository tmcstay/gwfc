import { createClient } from '@/lib/supabase/server'
import Link from 'next/link'

export default async function VendorDashboard() {
  const supabase = createClient()
  const { data: { user } } = await supabase.auth.getUser()

  const { data: profile } = await supabase
    .from('profiles')
    .select('company_id, role')
    .eq('id', user!.id)
    .single()

  const companyId = profile?.company_id ?? null

  const { data: company } = companyId
    ? await supabase
        .from('companies')
        .select('company_name')
        .eq('id', companyId)
        .single()
    : { data: null }

  // Superuser / admin see all; vendors see only their own
  const isVendor = profile?.role === 'vendor' && companyId

  const { data: products } = await (
    isVendor
      ? supabase.from('vendor_products').select('id').eq('vendor_id', companyId)
      : supabase.from('vendor_products').select('id')
  )

  const { data: pricedRows } = await (
    isVendor
      ? supabase.from('price_table').select('id').eq('vendor_id', companyId)
      : supabase.from('price_table').select('id')
  )

  const companyName = company?.company_name ?? 'Vendor Portal'
  const totalProducts = products?.length ?? 0
  const unpricedCount = Math.max(0, totalProducts - (pricedRows?.length ?? 0))

  return (
    <div className="p-8">
      <div className="mb-8">
        <h1 className="text-3xl font-bold text-gray-900">Dashboard</h1>
        <p className="text-gray-600 mt-2">Welcome, {companyName}</p>
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-6 mb-8">
        <div className="bg-white rounded-lg shadow p-6">
          <p className="text-gray-600 text-sm font-medium">Total Products</p>
          <p className="text-3xl font-bold text-gray-900 mt-2">{totalProducts}</p>
        </div>

        <div className="bg-white rounded-lg shadow p-6">
          <p className="text-gray-600 text-sm font-medium">Active Products</p>
          <p className="text-3xl font-bold text-gray-900 mt-2">—</p>
        </div>

        <div className="bg-white rounded-lg shadow p-6">
          <p className="text-gray-600 text-sm font-medium">Pending Match</p>
          <p className="text-3xl font-bold text-gray-900 mt-2">—</p>
        </div>

        <div className="bg-white rounded-lg shadow p-6">
          <p className="text-gray-600 text-sm font-medium">Unpriced WA Codes</p>
          <p className="text-3xl font-bold text-gray-900 mt-2">{unpricedCount}</p>
        </div>
      </div>

      {/* Quick Actions */}
      <div className="bg-white rounded-lg shadow p-8">
        <h2 className="text-lg font-bold text-gray-900 mb-4">Quick Actions</h2>
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          <Link
            href="/vendor/products/new"
            className="px-6 py-3 bg-blue-600 text-white rounded-lg hover:bg-blue-700 text-center"
          >
            Add Product
          </Link>
          <Link
            href="/vendor/pricing"
            className="px-6 py-3 border border-blue-600 text-blue-600 rounded-lg hover:bg-blue-50 text-center"
          >
            View Price Table
          </Link>
          <Link
            href="/vendor/products"
            className="px-6 py-3 border border-gray-300 text-gray-900 rounded-lg hover:bg-gray-50 text-center"
          >
            View Products
          </Link>
        </div>
      </div>
    </div>
  )
}
