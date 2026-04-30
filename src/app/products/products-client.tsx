'use client'

import { useState, useMemo } from 'react'
import type { ReactNode } from 'react'

type Taxonomy = { display: string } | null

type GwProduct = {
  id: string
  name: string
  listing: number | null
  dn_primary: number | null
  dn_secondary: number | null
  od_mm: number | null
  od_start: number | null
  od_end: number | null
  od_start2: number | null
  od_end2: number | null
  offtake_dn: number | null
  offtake_mm: number | null
  length_mm: number | null
  weight_kg: number | null
  turns_to_close: number | null
  range: string | null
  range1_min: number | null
  range1_max: number | null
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
  product_types: Taxonomy
  product_categories: Taxonomy
  product_groups: Taxonomy
}

const TYPE_COLOURS: Record<string, string> = {
  Valve: 'bg-blue-100 text-blue-800',
  Fitting: 'bg-emerald-100 text-emerald-800',
  Pipe: 'bg-purple-100 text-purple-800',
  Coupling: 'bg-orange-100 text-orange-800',
  Clamp: 'bg-red-100 text-red-800',
  Brassware: 'bg-yellow-100 text-yellow-800',
  'Service Connection': 'bg-teal-100 text-teal-800',
  Pump: 'bg-indigo-100 text-indigo-800',
  Streetware: 'bg-gray-100 text-gray-700',
}

const PAGE_SIZE = 24

function formatDn(p: GwProduct): string | null {
  if (p.dn_primary && p.dn_secondary) return `DN${p.dn_primary} × DN${p.dn_secondary}`
  if (p.dn_primary) return `DN${p.dn_primary}`
  return null
}

function formatOd(p: GwProduct): string | null {
  if (p.od_mm) return `OD ${p.od_mm} mm`
  if (p.od_start && p.od_end) return `OD ${p.od_start}–${p.od_end} mm`
  return null
}

function SpecChip({ label }: { label: string }) {
  return (
    <span className="inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-gray-100 text-gray-700">
      {label}
    </span>
  )
}

