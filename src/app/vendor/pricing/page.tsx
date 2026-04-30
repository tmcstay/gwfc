/* eslint-disable @typescript-eslint/no-explicit-any */
import { createClient } from '@/lib/supabase/server'

export default async function VendorPricingPage() {
  const supabase = createClient()
  const { data: { user } } = await supabase.auth.getUser()

  // Get user's profile (company_id and role)
  const { data: profile } = await supabase
    .from('profiles')
    .select('company_id, role')
    .eq('id', user!.id)
    .single() as any

  // Build query - superuser/admin/editor see all prices, vendors see only their own
  let query = supabase.from('price_table').select(`
    id,
    price,
    vendor_code,
    customer_code,
    wa_code_id,
    wa_codes(wa_code, wa_description)
  `)

  if (profile?.role === 'vendor' && profile?.company_id) {
    query = query.eq('vendor_id', profile.company_id)
  }

  const { data: prices } = await query as any

  return (
    <div className="p-8">
      <div className="mb-8">
        <h1 className="text-3xl font-bold text-gray-900">Price Table</h1>
        <p className="text-gray-600 mt-2">Manage your pricing for WA codes</p>
      </div>

      {/* Pricing Table */}
      <div className="bg-white rounded-lg shadow overflow-hidden">
        <table className="w-full">
          <thead className="bg-gray-50 border-b border-gray-200">
            <tr>
              <th className="px-6 py-3 text-left text-sm font-semibold text-gray-900">
                WA Code
              </th>
              <th className="px-6 py-3 text-left text-sm font-semibold text-gray-900">
                Description
              </th>
              <th className="px-6 py-3 text-left text-sm font-semibold text-gray-900">
                Vendor Code
              </th>
              <th className="px-6 py-3 text-left text-sm font-semibold text-gray-900">
                Price
              </th>
              <th className="px-6 py-3 text-right text-sm font-semibold text-gray-900">
                Actions
              </th>
            </tr>
          </thead>
          <tbody>
            {!prices || prices.length === 0 ? (
              <tr>
                <td colSpan={5} className="px-6 py-8 text-center text-gray-500">
                  No pricing entries yet.
                </td>
              </tr>
            ) : (
              prices.map((row: any) => (
                <tr key={row.id} className="border-b border-gray-200 hover:bg-gray-50">
                  <td className="px-6 py-3 text-sm text-gray-900">
                    {row.wa_codes?.wa_code || '—'}
                  </td>
                  <td className="px-6 py-3 text-sm text-gray-900">
                    {row.wa_codes?.wa_description || '—'}
                  </td>
                  <td className="px-6 py-3 text-sm text-gray-900">
                    {row.vendor_code || '—'}
                  </td>
                  <td className="px-6 py-3 text-sm text-gray-900">
                    ${row.price.toFixed(2)}
                  </td>
                  <td className="px-6 py-3 text-right text-sm">
                    <button className="text-blue-600 hover:underline">Edit</button>
                  </td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </div>
  )
}
