"use client";

import { useMemo, useState } from "react";
import { useProductTaxonomyFilter } from "@/hooks/use-product-taxonomy-filter";
import { ProductTaxonomyButtons } from "@/components/ui/product-taxonomy-buttons";
import type { GwProductWithVendors } from "@/lib/data/catalog";

type Props = {
  products: GwProductWithVendors[];
};

export function ProductsClient({ products }: Props) {
  const filter = useProductTaxonomyFilter();
  const { selectedTypeIds, selectedCategoryIds, selectedGroupIds, isFiltered } = filter;
  const [expandedProductId, setExpandedProductId] = useState<string | null>(null);

  const filtered = useMemo(() => {
    return products.filter((p) => {
      if (selectedTypeIds.length > 0 && !selectedTypeIds.includes(p.typeId ?? "")) return false;
      if (selectedCategoryIds.length > 0 && !selectedCategoryIds.includes(p.categoryId ?? "")) return false;
      if (selectedGroupIds.length > 0 && !selectedGroupIds.includes(p.groupId ?? "")) return false;
      return true;
    });
  }, [products, selectedTypeIds, selectedCategoryIds, selectedGroupIds]);

  return (
    <>
      <div className="mt-5 min-h-28 rounded-xl border border-border/80 bg-card px-4 py-4 shadow-sm">
        <ProductTaxonomyButtons filter={filter} />
      </div>

      <p className="mt-3 text-xs text-muted-foreground">
        {isFiltered ? (
          `${filtered.length} of ${products.length} products`
        ) : (
          `${products.length} products`
        )}
      </p>

      <div className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {filtered.length === 0 ? (
          <article className="rounded-xl border p-4 text-sm text-muted-foreground">
            {isFiltered
              ? "No products match the selected filters."
              : "No products visible for this user."}
          </article>
        ) : (
          filtered.map((product) => (
            <article key={product.id} className="rounded-xl border bg-card p-4">
              <h2 className="font-medium">{product.name}</h2>
              <p className="mt-1 text-sm text-muted-foreground">
                Brand: {product.brand || "-"}
              </p>
              <p className="text-sm text-muted-foreground">
                Manufacturer: {product.manufacturer || "-"}
              </p>

              {/* Vendor count badge */}
              <div className="mt-3 flex flex-wrap gap-2">
                {product.vendorCount > 0 ? (
                  <button
                    onClick={() =>
                      setExpandedProductId(
                        expandedProductId === product.id ? null : product.id,
                      )
                    }
                    className="rounded-full bg-emerald-100 px-2 py-1 text-xs font-medium text-emerald-700 hover:bg-emerald-200 transition-colors"
                  >
                    {product.vendorCount} {product.vendorCount === 1 ? "vendor" : "vendors"}
                  </button>
                ) : (
                  <span className="rounded-full bg-secondary px-2 py-1 text-xs text-muted-foreground">
                    No vendors
                  </span>
                )}

                <span
                  className={`rounded-full px-2 py-1 text-xs ${
                    product.canManage
                      ? "bg-blue-100 text-blue-700"
                      : "bg-secondary text-muted-foreground"
                  }`}
                >
                  {product.canManage ? "Can manage" : "View only"}
                </span>
              </div>

              {/* Expanded vendor list */}
              {expandedProductId === product.id && product.vendorCount > 0 && (
                <div className="mt-4 space-y-2 border-t border-border/40 pt-3">
                  {product.vendors.map((vendor) => (
                    <div key={vendor.vendorId} className="text-xs">
                      <div className="font-medium">
                        {vendor.hideVendor ? "Vendor hidden" : vendor.vendorName}
                      </div>
                      {vendor.vendorCode && (
                        <div className="text-muted-foreground">Code: {vendor.vendorCode}</div>
                      )}
                      {vendor.salePrice !== null && (
                        <div className="text-muted-foreground">
                          Price: ${vendor.salePrice.toFixed(2)}
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              )}
            </article>
          ))
        )}
      </div>
    </>
  );
}
