'use client'

import { useState } from 'react'
import Link from 'next/link'

export default function ProductsClient({ products }: { products: any[] }) {
  const [selectedProduct, setSelectedProduct] = useState<any>(null)

  if (!products || products.length === 0) {
    return (
      <div className="flex flex-col items-center justify-center py-16">
        <p className="text-gray-500 text-lg mb-4">No products yet.</p>
        <Link
          href="/vendor/products/new"
          className="px-6 py-2 bg-blue-600 text-white rounded-lg hover:bg-blue-700"
        >
          Add your first product
        </Link>
      </div>
    )
  }

  const renderFieldValue = (value: any) => {
    if (value === null || value === undefined || value === '') return '—'
    if (typeof value === 'boolean') return value ? 'Yes' : 'No'
    if (typeof value === 'object') return JSON.stringify(value)
    return String(value)
  }

  return (
    <>
      {/* Products Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
        {products.map((product: any) => {
          const gw = product.gw_products
          const dn = gw?.dn_secondary
            ? `${gw.dn_primary}-${gw.dn_secondary}`
            : gw?.dn_primary
            ? `DN${gw.dn_primary}`
            : null
          const taxonomy = [
            gw?.product_types?.display,
            gw?.product_categories?.display,
            gw?.product_groups?.display
          ].filter(Boolean).join(' / ')

          return (
            <button
              key={product.id}
              onClick={() => setSelectedProduct(product)}
              className="bg-white rounded-lg shadow hover:shadow-lg transition text-left p-6 border border-gray-200 hover:border-blue-300"
            >
              <div className="mb-4">
                <h3 className="text-lg font-bold text-gray-900 truncate">
                  {product.vendor_code || '—'}
                </h3>
                <p className="text-sm text-gray-500 mt-1">{gw?.name}</p>
              </div>

              <div className="space-y-2 text-sm">
                <div>
                  <span className="text-gray-600">Listing:</span>
                  <span className="ml-2 font-medium text-gray-900">{product.listing || '—'}</span>
                </div>
                {taxonomy && (
                  <div>
                    <span className="text-gray-600">Type:</span>
                    <span className="ml-2 font-medium text-gray-900">{taxonomy}</span>
                  </div>
                )}
                {dn && (
                  <div>
                    <span className="text-gray-600">DN:</span>
                    <span className="ml-2 font-medium text-gray-900">{dn}</span>
                  </div>
                )}
                {product.sale_price_per_unit && (
                  <div>
                    <span className="text-gray-600">Price:</span>
                    <span className="ml-2 font-medium text-gray-900">
                      ${product.sale_price_per_unit.toFixed(2)}
                    </span>
                  </div>
                )}
              </div>

              <button className="mt-4 w-full py-2 text-blue-600 hover:bg-blue-50 rounded text-sm font-medium">
                View Details
              </button>
            </button>
          )
        })}
      </div>

      {/* Detail Modal */}
      {selectedProduct && (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center p-4 z-50">
          <div className="bg-white rounded-lg shadow-xl max-w-4xl w-full max-h-[90vh] overflow-y-auto">
            {/* Modal Header */}
            <div className="sticky top-0 bg-white border-b border-gray-200 p-6 flex justify-between items-start">
              <div>
                <h2 className="text-2xl font-bold text-gray-900">
                  {selectedProduct.vendor_code || 'Product'}
                </h2>
                <p className="text-gray-600 mt-1">{selectedProduct.gw_products?.name}</p>
              </div>
              <button
                onClick={() => setSelectedProduct(null)}
                className="text-gray-400 hover:text-gray-600 text-2xl leading-none"
              >
                ×
              </button>
            </div>

            {/* Modal Content */}
            <div className="p-6 space-y-8">
              {/* Vendor Product Fields */}
              <div>
                <h3 className="text-lg font-semibold text-gray-900 mb-4 pb-2 border-b border-gray-200">
                  Vendor Product Information
                </h3>
                <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                  {[
                    { label: 'Vendor Code', value: selectedProduct.vendor_code },
                    { label: 'Listing', value: selectedProduct.listing },
                    { label: 'Sale Price', value: selectedProduct.sale_price_per_unit ? `$${selectedProduct.sale_price_per_unit.toFixed(2)}` : null },
                    { label: 'Sale Qty', value: selectedProduct.sale_qty },
                    { label: 'Sale Type', value: selectedProduct.sale_type },
                    { label: 'MOQ', value: selectedProduct.moq },
                    { label: 'Qty Split', value: selectedProduct.qty_split },
                    { label: 'Bolts Qty', value: selectedProduct.bolts_qty },
                    { label: 'Bolts/Nuts', value: selectedProduct.bolts_nuts },
                    { label: 'Country of Origin', value: selectedProduct.country_of_origin },
                    { label: 'Hide Vendor', value: selectedProduct.hide_vendor },
                    { label: 'Clearance', value: selectedProduct.clearance },
                  ].map((field) =>
                    field.value !== null && field.value !== undefined && field.value !== '' ? (
                      <div key={field.label}>
                        <label className="block text-sm font-medium text-gray-700 mb-1">
                          {field.label}
                        </label>
                        <p className="text-gray-900">{renderFieldValue(field.value)}</p>
                      </div>
                    ) : null
                  )}
                </div>
                {selectedProduct.comments && (
                  <div className="mt-4">
                    <label className="block text-sm font-medium text-gray-700 mb-1">
                      Comments
                    </label>
                    <p className="text-gray-900 whitespace-pre-wrap">{selectedProduct.comments}</p>
                  </div>
                )}
              </div>

              {/* GW Product Fields */}
              {selectedProduct.gw_products && (
                <div>
                  <h3 className="text-lg font-semibold text-gray-900 mb-4 pb-2 border-b border-gray-200">
                    Product Details
                  </h3>
                  <div className="space-y-6">
                    {/* Basic Info */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Basic Information</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'Name', value: selectedProduct.gw_products.name },
                          { label: 'Brand', value: selectedProduct.gw_products.brand },
                          { label: 'Manufacturer', value: selectedProduct.gw_products.manufacturer },
                          { label: 'Family', value: selectedProduct.gw_products.family },
                          { label: 'Sort', value: selectedProduct.gw_products.sort },
                          { label: 'Description', value: selectedProduct.gw_products.description },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {/* Classification */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Classification</h4>
                      <div className="grid grid-cols-3 gap-4">
                        <div>
                          <label className="block text-sm font-medium text-gray-600 mb-1">Type</label>
                          <p className="text-gray-900 text-sm">
                            {selectedProduct.gw_products?.product_types?.display || '—'}
                          </p>
                        </div>
                        <div>
                          <label className="block text-sm font-medium text-gray-600 mb-1">Category</label>
                          <p className="text-gray-900 text-sm">
                            {selectedProduct.gw_products?.product_categories?.display || '—'}
                          </p>
                        </div>
                        <div>
                          <label className="block text-sm font-medium text-gray-600 mb-1">Group</label>
                          <p className="text-gray-900 text-sm">
                            {selectedProduct.gw_products?.product_groups?.display || '—'}
                          </p>
                        </div>
                      </div>
                    </div>

                    {/* Sizing */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Sizing</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'DN Primary', value: selectedProduct.gw_products.dn_primary ? `DN${selectedProduct.gw_products.dn_primary}` : null },
                          { label: 'DN Secondary', value: selectedProduct.gw_products.dn_secondary ? `DN${selectedProduct.gw_products.dn_secondary}` : null },
                          { label: 'OD (mm)', value: selectedProduct.gw_products.od_mm },
                          { label: 'OD Start', value: selectedProduct.gw_products.od_start },
                          { label: 'OD End', value: selectedProduct.gw_products.od_end },
                          { label: 'OD Start 2', value: selectedProduct.gw_products.od_start2 },
                          { label: 'OD End 2', value: selectedProduct.gw_products.od_end2 },
                          { label: 'Offtake DN', value: selectedProduct.gw_products.offtake_dn ? `DN${selectedProduct.gw_products.offtake_dn}` : null },
                          { label: 'Offtake (mm)', value: selectedProduct.gw_products.offtake_mm },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {/* Dimensions & Specs */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Specifications</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'Length (mm)', value: selectedProduct.gw_products.length_mm },
                          { label: 'Weight (kg)', value: selectedProduct.gw_products.weight_kg },
                          { label: 'Turns to Close', value: selectedProduct.gw_products.turns_to_close },
                          { label: 'Range', value: selectedProduct.gw_products.range },
                          { label: 'Range 1 Min', value: selectedProduct.gw_products.range1_min },
                          { label: 'Range 1 Max', value: selectedProduct.gw_products.range1_max },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {/* Spec Values */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Material & Construction</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'Material', value: selectedProduct.gw_products.material },
                          { label: 'Pressure', value: selectedProduct.gw_products.pressure },
                          { label: 'Seat', value: selectedProduct.gw_products.seat },
                          { label: 'Seal', value: selectedProduct.gw_products.seal },
                          { label: 'Stem', value: selectedProduct.gw_products.stem },
                          { label: 'Disc', value: selectedProduct.gw_products.disc },
                          { label: 'Wedge', value: selectedProduct.gw_products.wedge },
                          { label: 'Closure', value: selectedProduct.gw_products.closure },
                          { label: 'Bypass', value: selectedProduct.gw_products.bypass },
                          { label: 'Barrel', value: selectedProduct.gw_products.barrel },
                          { label: 'Coating', value: selectedProduct.gw_products.coating },
                          { label: 'Liner', value: selectedProduct.gw_products.liner },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {/* Flanges & Connections */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Flanges & Connections</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'End Type', value: selectedProduct.gw_products.end_type },
                          { label: 'Flange Type', value: selectedProduct.gw_products.flange_type },
                          { label: 'Flanges', value: selectedProduct.gw_products.flanges },
                          { label: 'Offset Type', value: selectedProduct.gw_products.offset_type },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {/* Other Specs */}
                    <div>
                      <h4 className="font-medium text-gray-900 mb-3">Other Details</h4>
                      <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
                        {[
                          { label: 'Gaskets', value: selectedProduct.gw_products.gaskets },
                          { label: 'Bolts/Nuts', value: selectedProduct.gw_products.bolts_nuts },
                          { label: 'Sale Type', value: selectedProduct.gw_products.sale_type },
                          { label: 'Standard', value: selectedProduct.gw_products.standard },
                          { label: 'Top Mount', value: selectedProduct.gw_products.top_mount },
                          { label: 'Angle', value: selectedProduct.gw_products.angle },
                          { label: 'Condition', value: selectedProduct.gw_products.condition },
                          { label: 'Location', value: selectedProduct.gw_products.location },
                        ].map((field) =>
                          field.value ? (
                            <div key={field.label}>
                              <label className="block text-sm font-medium text-gray-600 mb-1">
                                {field.label}
                              </label>
                              <p className="text-gray-900 text-sm">{renderFieldValue(field.value)}</p>
                            </div>
                          ) : null
                        )}
                      </div>
                    </div>

                    {selectedProduct.gw_products.comments && (
                      <div>
                        <label className="block text-sm font-medium text-gray-700 mb-1">
                          Product Comments
                        </label>
                        <p className="text-gray-900 whitespace-pre-wrap">{selectedProduct.gw_products.comments}</p>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </div>

            {/* Modal Footer */}
            <div className="sticky bottom-0 bg-gray-50 border-t border-gray-200 p-6 flex gap-3">
              <Link
                href={`/vendor/products/${selectedProduct.id}`}
                className="flex-1 py-2 bg-blue-600 text-white rounded-lg hover:bg-blue-700 text-center font-medium"
              >
                Edit Product
              </Link>
              <button
                onClick={() => setSelectedProduct(null)}
                className="px-6 py-2 border border-gray-300 text-gray-900 rounded-lg hover:bg-gray-50 font-medium"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  )
}
