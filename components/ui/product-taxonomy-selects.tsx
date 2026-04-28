"use client";

import { cn } from "@/lib/utils";
import type { UseProductTaxonomyResult } from "@/hooks/use-product-taxonomy";

type Props = {
  taxonomy: UseProductTaxonomyResult;
  /** Extra className applied to each select element's wrapper div. */
  className?: string;
  /** If true, all three selects are rendered inline in a row. */
  inline?: boolean;
  disabled?: boolean;
};

const selectClass =
  "flex h-8 w-full appearance-none rounded-lg border border-input bg-background px-2.5 py-0 text-sm text-foreground shadow-none outline-none transition-colors " +
  "focus:border-ring focus:ring-3 focus:ring-ring/50 " +
  "disabled:pointer-events-none disabled:opacity-50 " +
  "aria-invalid:border-destructive";

const labelClass = "mb-1 block text-xs font-medium text-muted-foreground";

export function ProductTaxonomySelects({
  taxonomy,
  className,
  inline = false,
  disabled = false,
}: Props) {
  const {
    types,
    categories,
    groups,
    typeId,
    categoryId,
    groupId,
    loadingTypes,
    loadingCategories,
    loadingGroups,
    setTypeId,
    setCategoryId,
    setGroupId,
  } = taxonomy;

  const wrapper = inline
    ? "flex flex-row gap-3"
    : "flex flex-col gap-3";

  return (
    <div className={cn(wrapper, className)}>
      {/* Type */}
      <div className={cn(inline && "flex-1")}>
        <label className={labelClass}>Type</label>
        <select
          className={selectClass}
          value={typeId ?? ""}
          onChange={(e) => setTypeId(e.target.value || null)}
          disabled={disabled || loadingTypes}
          aria-label="Product type"
        >
          <option value="">
            {loadingTypes ? "Loading…" : "Select type"}
          </option>
          {types.map((t) => (
            <option key={t.id} value={t.id}>
              {t.display}
            </option>
          ))}
        </select>
      </div>

      {/* Category */}
      <div className={cn(inline && "flex-1")}>
        <label className={labelClass}>Category</label>
        <select
          className={selectClass}
          value={categoryId ?? ""}
          onChange={(e) => setCategoryId(e.target.value || null)}
          disabled={disabled || !typeId || loadingCategories}
          aria-label="Product category"
        >
          <option value="">
            {!typeId
              ? "Select type first"
              : loadingCategories
                ? "Loading…"
                : "Select category"}
          </option>
          {categories.map((c) => (
            <option key={c.id} value={c.id}>
              {c.display}
            </option>
          ))}
        </select>
      </div>

      {/* Group */}
      <div className={cn(inline && "flex-1")}>
        <label className={labelClass}>Group</label>
        <select
          className={selectClass}
          value={groupId ?? ""}
          onChange={(e) => setGroupId(e.target.value || null)}
          disabled={disabled || !categoryId || loadingGroups}
          aria-label="Product group"
        >
          <option value="">
            {!categoryId
              ? "Select category first"
              : loadingGroups
                ? "Loading…"
                : "Select group"}
          </option>
          {groups.map((g) => (
            <option key={g.id} value={g.id}>
              {g.display}
            </option>
          ))}
        </select>
      </div>
    </div>
  );
}
