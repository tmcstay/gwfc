'use client'

import { useState, useMemo } from 'react'

type LinkedProduct = {
  id: string
  name: string
  listing: number | null
  dn_primary: number | null
  dn_secondary: number | null
  od_mm: number | null
  od_start: number | null
  od_end: number | null
  offtake_dn: number | null
  offtake_mm: number | null
  length_mm: number | null
  weight_kg: number | null
  pressure: string | null
  end_type: string | null
  material: string | null
  coating: string | null
  liner: string | null
  seat: string | null
  seal: string | null
  disc: string | null
  wedge: string | null
  closure: string | null
  bypass: string | null
  barrel: string | null
  stem: string | null
  flanges: string | null
  flange_type: string | null
  offset_type: string | null
  top_mount: string | null
  angle: string | null
  condition: string | null
  location: string | null
  sale_type: string | null
  standard: string | null
  bolts_nuts: string | null
  gaskets: string | null
  sort: string | null
  brand: string | null
  manufacturer: string | null
  family: string | null
  description: string | null
  comments: string | null
  type_id: string | null
  category_id: string | null
  group_id: string | null
  product_types: { display: string } | null
  product_categories: { display: string } | null
  product_groups: { display: string } | null
} | null

type WaCode = {
  id: string
  wa_code: string
  wa_description: string | null
  is_critical: boolean
  water_authority_id: string
  product_id: string | null
  linked_product: LinkedProduct
}

function formatDn(p: NonNullable<LinkedProduct>): string | null {
  if (p.dn_primary && p.dn_secondary) return `DN${p.dn_primary} × DN${p.dn_secondary}`
  if (p.dn_primary) return `DN${p.dn_primary}`
  return null
}

function DetailRow({ label, value }: { label: string; value: string | number | null | undefined }) {
  if (value === null || value === undefined || value === '') return null
  return (
    <div>
      <dt className="text-xs font-medium text-gray-500 uppercase tracking-wide">{label}</dt>
      <dd className="mt-0.5 text-sm text-gray-900">{String(value)}</dd>
    </div>
  )
}

function ProductDetailPanel({ product }: { product: NonNullable<LinkedProduct> }) {
  const typeName = product.product_types?.display
  const categoryName = product.product_categories?.display
  const groupName = product.product_groups?.display
  const dn = formatDn(product)

  const hasSizing = dn || product.od_mm || product.od_start || product.offtake_dn || product.length_mm || product.weight_kg
  const hasSpec = product.pressure || product.material || product.end_type || product.seat || product.seal || product.disc || product.wedge || product.coating || product.liner
  const hasConstr = product.closure || product.bypass || product.barrel || product.stem || product.flanges || product.flange_type || product.gaskets || product.bolts_nuts

  return (
    <div className="mt-4 pt-4 border-t border-gray-100 space-y-5">
      <div>
        <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-1">Linked Product</p>
        <p className="text-sm font-semibold text-gray-900">{product.name}</p>
        {(typeName || categoryName || groupName) && (
          <p className="text-xs text-gray-500 mt-0.5">
            {[typeName, categoryName, groupName].filter(Boolean).join(' › ')}
          </p>
        )}
        {product.listing && (
          <p className="text-xs text-gray-400 mt-0.5 font-mono">Listing {product.listing}</p>
        )}
      </div>

      {hasSizing && (
        <div>
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-2">Sizing</p>
          <dl className="grid grid-cols-2 gap-x-4 gap-y-3">
            <DetailRow label="DN" value={dn} />
            <DetailRow label="OD" value={product.od_mm ? `${product.od_mm} mm` : null} />
            <DetailRow label="OD Range" value={product.od_start && product.od_end ? `${product.od_start}–${product.od_end} mm` : null} />
            <DetailRow label="Offtake DN" value={product.offtake_dn ? `DN${product.offtake_dn}` : null} />
            <DetailRow label="Offtake OD" value={product.offtake_mm ? `${product.offtake_mm} mm` : null} />
            <DetailRow label="Length" value={product.length_mm ? `${product.length_mm} mm` : null} />
            <DetailRow label="Weight" value={product.weight_kg ? `${product.weight_kg} kg` : null} />
          </dl>
        </div>
      )}

      {hasSpec && (
        <div>
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-2">Specification</p>
          <dl className="grid grid-cols-2 gap-x-4 gap-y-3">
            <DetailRow label="Pressure" value={product.pressure} />
            <DetailRow label="Material" value={product.material} />
            <DetailRow label="End Type" value={product.end_type} />
            <DetailRow label="Seat" value={product.seat} />
            <DetailRow label="Seal" value={product.seal} />
            <DetailRow label="Disc" value={product.disc} />
            <DetailRow label="Wedge" value={product.wedge} />
            <DetailRow label="Coating" value={product.coating} />
            <DetailRow label="Liner" value={product.liner} />
          </dl>
        </div>
      )}

      {hasConstr && (
        <div>
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-2">Construction</p>
          <dl className="grid grid-cols-2 gap-x-4 gap-y-3">
            <DetailRow label="Closure" value={product.closure} />
            <DetailRow label="Bypass" value={product.bypass} />
            <DetailRow label="Barrel" value={product.barrel} />
            <DetailRow label="Stem" value={product.stem} />
            <DetailRow label="Flanges" value={product.flanges} />
            <DetailRow label="Flange Type" value={product.flange_type} />
            <DetailRow label="Gaskets" value={product.gaskets} />
            <DetailRow label="Bolts / Nuts" value={product.bolts_nuts} />
          </dl>
        </div>
      )}

      {product.standard && (
        <div>
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-2">Other</p>
          <dl className="grid grid-cols-2 gap-x-4 gap-y-3">
            <DetailRow label="Standard" value={product.standard} />
            <DetailRow label="Sale Type" value={product.sale_type} />
            <DetailRow label="Condition" value={product.condition} />
            <DetailRow label="Location" value={product.location} />
          </dl>
        </div>
      )}

      {product.description && (
        <div>
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-1">Description</p>
          <p className="text-sm text-gray-700 whitespace-pre-wrap">{product.description}</p>
        </div>
      )}
    </div>
  )
}

