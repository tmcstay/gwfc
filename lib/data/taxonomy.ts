import { createClient } from "@/lib/supabase/server";
import type { Database } from "@/lib/supabase/database.types";

export type SpecField = Database["public"]["Enums"]["spec_field"];

export type ProductTypeRow = {
  id: string;
  display: string;
  sort_order: number | null;
};

export type ProductCategoryRow = {
  id: string;
  display: string;
  type_id: string;
  sort_order: number | null;
};

export type ProductGroupRow = {
  id: string;
  display: string;
  category_id: string;
  sort_order: number | null;
};

/** Each spec field maps to its ordered list of valid values. */
export type ApplicableSpecFields = Partial<Record<SpecField, string[]>>;

// Hardcoded sort fallbacks — used when the DB sort_order column is not yet
// visible to PostgREST (schema cache lag after ALTER TABLE ADD COLUMN).
const TYPE_SORT: Record<string, number> = {
  valve: 1, fitting: 2, pipe: 3, coupling: 4, clamp: 5,
  brassware: 6, "service connection": 7, pump: 8, streetware: 9,
};
const CATEGORY_SORT: Record<string, number> = {
  "gate valve": 1, "butterfly valve": 2, hydrant: 3, "swing check valve": 4,
  "ball check valve": 5, "recoil check valve": 6, accessories: 7,
  "ductile iron": 8, "pe 100": 9, "mild steel": 10, straight: 11,
  stepped: 12, "flange adapter": 13, "end cap": 14, "high pressure": 15,
  repair: 16, flanged: 17, tapped: 18, "sewer ob": 19, hdpe: 20,
  "tapping saddle": 21, dwv: 22,
};
const GROUP_SORT: Record<string, number> = {
  "resilient seat": 1, "metal seat": 2, flanged: 3, wafer: 4, lugged: 5,
  isolation: 6, spring: 7, sa: 8, wa: 9, nt: 10, "nz squat": 11,
  "nz tall": 12, "ss bush": 13, handwheel: 14, "anchor legs": 15,
  "stem cap": 16, "nbr ball": 17, tee: 18, bend: 19, "washout bend": 20,
  connector: 21, "hydrant riser": 22, "socket cap": 23, taper: 24,
  "blank flange": 25, "stainless steel": 26, "ductile iron": 27,
  "seal coat": 28, "mdpe coating": 29, restrained: 30, gunmetal: 31,
  "blue stripe": 32, swj: 33,
};

function sortByMap<T extends { display: string; sort_order: number | null }>(
  rows: T[],
  map: Record<string, number>
): T[] {
  return [...rows].sort((a, b) => {
    const sa = a.sort_order ?? map[a.display.toLowerCase().trim()] ?? 999;
    const sb = b.sort_order ?? map[b.display.toLowerCase().trim()] ?? 999;
    return sa !== sb ? sa - sb : a.display.localeCompare(b.display);
  });
}

function isMissingSortOrderError(message: string): boolean {
  const m = message.toLowerCase();
  return m.includes("sort_order") && (m.includes("column") || m.includes("does not exist"));
}

export async function getProductTypes(): Promise<ProductTypeRow[]> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("product_types")
    .select("id, display, sort_order")
    .order("sort_order", { ascending: true, nullsFirst: false })
    .order("display");

  // If sort_order column doesn't exist, fall back to query without it
  let rows: Array<{id: string; display: string; sort_order: number | null}>;
  if (error && isMissingSortOrderError(error.message)) {
    const { data: fallbackData, error: fallbackError } = await supabase
      .from("product_types")
      .select("id, display")
      .order("display");
    if (fallbackError) throw new Error(`getProductTypes fallback: ${fallbackError.message}`);
    rows = (fallbackData ?? []).map((row) => ({ ...row, sort_order: null }));
  } else if (error) {
    throw new Error(`getProductTypes: ${error.message}`);
  } else {
    rows = (data as unknown as Array<{id: string; display: string; sort_order: number | null}>) ?? [];
  }

  return sortByMap(rows, TYPE_SORT);
}

export async function getProductCategories(
  typeId: string
): Promise<ProductCategoryRow[]> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("product_categories")
    .select("id, display, type_id, sort_order")
    .eq("type_id", typeId)
    .order("sort_order", { ascending: true, nullsFirst: false })
    .order("display");

  let rows: ProductCategoryRow[];
  if (error && isMissingSortOrderError(error.message)) {
    const { data: fallbackData, error: fallbackError } = await supabase
      .from("product_categories")
      .select("id, display, type_id")
      .eq("type_id", typeId)
      .order("display");
    if (fallbackError) throw new Error(`getProductCategories fallback: ${fallbackError.message}`);
    rows = (fallbackData ?? []).map((row) => ({ ...row, sort_order: null }));
  } else if (error) {
    throw new Error(`getProductCategories: ${error.message}`);
  } else {
    rows = (data as unknown as ProductCategoryRow[]) ?? [];
  }
  return sortByMap(rows, CATEGORY_SORT);
}

