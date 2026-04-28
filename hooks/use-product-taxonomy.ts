"use client";

import { useCallback, useEffect, useState } from "react";
import type {
  ApplicableSpecFields,
  ProductCategoryRow,
  ProductGroupRow,
  ProductTypeRow,
  SpecField,
} from "@/lib/data/taxonomy";

export type { SpecField, ApplicableSpecFields };

export type TaxonomySelection = {
  typeId: string | null;
  categoryId: string | null;
  groupId: string | null;
};

export type UseProductTaxonomyResult = {
  // available options
  types: ProductTypeRow[];
  categories: ProductCategoryRow[];
  groups: ProductGroupRow[];
  specFields: ApplicableSpecFields;

  // current selection
  typeId: string | null;
  categoryId: string | null;
  groupId: string | null;

  // loading state per level
  loadingTypes: boolean;
  loadingCategories: boolean;
  loadingGroups: boolean;
  loadingSpecFields: boolean;

  // setters — cascading resets are handled internally
  setTypeId: (id: string | null) => void;
  setCategoryId: (id: string | null) => void;
  setGroupId: (id: string | null) => void;

  /** Resets all three selections and clears dependent data. */
  reset: () => void;
};

async function fetchJson<T>(url: string): Promise<T> {
  const res = await fetch(url, { cache: "no-store" });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body?.error ?? `HTTP ${res.status}`);
  }
  return res.json() as Promise<T>;
}

export function useProductTaxonomy(
  initial?: Partial<TaxonomySelection>
): UseProductTaxonomyResult {
  const [types, setTypes] = useState<ProductTypeRow[]>([]);
  const [categories, setCategories] = useState<ProductCategoryRow[]>([]);
  const [groups, setGroups] = useState<ProductGroupRow[]>([]);
  const [specFields, setSpecFields] = useState<ApplicableSpecFields>({});

  const [typeId, setTypeIdState] = useState<string | null>(
    initial?.typeId ?? null
  );
  const [categoryId, setCategoryIdState] = useState<string | null>(
    initial?.categoryId ?? null
  );
  const [groupId, setGroupIdState] = useState<string | null>(
    initial?.groupId ?? null
  );

  const [loadingTypes, setLoadingTypes] = useState(false);
  const [loadingCategories, setLoadingCategories] = useState(false);
  const [loadingGroups, setLoadingGroups] = useState(false);
  const [loadingSpecFields, setLoadingSpecFields] = useState(false);

  // Step 1 — load types on mount
  useEffect(() => {
    setLoadingTypes(true);
    fetchJson<ProductTypeRow[]>("/api/taxonomy/types")
      .then(setTypes)
      .catch(console.error)
      .finally(() => setLoadingTypes(false));
  }, []);

  // Step 2 — load categories when typeId changes
  useEffect(() => {
    if (!typeId) {
      setCategories([]);
      return;
    }
    setLoadingCategories(true);
    fetchJson<ProductCategoryRow[]>(`/api/taxonomy/categories?typeId=${typeId}`)
      .then(setCategories)
      .catch(console.error)
      .finally(() => setLoadingCategories(false));
  }, [typeId]);

  // Step 3 — load groups when categoryId changes
  useEffect(() => {
    if (!categoryId) {
      setGroups([]);
      return;
    }
    setLoadingGroups(true);
    fetchJson<ProductGroupRow[]>(
      `/api/taxonomy/groups?categoryId=${categoryId}`
    )
      .then(setGroups)
      .catch(console.error)
      .finally(() => setLoadingGroups(false));
  }, [categoryId]);

  // Step 4 — load spec fields when all three are selected
  useEffect(() => {
    if (!typeId || !categoryId || !groupId) {
      setSpecFields({});
      return;
    }
    setLoadingSpecFields(true);
    fetchJson<ApplicableSpecFields>(
      `/api/taxonomy/spec-fields?typeId=${typeId}&categoryId=${categoryId}&groupId=${groupId}`
    )
      .then(setSpecFields)
      .catch(console.error)
      .finally(() => setLoadingSpecFields(false));
  }, [typeId, categoryId, groupId]);

  // Setters with cascade resets
  const setTypeId = useCallback((id: string | null) => {
    setTypeIdState(id);
    setCategoryIdState(null);
    setGroupIdState(null);
    setCategories([]);
    setGroups([]);
    setSpecFields({});
  }, []);

  const setCategoryId = useCallback((id: string | null) => {
    setCategoryIdState(id);
    setGroupIdState(null);
    setGroups([]);
    setSpecFields({});
  }, []);

  const setGroupId = useCallback((id: string | null) => {
    setGroupIdState(id);
    setSpecFields({});
  }, []);

  const reset = useCallback(() => {
    setTypeIdState(null);
    setCategoryIdState(null);
    setGroupIdState(null);
    setCategories([]);
    setGroups([]);
    setSpecFields({});
  }, []);

  return {
    types,
    categories,
    groups,
    specFields,
    typeId,
    categoryId,
    groupId,
    loadingTypes,
    loadingCategories,
    loadingGroups,
    loadingSpecFields,
    setTypeId,
    setCategoryId,
    setGroupId,
    reset,
  };
}