function WaCodeModal({ waCode, onClose }: { waCode: WaCode; onClose: () => void }) {
  return (
    <div
      className="fixed inset-0 bg-black/40 flex items-center justify-center p-4 z-50"
      onClick={e => { if (e.target === e.currentTarget) onClose() }}
    >
      <div className="bg-white rounded-2xl shadow-2xl w-full max-w-xl max-h-[90vh] flex flex-col">
        {/* Header */}
        <div className="px-6 py-5 border-b border-gray-100 flex items-start justify-between gap-4 shrink-0">
          <div>
            <div className="flex items-center gap-2 mb-1">
              <span className="font-mono text-lg font-bold text-gray-900">{waCode.wa_code}</span>
              {waCode.is_critical && (
                <span className="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold bg-red-100 text-red-800">
                  Critical
                </span>
              )}
              {!waCode.product_id && (
                <span className="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold bg-gray-100 text-gray-600">
                  Unlinked
                </span>
              )}
            </div>
            {waCode.wa_description && (
              <p className="text-sm text-gray-600">{waCode.wa_description}</p>
            )}
          </div>
          <button
            onClick={onClose}
            className="text-gray-400 hover:text-gray-600 text-2xl leading-none shrink-0"
            aria-label="Close"
          >
            ×
          </button>
        </div>

        {/* Body */}
        <div className="overflow-y-auto px-6 py-5">
          {waCode.linked_product ? (
            <ProductDetailPanel product={waCode.linked_product} />
          ) : (
            <div className="py-8 text-center">
              <p className="text-sm text-gray-500">No product linked to this WA code yet.</p>
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="px-6 py-4 border-t border-gray-100 flex justify-end shrink-0">
          <button
            onClick={onClose}
            className="px-5 py-2 text-sm font-medium text-gray-700 border border-gray-300 rounded-lg hover:bg-gray-50 transition"
          >
            Close
          </button>
        </div>
      </div>
    </div>
  )
}

export default function WaCodesClient({
  waCodes,
  isSuperuser,
}: {
  waCodes: WaCode[]
  isSuperuser: boolean
}) {
  const [search, setSearch] = useState('')
  const [filterLinked, setFilterLinked] = useState<'all' | 'linked' | 'unlinked'>('all')
  const [filterCritical, setFilterCritical] = useState(false)
  const [selected, setSelected] = useState<WaCode | null>(null)

  const filtered = useMemo(() => {
    const q = search.toLowerCase().trim()
    return waCodes.filter(w => {
      if (filterCritical && !w.is_critical) return false
      if (filterLinked === 'linked' && !w.product_id) return false
      if (filterLinked === 'unlinked' && w.product_id) return false
      if (q) {
        return (
          w.wa_code.toLowerCase().includes(q) ||
          (w.wa_description ?? '').toLowerCase().includes(q) ||
          (w.linked_product?.name ?? '').toLowerCase().includes(q)
        )
      }
      return true
    })
  }, [waCodes, search, filterLinked, filterCritical])

  const linkedCount = waCodes.filter(w => w.product_id).length

  return (
    <>
      {/* Toolbar */}
      <div className="flex flex-wrap items-center gap-3 mb-5">
        <input
          type="text"
          placeholder="Search WA codes or descriptions…"
          value={search}
          onChange={e => setSearch(e.target.value)}
          className="flex-1 min-w-64 px-3 py-2 text-sm border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500 focus:border-transparent bg-white"
        />

        <select
          value={filterLinked}
          onChange={e => setFilterLinked(e.target.value as typeof filterLinked)}
          className="px-3 py-2 text-sm border border-gray-300 rounded-lg bg-white focus:outline-none focus:ring-2 focus:ring-blue-500"
        >
          <option value="all">All codes</option>
          <option value="linked">Linked only</option>
          <option value="unlinked">Unlinked only</option>
        </select>

        <label className="flex items-center gap-2 text-sm text-gray-700 cursor-pointer">
          <input
            type="checkbox"
            checked={filterCritical}
            onChange={e => setFilterCritical(e.target.checked)}
            className="rounded border-gray-300 text-blue-600 focus:ring-blue-500"
          />
          Critical only
        </label>

        <span className="text-sm text-gray-400 ml-auto">
          {filtered.length} of {waCodes.length} &nbsp;·&nbsp; {linkedCount} linked
        </span>
      </div>

      {/* Table */}
      <div className="bg-white rounded-xl border border-gray-200 overflow-hidden">
        <table className="w-full text-sm">
          <thead>
            <tr className="border-b border-gray-100 bg-gray-50">
              <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide">WA Code</th>
              <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide">Description</th>
              <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide">Linked Product</th>
              <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide">Size</th>
              <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide">Pressure</th>
              {isSuperuser && (
                <th className="text-left px-4 py-3 font-semibold text-gray-600 text-xs uppercase tracking-wide w-8"></th>
              )}
            </tr>
          </thead>
          <tbody className="divide-y divide-gray-100">
            {filtered.length === 0 ? (
              <tr>
                <td colSpan={isSuperuser ? 6 : 5} className="px-4 py-12 text-center text-sm text-gray-400">
                  No WA codes match your search.
                </td>
              </tr>
            ) : (
              filtered.map(waCode => {
                const p = waCode.linked_product
                const dn = p ? formatDn(p) : null
                const od = p?.od_mm ? `OD ${p.od_mm} mm` : null
                const size = dn ?? od
                const typeName = p?.product_types?.display
                const categoryName = p?.product_categories?.display

                return (
                  <tr
                    key={waCode.id}
                    onClick={() => setSelected(waCode)}
                    className="hover:bg-blue-50 cursor-pointer transition-colors"
                  >
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-2">
                        <span className="font-mono font-semibold text-gray-900">{waCode.wa_code}</span>
                        {waCode.is_critical && (
                          <span className="inline-flex items-center px-1.5 py-0.5 rounded text-xs font-semibold bg-red-100 text-red-700">
                            Critical
                          </span>
                        )}
                      </div>
                    </td>
                    <td className="px-4 py-3 text-gray-600 max-w-xs truncate">
                      {waCode.wa_description ?? <span className="text-gray-300">—</span>}
                    </td>
                    <td className="px-4 py-3">
                      {p ? (
                        <div>
                          <p className="text-gray-900 font-medium truncate max-w-xs">{p.name}</p>
                          {(typeName || categoryName) && (
                            <p className="text-xs text-gray-400 mt-0.5">
                              {[typeName, categoryName].filter(Boolean).join(' › ')}
                            </p>
                          )}
                        </div>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-gray-100 text-gray-500">
                          Unlinked
                        </span>
                      )}
                    </td>
                    <td className="px-4 py-3 text-gray-600 font-mono text-xs">
                      {size ?? <span className="text-gray-300">—</span>}
                    </td>
                    <td className="px-4 py-3 text-gray-600 text-xs">
                      {p?.pressure ?? <span className="text-gray-300">—</span>}
                    </td>
                    {isSuperuser && (
                      <td className="px-4 py-3">
                        <svg className="w-4 h-4 text-gray-300" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
                          <path strokeLinecap="round" strokeLinejoin="round" d="M9 5l7 7-7 7" />
                        </svg>
                      </td>
                    )}
                  </tr>
                )
              })
            )}
          </tbody>
        </table>
      </div>

      {/* Detail modal */}
      {selected && (
        <WaCodeModal waCode={selected} onClose={() => setSelected(null)} />
      )}
    </>
  )
}
