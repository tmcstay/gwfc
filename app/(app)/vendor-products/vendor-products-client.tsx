"use client";

import { useMemo, useState } from "react";
import type { VendorProductRow } from "@/lib/data/catalog";
import { Button } from "@/components/ui/button";

type Props = {
  products: VendorProductRow[];
};

export function VendorProductsClient({ products }: Props) {
  const [vendorFilter, setVendorFilter] = useState<string>("");
  const [clearanceOnly, setClearanceOnly] = useState(false);

  // Get unique vendor names for dropdown
  const uniqueVendors = useMemo(() => {
    const vendors = new Set(products.map((p) => p.vendorName));
    return Array.from(vendors).sort();
  }, [products]);

  // Filter products
  const filtered = useMemo(() => {
    return products.filter((p) => {
      if (vendorFilter && p.vendorName !== vendorFilter) return false;
      if (clearanceOnly && !p.clearance) return false;
      return true;
    });
  }, [products, vendorFilter, clearanceOnly]);

  return (
    <>
      {/* Filter Bar */}
      <div className="mt-5 rounded-xl border border-border/80 bg-card px-4 py-4 shadow-sm">
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:gap-4">
          <div className="flex-1">
            <label htmlFor="vendor-select" className="block text-xs font-medium text-muted-foreground mb-1">
              Filter by Vendor
            </label>
            <select
              id="vendor-select"
              value={vendorFilter}
              onChange={(e) => setVendorFilter(e.target.value)}
              className="w-full rounded border border-border/60 bg-background px-3 py-2 text-sm"
            >
              <option value="">All Vendors</option>
              {uniqueVendors.map((vendor) => (
                <option key={vendor} value={vendor}>
                  {vendor}
                </option>
              ))}
            </select>
          </div>

          <div className="flex items-end gap-2">
            <label className="flex items-center gap-2 text-sm">
              <input
                type="checkbox"
                checked={clearanceOnly}
                onChange={(e) => setClearanceOnly(e.target.checked)}
                className="rounded border border-border/60"
              />
              <span>Clearance only</span>
            </label>

            {(vendorFilter || clearanceOnly) && (
              <Button
                variant="outline"
                size="sm"
                onClick={() => {
                  setVendorFilter("");
                  setClearanceOnly(false);
                }}
              >
                Clear filters
              </Button>
            )}
          </div>
        </div>
      </div>

      {/* Results count */}
      <p className="mt-3 text-xs text-muted-foreground">
        Showing <span className="font-medium">{filtered.length}</span> of{" "}
        <span className="font-medium">{products.length}</span> vendor products
      </p>

      {/* Table */}
      <div className="mt-4 max-h-[72vh] overflow-auto rounded-xl border border-border/60 shadow-sm">
        {filtered.length === 0 ? (
          <div className="p-6 text-center text-sm text-muted-foreground">
            {products.length === 0
              ? "No vendor products available for your account."
              : "No products match the selected filters."}
          </div>
        ) : (
          <table className="w-full min-w-[1000px] border-collapse text-sm">
            <thead>
              <tr className="sticky top-0 z-10 bg-muted/50 border-b border-border/60">
                <th className="border-r border-border/40 px-4 py-3 text-left font-medium">Vendor</th>
                <th className="border-r border-border/40 px-4 py-3 text-left font-medium">Vendor Code</th>
                <th className="border-r border-border/40 px-4 py-3 text-left font-medium">GW Product</th>
                <th className="border-r border-border/40 px-4 py-3 text-left font-medium">Type / Category / Group</th>
                <th className="border-r border-border/40 px-4 py-3 text-right font-medium">Price</th>
                <th className="px-4 py-3 text-center font-medium">Clearance</th>
              </tr>
            </thead>
            <tbody>
              {filtered.map((product, idx) => (
                <tr key={product.id} className={idx % 2 === 0 ? "bg-background" : "bg-muted/30"}>
                  <td className="border-r border-border/40 px-4 py-3">
                    <div>
                      <div className="font-medium">{product.vendorName}</div>
                      {product.hideVendor && (
                        <div className="text-xs text-muted-foreground">(hidden in WA view)</div>
                      )}
                    </div>
                  </td>
                  <td className="border-r border-border/40 px-4 py-3 text-muted-foreground">
                    {product.vendorCode || "—"}
                  </td>
                  <td className="border-r border-border/40 px-4 py-3 font-medium text-primary">
                    {product.gwProductName}
                  </td>
                  <td className="border-r border-border/40 px-4 py-3 text-muted-foreground">
                    {product.typeName && product.categoryName && product.groupName
                      ? `${product.typeName} / ${product.categoryName} / ${product.groupName}`
                      : "—"}
                  </td>
                  <td className="border-r border-border/40 px-4 py-3 text-right">
                    {product.salePrice !== null ? `$${product.salePrice.toFixed(2)}` : "—"}
                  </td>
                  <td className="px-4 py-3 text-center">
                    {product.clearance ? (
                      <span className="inline-block rounded-full bg-yellow-100 px-2 py-1 text-xs font-medium text-yellow-800">
                        Yes
                      </span>
                    ) : (
                      <span className="text-muted-foreground">—</span>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </>
  );
}
