"use client";

import { useCallback, useEffect, useState } from "react";
import type {
  ProductCategoryRow,
  ProductGroupRow,
  ProductTypeRow,
} from "@/lib/data/taxonomy";

export type UseProductTaxonomyFilterResult = {
  // available options (cascade-filtered)
  types: ProductTypeRow[];
  categories: ProductCategoryRow[];
  groups: ProductGroupRow[];

  // multi-selections
  selectedTypeIds: string[];
  selectedCategoryIds: string[];
  selectedGroupIds: string[];

  // loading per level
  loadingTypes: boolean;
  loadingCategories: boolean;
  loadingGroups: boolean;
  error: string | null;

  // toggle handlers — cascading clears handled internally
  toggleTypeId: (id: string) => void;
  toggleCategoryId: (id: string) => void;
  toggleGroupId: (id: string) => void;

  // clear individual rows
  clearTypeIds: () => void;
  clearCategoryIds: () => void;
  clearGroupIds: () => void;

  reset: () => void;
  isFiltered: boolean;
};

async function fetchJson<T>(url: string): Promise<T> {
  const res = await fetch(url, { cache: "no-store" });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body?.error ?? `HTTP ${res.status}`);
  }
  return res.json() as Promise<T>;
}

export function useProductTaxonomyFilter(): UseProductTaxonomyFilterResult {
  const [types, setTypes] = useState<ProductTypeRow[]>([]);
  const [categories, setCategories] = useState<ProductCategoryRow[]>([]);
  const [groups, setGroups] = useState<ProductGroupRow[]>([]);

  const [selectedTypeIds, setSelectedTypeIds] = useState<string[]>([]);
  const [selectedCategoryIds, setSelectedCategoryIds] = useState<string[]>([]);
  const [selectedGroupIds, setSelectedGroupIds] = useState<string[]>([]);

  const [loadingTypes, setLoadingTypes] = useState(false);
  const [loadingCategories, setLoadingCategories] = useState(false);
  const [loadingGroups, setLoadingGroups] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // Load types on mount
  useEffect(() => {
    setLoadingTypes(true);
    setError(null);
    fetchJson<ProductTypeRow[]>("/api/taxonomy/types")
      .then((data) => {
        setTypes(data);
        setError(null);
      })
      .catch((err: unknown) => {
        setTypes([]);
        setError(err instanceof Error ? err.message : "Failed to load types");
        console.error(err);
      })
      .finally(() => setLoadingTypes(false));
  }, []);

  // Load categories whenever selected types change
  useEffect(() => {
    if (selectedTypeIds.length === 0) {
      setCategories([]);
      setSelectedCategoryIds([]);
      setGroups([]);
      setSelectedGroupIds([]);
      return;
    }
    setLoadingCategories(true);
    setError(null);
    const param = selectedTypeIds.join(",");
    fetchJson<ProductCategoryRow[]>(`/api/taxonomy/categories?typeIds=${param}`)
      .then((newCats) => {
        setCategories(newCats);
        setError(null);
        // Drop any selected categories that are no longer in the available set
        const availableIds = new Set(newCats.map((c) => c.id));
        setSelectedCategoryIds((prev) => prev.filter((id) => availableIds.has(id)));
      })
      .catch((err: unknown) => {
        setCategories([]);
        setSelectedCategoryIds([]);
        setGroups([]);
        setSelectedGroupIds([]);
        setError(err instanceof Error ? err.message : "Failed to load categories");
        console.error(err);
      })
      .finally(() => setLoadingCategories(false));
  }, [selectedTypeIds]);

  // Load groups whenever selected categories change
  useEffect(() => {
    if (selectedCategoryIds.length === 0) {
      setGroups([]);
      setSelectedGroupIds([]);
      return;
    }
    setLoadingGroups(true);
    setError(null);
    const param = selectedCategoryIds.join(",");
    fetchJson<ProductGroupRow[]>(`/api/taxonomy/groups?categoryIds=${param}`)
      .then((newGroups) => {
        setGroups(newGroups);
        setError(null);
        // Drop any selected groups that are no longer in the available set
        const availableIds = new Set(newGroups.map((g) => g.id));
        setSelectedGroupIds((prev) => prev.filter((id) => availableIds.has(id)));
      })
      .catch((err: unknown) => {
        setGroups([]);
        setSelectedGroupIds([]);
        setError(err instanceof Error ? err.message : "Failed to load groups");
        console.error(err);
      })
      .finally(() => setLoadingGroups(false));
  }, [selectedCategoryIds]);

  const toggleTypeId = useCallback((id: string) => {
    setSelectedTypeIds((prev) =>
      prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]
    );
  }, []);

  const toggleCategoryId = useCallback((id: string) => {
    setSelectedCategoryIds((prev) =>
      prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]
    );
  }, []);

  const toggleGroupId = useCallback((id: string) => {
    setSelectedGroupIds((prev) =>
      prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]
    );
  }, []);

  const clearTypeIds = useCallback(() => {
    setSelectedTypeIds([]);
    // cascade: clearing types resets categories+groups via the useEffect
  }, []);

  const clearCategoryIds = useCallback(() => {
    setSelectedCategoryIds([]);
    // cascade: clearing categories resets groups via the useEffect
  }, []);

  const clearGroupIds = useCallback(() => {
    setSelectedGroupIds([]);
  }, []);

  const reset = useCallback(() => {
    setSelectedTypeIds([]);
    setSelectedCategoryIds([]);
    setSelectedGroupIds([]);
    setCategories([]);
    setGroups([]);
  }, []);

  const isFiltered =
    selectedTypeIds.length > 0 ||
    selectedCategoryIds.length > 0 ||
    selectedGroupIds.length > 0;

  return {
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
    reset,
    isFiltered,
  };
}
