"use client";

import { cn } from "@/lib/utils";
import type { UseProductTaxonomyFilterResult } from "@/hooks/use-product-taxonomy-filter";

type Props = {
  filter: UseProductTaxonomyFilterResult;
  className?: string;
};

function ToggleButton({
  label,
  active,
  onClick,
}: {
  label: string;
  active: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={cn(
        "inline-flex h-7 items-center rounded-full border px-3 text-xs font-medium transition-colors",
        active
          ? "border-primary bg-primary text-primary-foreground"
          : "border-border bg-background text-foreground hover:bg-muted"
      )}
    >
      {label}
    </button>
  );
}

export function ProductTaxonomyButtons({ filter, className }: Props) {
  const {
    types,
    categories,
    groups,
    selectedTypeIds,
    selectedCategoryIds,
    selectedGroupIds,
    loadingTypes,
    loadingCategories,
    loadingGroups,
    error,
    toggleTypeId,
    toggleCategoryId,
    toggleGroupId,
    clearTypeIds,
    clearCategoryIds,
    clearGroupIds,
  } = filter;

  return (
    <div className={cn("space-y-2.5", className)}>
      {error && (
        <div className="rounded-md border border-destructive/30 bg-destructive/5 px-2.5 py-2 text-xs text-destructive">
          {error}
        </div>
      )}

      {/* Row 1 — Types */}
      <div className="flex flex-wrap items-center gap-1.5">
        <span className="mr-1 text-xs font-bold text-foreground">Type</span>
        {loadingTypes ? (
          <span className="text-xs text-muted-foreground">Loading…</span>
        ) : types.length === 0 ? (
          <span className="text-xs text-muted-foreground">No product types returned from database.</span>
        ) : (
          <>
            <ToggleButton
              label="All"
              active={selectedTypeIds.length === 0}
              onClick={clearTypeIds}
            />
            {types.map((t) => (
              <ToggleButton
                key={t.id}
                label={t.display}
                active={selectedTypeIds.includes(t.id)}
                onClick={() => toggleTypeId(t.id)}
              />
            ))}
          </>
        )}
      </div>

      {/* Row 2 — Categories (only shown when types are selected) */}
      {selectedTypeIds.length > 0 && (
        <div className="flex flex-wrap items-center gap-1.5">
          <span className="mr-1 text-xs font-bold text-foreground">Category</span>
          {loadingCategories ? (
            <span className="text-xs text-muted-foreground">Loading…</span>
          ) : categories.length === 0 ? (
            <span className="text-xs text-muted-foreground">No categories for selected type(s).</span>
          ) : (
            <>
              <ToggleButton
                label="All"
                active={selectedCategoryIds.length === 0}
                onClick={clearCategoryIds}
              />
              {categories.map((c) => (
                <ToggleButton
                  key={c.id}
                  label={c.display}
                  active={selectedCategoryIds.includes(c.id)}
                  onClick={() => toggleCategoryId(c.id)}
                />
              ))}
            </>
          )}
        </div>
      )}

      {/* Row 3 — Groups (only shown when categories are selected) */}
      {selectedCategoryIds.length > 0 && (
        <div className="flex flex-wrap items-center gap-1.5">
          <span className="mr-1 text-xs font-bold text-foreground">Group</span>
          {loadingGroups ? (
            <span className="text-xs text-muted-foreground">Loading…</span>
          ) : groups.length === 0 ? (
            <span className="text-xs text-muted-foreground">No groups for selected category(s).</span>
          ) : (
            <>
              <ToggleButton
                label="All"
                active={selectedGroupIds.length === 0}
                onClick={clearGroupIds}
              />
              {groups.map((g) => (
                <ToggleButton
                  key={g.id}
                  label={g.display}
                  active={selectedGroupIds.includes(g.id)}
                  onClick={() => toggleGroupId(g.id)}
                />
              ))}
            </>
          )}
        </div>
      )}
    </div>
  );
}