export async function getProductGroups(
  categoryId: string
): Promise<ProductGroupRow[]> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("product_groups")
    .select("id, display, category_id, sort_order")
    .eq("category_id", categoryId)
    .order("sort_order", { ascending: true, nullsFirst: false })
    .order("display");

  let rows: ProductGroupRow[];
  if (error && isMissingSortOrderError(error.message)) {
    const { data: fallbackData, error: fallbackError } = await supabase
      .from("product_groups")
      .select("id, display, category_id")
      .eq("category_id", categoryId)
      .order("display");
    if (fallbackError) throw new Error(`getProductGroups fallback: ${fallbackError.message}`);
    rows = (fallbackData ?? []).map((row) => ({ ...row, sort_order: null }));
  } else if (error) {
    throw new Error(`getProductGroups: ${error.message}`);
  } else {
    rows = (data as unknown as ProductGroupRow[]) ?? [];
  }
  return sortByMap(rows, GROUP_SORT);
}

/** Fetch categories for multiple type IDs (used by multi-select filter). */
export async function getProductCategoriesByTypes(
  typeIds: string[]
): Promise<ProductCategoryRow[]> {
  if (typeIds.length === 0) return [];
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("product_categories")
    .select("id, display, type_id, sort_order")
    .in("type_id", typeIds)
    .order("sort_order", { ascending: true, nullsFirst: false })
    .order("display");

  let rows: ProductCategoryRow[];
  if (error && isMissingSortOrderError(error.message)) {
    const { data: fallbackData, error: fallbackError } = await supabase
      .from("product_categories")
      .select("id, display, type_id")
      .in("type_id", typeIds)
      .order("display");
    if (fallbackError) throw new Error(`getProductCategoriesByTypes fallback: ${fallbackError.message}`);
    rows = (fallbackData ?? []).map((row) => ({ ...row, sort_order: null }));
  } else if (error) {
    throw new Error(`getProductCategoriesByTypes: ${error.message}`);
  } else {
    rows = (data as unknown as ProductCategoryRow[]) ?? [];
  }
  return sortByMap(rows, CATEGORY_SORT);
}

/** Fetch groups for multiple category IDs (used by multi-select filter). */
export async function getProductGroupsByCategories(
  categoryIds: string[]
): Promise<ProductGroupRow[]> {
  if (categoryIds.length === 0) return [];
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("product_groups")
    .select("id, display, category_id, sort_order")
    .in("category_id", categoryIds)
    .order("sort_order", { ascending: true, nullsFirst: false })
    .order("display");

  let rows: ProductGroupRow[];
  if (error && isMissingSortOrderError(error.message)) {
    const { data: fallbackData, error: fallbackError } = await supabase
      .from("product_groups")
      .select("id, display, category_id")
      .in("category_id", categoryIds)
      .order("display");
    if (fallbackError) throw new Error(`getProductGroupsByCategories fallback: ${fallbackError.message}`);
    rows = (fallbackData ?? []).map((row) => ({ ...row, sort_order: null }));
  } else if (error) {
    throw new Error(`getProductGroupsByCategories: ${error.message}`);
  } else {
    rows = (data as unknown as ProductGroupRow[]) ?? [];
  }
  return sortByMap(rows, GROUP_SORT);
}

/**
 * Returns only the spec fields (and their valid values) that apply to the
 * given type / category / group combination.
 * Grouped and sorted by sort_order so the UI renders them predictably.
 */
export async function getApplicableSpecFields(
  typeId: string,
  categoryId: string,
  groupId: string
): Promise<ApplicableSpecFields> {
  const supabase = await createClient();

  const { data, error } = await supabase
    .from("spec_values")
    .select("field, value, sort_order, spec_applicability!inner(type_id, category_id, group_id)")
    .eq("spec_applicability.type_id", typeId)
    .eq("spec_applicability.category_id", categoryId)
    .eq("spec_applicability.group_id", groupId)
    .order("sort_order", { ascending: true });

  if (error) throw new Error(`getApplicableSpecFields: ${error.message}`);

  const result: ApplicableSpecFields = {};
  for (const row of data ?? []) {
    const f = row.field as SpecField;
    if (!result[f]) result[f] = [];
    result[f]!.push(row.value);
  }
  return result;
}
