import { createClient } from '@/lib/supabase/server'
import WaCodesClient from './wa-codes-client'

export default async function WaCodesPage() {
  const supabase = createClient()

  const { data: { user } } = await supabase.auth.getUser()

  const { data: profile } = await supabase
    .from('profiles')
    .select('role, company_id')
    .eq('id', user!.id)
    .single()

  const { data: waCodes, error } = await supabase
    .from('wa_codes')
    .select(`
      id, wa_code, wa_description, is_critical, water_authority_id, product_id,
      linked_product:products!product_id (
        id, name, listing,
        dn_primary, dn_secondary, od_mm, od_start, od_end,
        offtake_dn, offtake_mm, length_mm, weight_kg,
        pressure, end_type, material, coating, liner, seat, seal,
        disc, wedge, closure, bypass, barrel, stem, flanges, flange_type,
        offset_type, top_mount, angle, condition, location, sale_type,
        standard, bolts_nuts, gaskets, sort, brand, manufacturer,
        family, description, comments,
        type_id, category_id, group_id,
        product_types ( display ),
        product_categories ( display ),
        product_groups ( display )
      )
    `)
    .order('wa_code', { ascending: true })

  if (error) {
    return (
      <div className="p-8">
        <div className="bg-red-50 border border-red-200 rounded-lg p-4">
          <h2 className="text-sm font-semibold text-red-800 mb-1">Error loading WA codes</h2>
          <p className="text-sm text-red-600">{error.message}</p>
        </div>
      </div>
    )
  }

  return (
    <div className="p-8">
      <div className="mb-6">
        <h1 className="text-2xl font-bold text-gray-900">WA Codes</h1>
        <p className="text-sm text-gray-500 mt-1">
          {waCodes?.length ?? 0} codes
          {profile?.role === 'superuser' ? ' — all water authorities' : ''}
        </p>
      </div>

      <WaCodesClient waCodes={waCodes ?? []} isSuperuser={profile?.role === 'superuser'} />
    </div>
  )
}