function ProductCard({ product, onClick }: { product: GwProduct; onClick: () => void }) {
  const typeName = product.product_types?.display ?? ''
  const categoryName = product.product_categories?.display
  const groupName = product.product_groups?.display
  const typeColour = TYPE_COLOURS[typeName] ?? 'bg-gray-100 text-gray-700'
  const dn = formatDn(product)
  const od = formatOd(product)

  return (
    <button
      onClick={onClick}
      className="bg-white rounded-xl border border-gray-200 hover:border-blue-300 hover:shadow-md transition-all text-left p-5 flex flex-col gap-3 group w-full"
    >
      {/* Type badge */}
      <div className="flex items-start justify-between gap-2">
        {typeName && (
          <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold ${typeColour}`}>
            {typeName}
          </span>
        )}
        {product.listing && (
          <span className="text-xs text-gray-400 font-mono shrink-0">{product.listing}</span>
        )}
      </div>

      {/* Name */}
      <div>
        <p className="text-sm font-semibold text-gray-900 line-clamp-2 leading-snug group-hover:text-blue-700 transition-colors">
          {product.name}
        </p>
        {(categoryName || groupName) && (
          <p className="text-xs text-gray-500 mt-1">
            {[categoryName, groupName].filter(Boolean).join(' › ')}
          </p>
        )}
      </div>

      {/* Size + key specs */}
      <div className="flex flex-wrap gap-1.5 mt-auto">
        {dn && <SpecChip label={dn} />}
        {od && !dn && <SpecChip label={od} />}
        {product.pressure && <SpecChip label={product.pressure} />}
        {product.end_type && <SpecChip label={product.end_type} />}
        {product.material && <SpecChip label={product.material} />}
      </div>

      <span className="text-xs font-medium text-blue-600 group-hover:underline">
        View details
      </span>
    </button>
  )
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

function DetailSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div>
      <h4 className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-3 pb-1.5 border-b border-gray-100">
        {title}
      </h4>
      <dl className="grid grid-cols-2 md:grid-cols-3 gap-x-6 gap-y-4">
        {children}
      </dl>
    </div>
  )
}

function ProductModal({ product, onClose }: { product: GwProduct; onClose: () => void }) {
  const typeName = product.product_types?.display ?? ''
  const categoryName = product.product_categories?.display
  const groupName = product.product_groups?.display
  const typeColour = TYPE_COLOURS[typeName] ?? 'bg-gray-100 text-gray-700'
  const dn = formatDn(product)
  const od = formatOd(product)

  const hasSizing = dn || od || product.od_start || product.offtake_dn || product.offtake_mm || product.length_mm || product.weight_kg || product.turns_to_close
  const hasSpec = product.pressure || product.material || product.end_type || product.seat || product.seal || product.disc || product.wedge || product.closure || product.bypass || product.barrel || product.stem || product.coating || product.liner
  const hasFlanges = product.flanges || product.flange_type || product.offset_type || product.gaskets || product.bolts_nuts
  const hasOther = product.top_mount || product.angle || product.condition || product.location || product.sale_type || product.standard

  return (
    <div
      className="fixed inset-0 bg-black/40 flex items-center justify-center p-4 z-50"
      onClick={(e) => { if (e.target === e.currentTarget) onClose() }}
    >
      <div className="bg-white rounded-2xl shadow-2xl w-full max-w-3xl max-h-[90vh] flex flex-col">
        {/* Header */}
        <div className="px-6 py-5 border-b border-gray-100 flex items-start justify-between gap-4 shrink-0">
          <div className="min-w-0">
            {typeName && (
              <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold mb-2 ${typeColour}`}>
                {typeName}
              </span>
            )}
            <h2 className="text-lg font-bold text-gray-900 leading-snug">{product.name}</h2>
            {(categoryName || groupName) && (
              <p className="text-sm text-gray-500 mt-0.5">
                {[categoryName, groupName].filter(Boolean).join(' › ')}
              </p>
            )}
          </div>
          <button
            onClick={onClose}
            className="text-gray-400 hover:text-gray-600 text-2xl leading-none shrink-0 mt-0.5"
            aria-label="Close"
          >
            ×
          </button>
        </div>

        {/* Scrollable body */}
        <div className="overflow-y-auto p-6 space-y-6">
          {/* Identity */}
          <DetailSection title="Product">
            <DetailRow label="Listing" value={product.listing} />
            <DetailRow label="Brand" value={product.brand} />
            <DetailRow label="Manufacturer" value={product.manufacturer} />
            <DetailRow label="Family" value={product.family} />
            <DetailRow label="Sort" value={product.sort} />
          </DetailSection>

          {/* Sizing */}
          {hasSizing && (
            <DetailSection title="Sizing">
              <DetailRow label="DN Primary" value={product.dn_primary ? `DN${product.dn_primary}` : null} />
              <DetailRow label="DN Secondary" value={product.dn_secondary ? `DN${product.dn_secondary}` : null} />
              <DetailRow label="OD (mm)" value={product.od_mm} />
              <DetailRow label="OD Range" value={product.od_start && product.od_end ? `${product.od_start}–${product.od_end} mm` : null} />
              <DetailRow label="OD Range 2" value={product.od_start2 && product.od_end2 ? `${product.od_start2}–${product.od_end2} mm` : null} />
              <DetailRow label="Offtake DN" value={product.offtake_dn ? `DN${product.offtake_dn}` : null} />
              <DetailRow label="Offtake OD" value={product.offtake_mm ? `${product.offtake_mm} mm` : null} />
              <DetailRow label="Length" value={product.length_mm ? `${product.length_mm} mm` : null} />
              <DetailRow label="Weight" value={product.weight_kg ? `${product.weight_kg} kg` : null} />
              <DetailRow label="Turns to Close" value={product.turns_to_close} />
              <DetailRow label="Range" value={product.range} />
            </DetailSection>
          )}

          {/* Specification */}
          {hasSpec && (
            <DetailSection title="Specification">
              <DetailRow label="Pressure" value={product.pressure} />
              <DetailRow label="Material" value={product.material} />
              <DetailRow label="End Type" value={product.end_type} />
              <DetailRow label="Seat" value={product.seat} />
              <DetailRow label="Seal" value={product.seal} />
              <DetailRow label="Disc" value={product.disc} />
              <DetailRow label="Wedge" value={product.wedge} />
              <DetailRow label="Closure" value={product.closure} />
              <DetailRow label="Bypass" value={product.bypass} />
              <DetailRow label="Barrel" value={product.barrel} />
              <DetailRow label="Stem" value={product.stem} />
              <DetailRow label="Coating" value={product.coating} />
              <DetailRow label="Liner" value={product.liner} />
            </DetailSection>
          )}

          {/* Flanges */}
          {hasFlanges && (
            <DetailSection title="Flanges & Connections">
              <DetailRow label="Flanges" value={product.flanges} />
              <DetailRow label="Flange Type" value={product.flange_type} />
              <DetailRow label="Offset Type" value={product.offset_type} />
              <DetailRow label="Gaskets" value={product.gaskets} />
              <DetailRow label="Bolts / Nuts" value={product.bolts_nuts} />
            </DetailSection>
          )}

          {/* Other */}
          {hasOther && (
            <DetailSection title="Other Details">
              <DetailRow label="Standard" value={product.standard} />
              <DetailRow label="Sale Type" value={product.sale_type} />
              <DetailRow label="Top Mount" value={product.top_mount} />
              <DetailRow label="Angle" value={product.angle} />
              <DetailRow label="Condition" value={product.condition} />
              <DetailRow label="Location" value={product.location} />
            </DetailSection>
          )}

          {product.description && (
            <div>
              <h4 className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-2">Description</h4>
              <p className="text-sm text-gray-700 whitespace-pre-wrap">{product.description}</p>
            </div>
          )}

          {product.comments && (
            <div>
              <h4 className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-2">Notes</h4>
              <p className="text-sm text-gray-700 whitespace-pre-wrap">{product.comments}</p>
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

export default function ProductsClient({ products }: { products: GwProduct[] }) {
  const [selectedTypeId, setSelectedTypeId] = useState<string | null>(null)
  const [selectedCategoryId, setSelectedCategoryId] = useState<string | null>(null)
  const [selectedGroupId, setSelectedGroupId] = useState<string | null>(null)
  const [search, setSearch] = useState('')
  const [page, setPage] = useState(0)
  const [selected, setSelected] = useState<GwProduct | null>(null)

  const types = useMemo(() => {
    const seen = new Set<string>()
    return products
      .filter(p => p.type_id && p.product_types?.display)
      .map(p => ({ id: p.type_id!, display: p.product_types!.display }))
      .filter(t => seen.has(t.id) ? false : (seen.add(t.id), true))
      .sort((a, b) => a.display.localeCompare(b.display))
  }, [products])

  const categories = useMemo(() => {
    if (!selectedTypeId) return []
    const seen = new Set<string>()
    return products
      .filter(p => p.type_id === selectedTypeId && p.category_id && p.product_categories?.display)
      .map(p => ({ id: p.category_id!, display: p.product_categories!.display }))
      .filter(c => seen.has(c.id) ? false : (seen.add(c.id), true))
      .sort((a, b) => a.display.localeCompare(b.display))
  }, [products, selectedTypeId])

  const groups = useMemo(() => {
    if (!selectedCategoryId) return []
    const seen = new Set<string>()
    return products
      .filter(p => p.category_id === selectedCategoryId && p.group_id && p.product_groups?.display)
      .map(p => ({ id: p.group_id!, display: p.product_groups!.display }))
      .filter(g => seen.has(g.id) ? false : (seen.add(g.id), true))
      .sort((a, b) => a.display.localeCompare(b.display))
  }, [products, selectedCategoryId])

  const filtered = useMemo(() => {
    const q = search.toLowerCase().trim()
    return products.filter(p => {
      if (selectedTypeId && p.type_id !== selectedTypeId) return false
      if (selectedCategoryId && p.category_id !== selectedCategoryId) return false
      if (selectedGroupId && p.group_id !== selectedGroupId) return false
      if (q) {
        return (
          p.name.toLowerCase().includes(q) ||
          String(p.listing ?? '').includes(q)
        )
      }
      return true
    })
  }, [products, selectedTypeId, selectedCategoryId, selectedGroupId, search])

  const totalPages = Math.ceil(filtered.length / PAGE_SIZE)
  const paginated = filtered.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE)

  function selectType(id: string | null) {
    setSelectedTypeId(id)
    setSelectedCategoryId(null)
    setSelectedGroupId(null)
    setPage(0)
  }

  function selectCategory(id: string | null) {
    setSelectedCategoryId(id)
    setSelectedGroupId(null)
    setPage(0)
  }

  function selectGroup(id: string | null) {
    setSelectedGroupId(id)
    setPage(0)
  }

  function handleSearch(value: string) {
    setSearch(value)
    setPage(0)
  }

  return (
    <>
      <div className="flex gap-6">
        {/* Filter sidebar */}
        <aside className="w-56 shrink-0">
          {/* Search */}
          <div className="mb-5">
            <input
              type="text"
              placeholder="Search products…"
              value={search}
              onChange={e => handleSearch(e.target.value)}
              className="w-full px-3 py-2 text-sm border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500 focus:border-transparent bg-white"
            />
          </div>

          {/* Type filter */}
          <div className="mb-5">
            <p className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-2">Type</p>
            <ul className="space-y-0.5">
              <li>
                <button
                  onClick={() => selectType(null)}
                  className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${!selectedTypeId ? 'bg-blue-600 text-white font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                >
                  All types
                </button>
              </li>
              {types.map(t => (
                <li key={t.id}>
                  <button
                    onClick={() => selectType(t.id)}
                    className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${selectedTypeId === t.id ? 'bg-blue-600 text-white font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                  >
                    {t.display}
                  </button>
                </li>
              ))}
            </ul>
          </div>

          {/* Category filter — appears after type selected */}
          {categories.length > 0 && (
            <div className="mb-5">
              <p className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-2">Category</p>
              <ul className="space-y-0.5">
                <li>
                  <button
                    onClick={() => selectCategory(null)}
                    className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${!selectedCategoryId ? 'bg-blue-50 text-blue-700 font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                  >
                    All categories
                  </button>
                </li>
                {categories.map(c => (
                  <li key={c.id}>
                    <button
                      onClick={() => selectCategory(c.id)}
                      className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${selectedCategoryId === c.id ? 'bg-blue-50 text-blue-700 font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                    >
                      {c.display}
                    </button>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {/* Group filter — appears after category selected */}
          {groups.length > 0 && (
            <div className="mb-5">
              <p className="text-xs font-semibold text-gray-500 uppercase tracking-wider mb-2">Group</p>
              <ul className="space-y-0.5">
                <li>
                  <button
                    onClick={() => selectGroup(null)}
                    className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${!selectedGroupId ? 'bg-blue-50 text-blue-700 font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                  >
                    All groups
                  </button>
                </li>
                {groups.map(g => (
                  <li key={g.id}>
                    <button
                      onClick={() => selectGroup(g.id)}
                      className={`w-full text-left px-3 py-1.5 rounded-lg text-sm transition ${selectedGroupId === g.id ? 'bg-blue-50 text-blue-700 font-medium' : 'text-gray-700 hover:bg-gray-100'}`}
                    >
                      {g.display}
                    </button>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </aside>

        {/* Main product grid */}
        <div className="flex-1 min-w-0">
          {/* Result count + pagination top */}
          <div className="flex items-center justify-between mb-4">
            <p className="text-sm text-gray-600">
              {filtered.length === products.length
                ? `${products.length} products`
                : `${filtered.length} of ${products.length} products`}
            </p>
            {totalPages > 1 && (
              <div className="flex items-center gap-2 text-sm">
                <button
                  onClick={() => setPage(p => Math.max(0, p - 1))}
                  disabled={page === 0}
                  className="px-3 py-1 border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  ← Prev
                </button>
                <span className="text-gray-500">{page + 1} / {totalPages}</span>
                <button
                  onClick={() => setPage(p => Math.min(totalPages - 1, p + 1))}
                  disabled={page === totalPages - 1}
                  className="px-3 py-1 border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  Next →
                </button>
              </div>
            )}
          </div>

          {paginated.length === 0 ? (
            <div className="bg-white rounded-xl border border-gray-200 py-16 text-center">
              <p className="text-gray-500 text-sm">No products match your filters.</p>
              <button
                onClick={() => { selectType(null); setSearch('') }}
                className="mt-3 text-sm text-blue-600 hover:underline"
              >
                Clear filters
              </button>
            </div>
          ) : (
            <div className="grid grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
              {paginated.map(p => (
                <ProductCard key={p.id} product={p} onClick={() => setSelected(p)} />
              ))}
            </div>
          )}

          {/* Pagination bottom */}
          {totalPages > 1 && (
            <div className="flex items-center justify-center gap-2 mt-6 text-sm">
              <button
                onClick={() => setPage(p => Math.max(0, p - 1))}
                disabled={page === 0}
                className="px-4 py-2 border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition"
              >
                ← Previous
              </button>
              <span className="text-gray-500 px-2">{page + 1} of {totalPages}</span>
              <button
                onClick={() => setPage(p => Math.min(totalPages - 1, p + 1))}
                disabled={page === totalPages - 1}
                className="px-4 py-2 border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition"
              >
                Next →
              </button>
            </div>
          )}
        </div>
      </div>

      {/* Detail modal */}
      {selected && (
        <ProductModal product={selected} onClose={() => setSelected(null)} />
      )}
    </>
  )
}
