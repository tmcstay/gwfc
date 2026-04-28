import type { Database } from "@/lib/supabase/database.types";
import { canAccessWaProducts, type ActorContext } from "@/lib/auth/actor-shared";
import { createAdminClient } from "@/lib/supabase/admin";
import { createClient } from "@/lib/supabase/server";

export type CompanyRow = Database["public"]["Tables"]["companies"]["Row"];
export type CompanyBranchRow = Database["public"]["Tables"]["company_branches"]["Row"];

export type CompanySummary = Pick<
  CompanyRow,
  "id" | "company_name" | "company_types" | "city" | "state" | "country"
>;

export type GwProductSummary = Pick<
  Database["public"]["Tables"]["gw_products"]["Row"],
  "id" | "name" | "brand" | "manufacturer" | "is_archived"
>;

export type WaCodeSummary = Pick<
  Database["public"]["Tables"]["wa_codes"]["Row"],
  "id" | "wa_code" | "wa_description" | "is_critical"
>;

export type WaCodeVendorPriceRow = {
  vendorName: string;
  vendorCode: string | null;
  vendorDescription: string | null;
  price: number | null;
  countryOfOrigin: string | null;
  boltsNuts: string | null;
  boltsQty: number | null;
  sortIndex: number | null;
  logoUrl: string | null;
};

export type WaCodeRelatedAuthorityRow = {
  authorityId: string;
  authorityName: string;
  waCode: string;
  waDescription: string | null;
  isCurrentAuthority: boolean;
  availability: boolean | null;
  quantity: number | null;
  updatedAt: string | null;
  canViewAvailability: boolean;
};

export type WaCodePricingRow = {
  id: string;
  waCode: string;
  waDescription: string | null;
  imageUrl: string | null;
  productName: string | null;
  productType: string | null;
  productCategory: string | null;
  productDescription: string | null;
  brand: string | null;
  manufacturer: string | null;
  dnPrimary: number | null;
  dnSecondary: number | null;
  angle: string | null;
  barrel: string | null;
  bypass: string | null;
  closure: string | null;
  coating: string | null;
  condition: string | null;
  disc: string | null;
  endType: string | null;
  family: string | null;
  flangeType: string | null;
  flanges: string | null;
  lengthMm: number | null;
  liner: string | null;
  odEnd: number | null;
  odStart: number | null;
  offsetType: string | null;
  offtakeDn: number | null;
  offtakeMm: number | null;
  pressure: string | null;
  range: string | null;
  seal: string | null;
  seat: string | null;
  stem: string | null;
  topMount: string | null;
  turnsToClose: number | null;
  wedge: string | null;
  weightKg: number | null;
  vendors: WaCodeVendorPriceRow[];
  relatedAuthorities: WaCodeRelatedAuthorityRow[];
};

export type PriceRowSummary = Pick<
  Database["public"]["Tables"]["price_table"]["Row"],
  "id" | "vendor_code" | "customer_code" | "price"
>;

export type CatalogProductCard = {
  id: string;
  name: string;
  brand: string | null;
  manufacturer: string | null;
  canManage: boolean;
  typeId: string | null;
  categoryId: string | null;
  groupId: string | null;
};

export type CompanyWithBranches = CompanyRow & {
  branches: CompanyBranchRow[];
};

function isPrivilegedActor(actor: ActorContext | undefined): boolean {
  return actor?.role === "superuser";
}

export async function listCompanies(limit = 20, actor?: ActorContext): Promise<CompanySummary[]> {
  const supabase = actor ? createAdminClient() : await createClient();
  let query = supabase
    .from("companies")
    .select("id, company_name, company_types, city, state, country")
    .order("company_name", { ascending: true })
    .limit(limit);

  if (actor && !isPrivilegedActor(actor)) {
    if (!actor.companyId) {
      return [];
    }
    query = query.eq("id", actor.companyId);
  }

  const { data, error } = await query;

  if (error) {
    throw new Error(`Failed to load companies: ${error.message}`);
  }

  return data ?? [];
}

export async function listActiveGwProducts(limit = 20, actor?: ActorContext): Promise<GwProductSummary[]> {
  const supabase = actor ? createAdminClient() : await createClient();
  const { data, error } = await supabase
    .from("gw_products")
    .select("id, name, brand, manufacturer, is_archived")
    .eq("is_archived", false)
    .order("name", { ascending: true })
    .limit(limit);

  if (error) {
    throw new Error(`Failed to load products: ${error.message}`);
  }

  return data ?? [];
}

export async function listWaCodes(limit = 20, actor?: ActorContext): Promise<WaCodeSummary[]> {
  if (actor && !canAccessWaProducts(actor)) {
    return [];
  }

  const supabase = actor ? createAdminClient() : await createClient();
  let query = supabase
    .from("wa_codes")
    .select("id, wa_code, wa_description, is_critical")
    .order("wa_code", { ascending: true })
    .limit(limit);

  if (actor && actor.role !== "superuser" && canAccessWaProducts(actor)) {
    if (!actor.companyId) {
      return [];
    }
    query = query.eq("water_authority_id", actor.companyId);
  }

  const { data, error } = await query;

  if (error) {
    throw new Error(`Failed to load WA codes: ${error.message}`);
  }

  return data ?? [];
}

export async function listWaCodesWithPricing(limit = 50, actor?: ActorContext): Promise<WaCodePricingRow[]> {
  if (actor && !canAccessWaProducts(actor)) {
    return [];
  }

  const supabase = actor ? createAdminClient() : await createClient();

  let waCodesQuery = supabase
    .from("wa_codes")
    .select("id, wa_code, wa_description, gw_product_id, water_authority_id")
    .order("wa_code", { ascending: true })
    .limit(limit);

  if (actor && actor.role !== "superuser" && canAccessWaProducts(actor)) {
    if (!actor.companyId) {
      return [];
    }
    waCodesQuery = waCodesQuery.eq("water_authority_id", actor.companyId);
  }

  const { data: waCodes, error: waError } = await waCodesQuery;

  if (waError) {
    throw new Error(`Failed to load WA codes: ${waError.message}`);
  }

  const rows = waCodes ?? [];
  if (rows.length === 0) {
    return [];
  }

  const waCodeIds = rows.map((row) => row.id);

  const { data: prices, error: priceError } = await supabase
    .from("price_table")
    .select("wa_code_id, vendor_id, vendor_code, price")
    .in("wa_code_id", waCodeIds);

  if (priceError) {
    throw new Error(`Failed to load WA pricing: ${priceError.message}`);
  }

  const productIds = Array.from(new Set(rows.map((row) => row.gw_product_id).filter((id): id is string => Boolean(id))));
  const currentAuthorityId = actor?.companyId ?? null;
  const productInfoById = new Map<
    string,
    {
      name: string | null;
      description: string | null;
      brand: string | null;
      manufacturer: string | null;
      type_id: string | null;
      category_id: string | null;
      dn_primary: number | null;
      dn_secondary: number | null;
      angle: string | null;
      barrel: string | null;
      bypass: string | null;
      closure: string | null;
      coating: string | null;
      condition: string | null;
      disc: string | null;
      end_type: string | null;
      family: string | null;
      flange_type: string | null;
      flanges: string | null;
      length_mm: number | null;
      liner: string | null;
      od_end: number | null;
      od_start: number | null;
      offset_type: string | null;
      offtake_dn: number | null;
      offtake_mm: number | null;
      pressure: string | null;
      range: string | null;
      seal: string | null;
      seat: string | null;
      stem: string | null;
      top_mount: string | null;
      turns_to_close: number | null;
      wedge: string | null;
      weight_kg: number | null;
    }
  >();
  let productTypeById = new Map<string, string>();
  let productCategoryById = new Map<string, string>();
  const relatedAuthorityRowsByProductId = new Map<
    string,
    Array<{
      id: string;
      wa_code: string;
      wa_description: string | null;
      water_authority_id: string;
    }>
  >();
  let authorityNameById = new Map<string, string>();
  let visibleStockAuthorityIds = new Set<string>();
  const stockByWaCodeId = new Map<
    string,
    {
      reportedByWaId: string;
      isAvailable: boolean | null;
      quantity: number | null;
      updatedAt: string | null;
    }
  >();

  if (productIds.length > 0) {
    const { data: products, error: productsError } = await supabase
      .from("gw_products")
      .select(
        "id, name, description, brand, manufacturer, type_id, category_id, dn_primary, dn_secondary, angle, barrel, bypass, closure, coating, condition, disc, end_type, family, flange_type, flanges, length_mm, liner, od_end, od_start, offset_type, offtake_dn, offtake_mm, pressure, range, seal, seat, stem, top_mount, turns_to_close, wedge, weight_kg",
      )
      .in("id", productIds);

    if (productsError) {
      throw new Error(`Failed to load GW product details for WA codes: ${productsError.message}`);
    }

    for (const product of products ?? []) {
      productInfoById.set(product.id, {
        name: product.name ?? null,
        description: product.description ?? null,
        brand: product.brand ?? null,
        manufacturer: product.manufacturer ?? null,
        type_id: product.type_id,
        category_id: product.category_id,
        dn_primary: product.dn_primary,
        dn_secondary: product.dn_secondary,
        angle: product.angle,
        barrel: product.barrel,
        bypass: product.bypass,
        closure: product.closure,
        coating: product.coating,
        condition: product.condition,
        disc: product.disc,
        end_type: product.end_type,
        family: product.family,
        flange_type: product.flange_type,
        flanges: product.flanges,
        length_mm: product.length_mm,
        liner: product.liner,
        od_end: product.od_end,
        od_start: product.od_start,
        offset_type: product.offset_type,
        offtake_dn: product.offtake_dn,
        offtake_mm: product.offtake_mm,
        pressure: product.pressure,
        range: product.range,
        seal: product.seal,
        seat: product.seat,
        stem: product.stem,
        top_mount: product.top_mount,
        turns_to_close: product.turns_to_close,
        wedge: product.wedge,
        weight_kg: product.weight_kg,
      });
    }

    const typeIds = Array.from(new Set((products ?? []).map((product) => product.type_id).filter((id): id is string => Boolean(id))));
    const categoryIds = Array.from(new Set((products ?? []).map((product) => product.category_id).filter((id): id is string => Boolean(id))));

    if (typeIds.length > 0) {
      const { data: productTypes, error: productTypesError } = await supabase
        .from("product_types")
        .select("id, display")
        .in("id", typeIds);

      if (productTypesError) {
        throw new Error(`Failed to load product types for WA codes: ${productTypesError.message}`);
      }

      productTypeById = new Map((productTypes ?? []).map((typeRow) => [typeRow.id, typeRow.display]));
    }

    if (categoryIds.length > 0) {
      const { data: productCategories, error: productCategoriesError } = await supabase
        .from("product_categories")
        .select("id, display")
        .in("id", categoryIds);

      if (productCategoriesError) {
        throw new Error(`Failed to load product categories for WA codes: ${productCategoriesError.message}`);
      }

      productCategoryById = new Map((productCategories ?? []).map((categoryRow) => [categoryRow.id, categoryRow.display]));
    }

    const { data: relatedWaCodes, error: relatedWaCodesError } = await supabase
      .from("wa_codes")
      .select("id, wa_code, wa_description, gw_product_id, water_authority_id")
      .in("gw_product_id", productIds)
      .order("wa_code", { ascending: true });

    if (relatedWaCodesError) {
      throw new Error(`Failed to load related WA codes: ${relatedWaCodesError.message}`);
    }

    for (const relatedRow of relatedWaCodes ?? []) {
      if (relatedRow.gw_product_id) {
        const existing = relatedAuthorityRowsByProductId.get(relatedRow.gw_product_id) ?? [];
        existing.push({
          id: relatedRow.id,
          wa_code: relatedRow.wa_code,
          wa_description: relatedRow.wa_description,
          water_authority_id: relatedRow.water_authority_id,
        });
        relatedAuthorityRowsByProductId.set(relatedRow.gw_product_id, existing);
      }
    }

    const authorityIds = Array.from(
      new Set((relatedWaCodes ?? []).map((relatedRow) => relatedRow.water_authority_id).filter((id): id is string => Boolean(id))),
    );

    if (authorityIds.length > 0) {
      const { data: authorities, error: authoritiesError } = await supabase
        .from("companies")
        .select("id, company_name")
        .in("id", authorityIds);

      if (authoritiesError) {
        throw new Error(`Failed to load water authority names: ${authoritiesError.message}`);
      }

      authorityNameById = new Map((authorities ?? []).map((authority) => [authority.id, authority.company_name]));

      if (actor?.role === "superuser" || !currentAuthorityId) {
        visibleStockAuthorityIds = new Set(authorityIds);
      } else {
        visibleStockAuthorityIds = new Set([currentAuthorityId]);

        const { data: visibilityRows, error: visibilityError } = await supabase
          .from("wa_stock_visibility")
          .select("sharing_wa_id")
          .eq("visible_to_wa_id", currentAuthorityId);

        if (visibilityError) {
          throw new Error(`Failed to load WA stock visibility: ${visibilityError.message}`);
        }

        for (const visibilityRow of visibilityRows ?? []) {
          visibleStockAuthorityIds.add(visibilityRow.sharing_wa_id);
        }
      }

      const relatedWaCodeIds = (relatedWaCodes ?? []).map((relatedRow) => relatedRow.id);

      if (relatedWaCodeIds.length > 0) {
        let stockQuery = supabase
          .from("wa_stock_availability")
          .select("wa_code_id, reported_by_wa_id, is_available, quantity, updated_at")
          .in("wa_code_id", relatedWaCodeIds);

        if (visibleStockAuthorityIds.size > 0) {
          stockQuery = stockQuery.in("reported_by_wa_id", Array.from(visibleStockAuthorityIds));
        }

        const { data: stockRows, error: stockError } = await stockQuery;

        if (stockError) {
          throw new Error(`Failed to load WA stock availability: ${stockError.message}`);
        }

        for (const stockRow of stockRows ?? []) {
          const existing = stockByWaCodeId.get(stockRow.wa_code_id);
          if (!existing || (existing.updatedAt ?? "") < (stockRow.updated_at ?? "")) {
            stockByWaCodeId.set(stockRow.wa_code_id, {
              reportedByWaId: stockRow.reported_by_wa_id,
              isAvailable: stockRow.is_available,
              quantity: stockRow.quantity,
              updatedAt: stockRow.updated_at,
            });
          }
        }
      }
    }
  }

  let vendorProductsByGwProductId = new Map<
    string,
    Array<{
      vendor_id: string;
      vendor_code: string | null;
      sale_price_per_unit: number | null;
      comments: string | null;
      country_of_origin: string | null;
      bolts_nuts: string | null;
      bolts_qty: number | null;
    }>
  >();

  if (productIds.length > 0) {
    const { data: vendorProducts, error: vendorProductsError } = await supabase
      .from("vendor_products")
      .select("gw_product_id, vendor_id, vendor_code, sale_price_per_unit, comments, country_of_origin, bolts_nuts, bolts_qty")
      .in("gw_product_id", productIds);

    if (vendorProductsError) {
      throw new Error(`Failed to load vendor products for WA codes: ${vendorProductsError.message}`);
    }

    vendorProductsByGwProductId = new Map();

    for (const row of vendorProducts ?? []) {
      const existing = vendorProductsByGwProductId.get(row.gw_product_id) ?? [];
      existing.push({
        vendor_id: row.vendor_id,
        vendor_code: row.vendor_code,
        sale_price_per_unit: row.sale_price_per_unit,
        comments: row.comments ?? null,
        country_of_origin: row.country_of_origin ?? null,
        bolts_nuts: row.bolts_nuts ?? null,
        bolts_qty: row.bolts_qty ?? null,
      });
      vendorProductsByGwProductId.set(row.gw_product_id, existing);
    }
  }

  const vendorIds = Array.from(
    new Set([
      ...(prices ?? []).map((row) => row.vendor_id),
      ...Array.from(vendorProductsByGwProductId.values()).flatMap((rowsForProduct) =>
        rowsForProduct.map((productRow) => productRow.vendor_id),
      ),
    ]),
  );
  let vendorNameById = new Map<string, string>();
  let vendorSortById = new Map<string, number | null>();
  let vendorLogoById = new Map<string, string | null>();

  if (vendorIds.length > 0) {
    const { data: vendors, error: vendorError } = await supabase
      .from("companies")
      .select("id, company_name, sort_index, logo_color_url")
      .in("id", vendorIds);

    if (vendorError) {
      throw new Error(`Failed to load vendor names: ${vendorError.message}`);
    }

    vendorNameById = new Map((vendors ?? []).map((v) => [v.id, v.company_name]));
    vendorSortById = new Map((vendors ?? []).map((v) => [v.id, v.sort_index]));
    vendorLogoById = new Map((vendors ?? []).map((v) => [v.id, v.logo_color_url]));
  }

  // Fetch first product image per gw_product
  const productImageByProductId = new Map<string, string>();
  if (productIds.length > 0) {
    const { data: productImages } = await supabase
      .from("product_images")
      .select("gw_product_id, storage_url")
      .in("gw_product_id", productIds)
      .order("sort_order", { ascending: true });

    for (const img of productImages ?? []) {
      if (!productImageByProductId.has(img.gw_product_id)) {
        productImageByProductId.set(img.gw_product_id, img.storage_url);
      }
    }
  }

  const pricesByWaCodeId = new Map<string, WaCodeVendorPriceRow[]>();

  for (const row of prices ?? []) {
    const existing = pricesByWaCodeId.get(row.wa_code_id) ?? [];
    existing.push({
      vendorName: vendorNameById.get(row.vendor_id) ?? "Unknown Vendor",
      vendorCode: row.vendor_code,
      vendorDescription: null,
      price: row.price,
      countryOfOrigin: null,
      boltsNuts: null,
      boltsQty: null,
      sortIndex: vendorSortById.get(row.vendor_id) ?? null,
      logoUrl: vendorLogoById.get(row.vendor_id) ?? null,
    });
    pricesByWaCodeId.set(row.wa_code_id, existing);
  }

  return rows.map((row) => {
    const pricedVendors = pricesByWaCodeId.get(row.id) ?? [];
    const vendorProductRows = row.gw_product_id ? vendorProductsByGwProductId.get(row.gw_product_id) ?? [] : [];

    const vendorProductVendors: WaCodeVendorPriceRow[] = vendorProductRows.map((productRow) => ({
      vendorName: vendorNameById.get(productRow.vendor_id) ?? "Unknown Vendor",
      vendorCode: productRow.vendor_code,
      vendorDescription: productRow.comments ?? null,
      price: productRow.sale_price_per_unit,
      countryOfOrigin: productRow.country_of_origin ?? null,
      boltsNuts: productRow.bolts_nuts ?? null,
      boltsQty: productRow.bolts_qty ?? null,
      sortIndex: vendorSortById.get(productRow.vendor_id) ?? null,
      logoUrl: vendorLogoById.get(productRow.vendor_id) ?? null,
    }));

    const vendors = pricedVendors.length > 0 ? pricedVendors : vendorProductVendors;

    // Sort vendor rows by company sort_index ascending (nulls last)
    const sortedVendors = [...vendors].sort((a, b) => {
      if (a.sortIndex == null && b.sortIndex == null) return 0;
      if (a.sortIndex == null) return 1;
      if (b.sortIndex == null) return -1;
      return a.sortIndex - b.sortIndex;
    });

    const imageUrl = row.gw_product_id
      ? (productImageByProductId.get(row.gw_product_id) ?? null)
      : null;
    const productInfo = row.gw_product_id ? productInfoById.get(row.gw_product_id) : undefined;
    const productType = productInfo?.type_id ? (productTypeById.get(productInfo.type_id) ?? null) : null;
    const productCategory = productInfo?.category_id ? (productCategoryById.get(productInfo.category_id) ?? null) : null;
    const relatedAuthorities = row.gw_product_id
      ? (relatedAuthorityRowsByProductId.get(row.gw_product_id) ?? [])
          .filter((relatedRow) => relatedRow.id !== row.id)
          .map((relatedRow) => {
            const stockRow = stockByWaCodeId.get(relatedRow.id);
            const canViewAvailability =
              actor?.role === "superuser" ||
              !currentAuthorityId ||
              relatedRow.water_authority_id === currentAuthorityId ||
              visibleStockAuthorityIds.has(relatedRow.water_authority_id);

            return {
              authorityId: relatedRow.water_authority_id,
              authorityName: authorityNameById.get(relatedRow.water_authority_id) ?? "Unknown Authority",
              waCode: relatedRow.wa_code,
              waDescription: relatedRow.wa_description,
              isCurrentAuthority: relatedRow.water_authority_id === currentAuthorityId,
              availability: canViewAvailability ? (stockRow?.isAvailable ?? null) : null,
              quantity: canViewAvailability ? (stockRow?.quantity ?? null) : null,
              updatedAt: canViewAvailability ? (stockRow?.updatedAt ?? null) : null,
              canViewAvailability,
            };
          })
          .sort((left, right) => {
            const authorityCompare = left.authorityName.localeCompare(right.authorityName);
            if (authorityCompare !== 0) {
              return authorityCompare;
            }

            return left.waCode.localeCompare(right.waCode);
          })
      : [];

    return {
      id: row.id,
      waCode: row.wa_code,
      waDescription: row.wa_description,
      imageUrl,
      productName: productInfo?.name ?? null,
      productType,
      productCategory,
      productDescription: productInfo?.description ?? null,
      brand: productInfo?.brand ?? null,
      manufacturer: productInfo?.manufacturer ?? null,
      dnPrimary: productInfo?.dn_primary ?? null,
      dnSecondary: productInfo?.dn_secondary ?? null,
      angle: productInfo?.angle ?? null,
      barrel: productInfo?.barrel ?? null,
      bypass: productInfo?.bypass ?? null,
      closure: productInfo?.closure ?? null,
      coating: productInfo?.coating ?? null,
      condition: productInfo?.condition ?? null,
      disc: productInfo?.disc ?? null,
      endType: productInfo?.end_type ?? null,
      family: productInfo?.family ?? null,
      flangeType: productInfo?.flange_type ?? null,
      flanges: productInfo?.flanges ?? null,
      lengthMm: productInfo?.length_mm ?? null,
      liner: productInfo?.liner ?? null,
      odEnd: productInfo?.od_end ?? null,
      odStart: productInfo?.od_start ?? null,
      offsetType: productInfo?.offset_type ?? null,
      offtakeDn: productInfo?.offtake_dn ?? null,
      offtakeMm: productInfo?.offtake_mm ?? null,
      pressure: productInfo?.pressure ?? null,
      range: productInfo?.range ?? null,
      seal: productInfo?.seal ?? null,
      seat: productInfo?.seat ?? null,
      stem: productInfo?.stem ?? null,
      topMount: productInfo?.top_mount ?? null,
      turnsToClose: productInfo?.turns_to_close ?? null,
      wedge: productInfo?.wedge ?? null,
      weightKg: productInfo?.weight_kg ?? null,
      vendors: sortedVendors,
      relatedAuthorities,
    };
  });
}

export async function listPriceRows(limit = 20, actor?: ActorContext): Promise<PriceRowSummary[]> {
  const supabase = actor ? createAdminClient() : await createClient();

  let query = supabase
    .from("price_table")
    .select("id, vendor_code, customer_code, price, vendor_id, wa_code_id")
    .order("updated_at", { ascending: false })
    .limit(limit);

  if (actor && !isPrivilegedActor(actor)) {
    if (actor.role === "editor") {
      if (!actor.companyId) {
        return [];
      }
      query = query.eq("vendor_id", actor.companyId);
    } else if (canAccessWaProducts(actor)) {
      if (!actor.companyId) {
        return [];
      }

      const { data: waCodes, error: waCodesError } = await supabase
        .from("wa_codes")
        .select("id")
        .eq("water_authority_id", actor.companyId)
        .limit(limit * 20);

      if (waCodesError) {
        throw new Error(`Failed to scope pricing rows to WA codes: ${waCodesError.message}`);
      }

      const waCodeIds = (waCodes ?? []).map((row) => row.id);
      if (waCodeIds.length === 0) {
        return [];
      }

      query = query.in("wa_code_id", waCodeIds);
    } else {
      return [];
    }
  }

  const { data, error } = await query;

  if (error) {
    throw new Error(`Failed to load pricing rows: ${error.message}`);
  }

  return (data ?? []).map(({ id, vendor_code, customer_code, price }) => ({
    id,
    vendor_code,
    customer_code,
    price,
  }));
}

export async function listCompaniesWithBranches(limit = 100, actor?: ActorContext): Promise<CompanyWithBranches[]> {
  const supabase = actor ? createAdminClient() : await createClient();

  let companiesQuery = supabase
    .from("companies")
    .select("*")
    .order("company_name", { ascending: true })
    .limit(limit);

  if (actor && !isPrivilegedActor(actor)) {
    if (!actor.companyId) {
      return [];
    }
    companiesQuery = companiesQuery.eq("id", actor.companyId);
  }

  const { data: companies, error: companyError } = await companiesQuery;

  if (companyError) {
    throw new Error(`Failed to load companies: ${companyError.message}`);
  }

  const companyIds = (companies ?? []).map((company) => company.id);

  if (companyIds.length === 0) {
    return [];
  }

  const { data: branches, error: branchError } = await supabase
    .from("company_branches")
    .select("*")
    .in("company_id", companyIds)
    .order("branch_name", { ascending: true });

  if (branchError) {
    throw new Error(`Failed to load company branches: ${branchError.message}`);
  }

  const branchesByCompanyId = new Map<string, CompanyBranchRow[]>();

  for (const branch of branches ?? []) {
    const existing = branchesByCompanyId.get(branch.company_id) ?? [];
    existing.push(branch);
    branchesByCompanyId.set(branch.company_id, existing);
  }

  return (companies ?? []).map((company) => ({
    ...company,
    branches: branchesByCompanyId.get(company.id) ?? [],
  }));
}

export async function listCatalogProductsForActor(
  actor: ActorContext,
  limit = 500,
): Promise<CatalogProductCard[]> {
  const supabase = createAdminClient();

  const { data: products, error: productError } = await supabase
    .from("gw_products")
    .select("id, name, brand, manufacturer, is_archived, type_id, category_id, group_id")
    .eq("is_archived", false)
    .order("name", { ascending: true })
    .limit(limit);

  if (productError) {
    throw new Error(`Failed to load products: ${productError.message}`);
  }

  return (products ?? []).map((p) => ({
    id: p.id,
    name: p.name,
    brand: p.brand,
    manufacturer: p.manufacturer,
    canManage: actor.role === "superuser",
    typeId: p.type_id ?? null,
    categoryId: p.category_id ?? null,
    groupId: p.group_id ?? null,
  }));
}

export type VendorProductRow = {
  id: string;
  vendorId: string;
  vendorName: string;
  vendorCode: string | null;
  gwProductId: string;
  gwProductName: string;
  typeName: string | null;
  categoryName: string | null;
  groupName: string | null;
  salePrice: number | null;
  clearance: boolean | null;
  hideVendor: boolean | null;
};

export type VendorMapping = {
  vendorId: string;
  vendorName: string;
  vendorCode: string | null;
  salePrice: number | null;
  hideVendor: boolean | null;
};

export type GwProductWithVendors = CatalogProductCard & {
  vendors: VendorMapping[];
  vendorCount: number;
};

export async function listVendorProducts(
  limit = 500,
  actor?: ActorContext,
): Promise<VendorProductRow[]> {
  const supabase = actor ? createAdminClient() : await createClient();

  let query = supabase
    .from("vendor_products")
    .select("id, vendor_id, gw_product_id, vendor_code, sale_price_per_unit, clearance, hide_vendor")
    .order("vendor_code", { ascending: true })
    .limit(limit);

  if (actor && !isPrivilegedActor(actor)) {
    if (!actor.companyId) {
      return [];
    }
    query = query.eq("vendor_id", actor.companyId);
  }

  const { data: vendorProducts, error } = await query;

  if (error) {
    throw new Error(`Failed to load vendor products: ${error.message}`);
  }

  const rows = vendorProducts ?? [];
  if (rows.length === 0) {
    return [];
  }

  const gwProductIds = Array.from(
    new Set(rows.map((r) => r.gw_product_id).filter((id): id is string => Boolean(id))),
  );
  const vendorIds = Array.from(new Set(rows.map((r) => r.vendor_id)));

  // Fetch GW products
  const { data: gwProducts } = await supabase
    .from("gw_products")
    .select("id, name, type_id, category_id, group_id")
    .in("id", gwProductIds);

  const gwProductById = new Map(
    (gwProducts ?? []).map((p) => [p.id, { name: p.name, typeId: p.type_id, categoryId: p.category_id, groupId: p.group_id }]),
  );

  // Fetch vendors
  const { data: vendors } = await supabase
    .from("companies")
    .select("id, company_name")
    .in("id", vendorIds);

  const vendorById = new Map((vendors ?? []).map((v) => [v.id, v.company_name]));

  // Fetch taxonomy
  const typeIds = Array.from(
    new Set(
      (gwProducts ?? [])
        .map((p) => p.type_id)
        .filter((id): id is string => Boolean(id)),
    ),
  );
  const categoryIds = Array.from(
    new Set(
      (gwProducts ?? [])
        .map((p) => p.category_id)
        .filter((id): id is string => Boolean(id)),
    ),
  );
  const groupIds = Array.from(
    new Set(
      (gwProducts ?? [])
        .map((p) => p.group_id)
        .filter((id): id is string => Boolean(id)),
    ),
  );

  let typeById = new Map<string, string>();
  let categoryById = new Map<string, string>();
  let groupById = new Map<string, string>();

  if (typeIds.length > 0) {
    const { data: types } = await supabase
      .from("product_types")
      .select("id, display")
      .in("id", typeIds);
    typeById = new Map((types ?? []).map((t) => [t.id, t.display]));
  }

  if (categoryIds.length > 0) {
    const { data: categories } = await supabase
      .from("product_categories")
      .select("id, display")
      .in("id", categoryIds);
    categoryById = new Map((categories ?? []).map((c) => [c.id, c.display]));
  }

  if (groupIds.length > 0) {
    const { data: groups } = await supabase
      .from("product_groups")
      .select("id, display")
      .in("id", groupIds);
    groupById = new Map((groups ?? []).map((g) => [g.id, g.display]));
  }

  return rows
    .map((row) => {
      const gwProduct = gwProductById.get(row.gw_product_id);
      if (!gwProduct) return null;

      return {
        id: row.id,
        vendorId: row.vendor_id,
        vendorName: vendorById.get(row.vendor_id) ?? "Unknown Vendor",
        vendorCode: row.vendor_code,
        gwProductId: row.gw_product_id,
        gwProductName: gwProduct.name,
        typeName: gwProduct.typeId ? (typeById.get(gwProduct.typeId) ?? null) : null,
        categoryName: gwProduct.categoryId ? (categoryById.get(gwProduct.categoryId) ?? null) : null,
        groupName: gwProduct.groupId ? (groupById.get(gwProduct.groupId) ?? null) : null,
        salePrice: row.sale_price_per_unit,
        clearance: row.clearance,
        hideVendor: row.hide_vendor,
      };
    })
    .filter((row): row is VendorProductRow => row !== null);
}

export async function listGwProductsWithVendors(
  actor: ActorContext,
  limit = 500,
): Promise<GwProductWithVendors[]> {
  const supabase = createAdminClient();

  const { data: products, error: productError } = await supabase
    .from("gw_products")
    .select("id, name, brand, manufacturer, is_archived, type_id, category_id, group_id")
    .eq("is_archived", false)
    .neq("name", "UNMATCHED_PRODUCTS")
    .order("name", { ascending: true })
    .limit(limit);

  if (productError) {
    throw new Error(`Failed to load products: ${productError.message}`);
  }

  const rows = products ?? [];

  if (rows.length === 0) {
    return [];
  }

  const gwProductIds = rows.map((p) => p.id);

  // Fetch vendor products mapped to these GW products
  const { data: vendorProducts } = await supabase
    .from("vendor_products")
    .select("gw_product_id, vendor_id, vendor_code, sale_price_per_unit, hide_vendor")
    .in("gw_product_id", gwProductIds);

  // Fetch vendor names
  const vendorIds = Array.from(
    new Set((vendorProducts ?? []).map((vp) => vp.vendor_id).filter((id): id is string => Boolean(id))),
  );

  let vendorById = new Map<string, string>();
  if (vendorIds.length > 0) {
    const { data: vendors } = await supabase
      .from("companies")
      .select("id, company_name")
      .in("id", vendorIds);
    vendorById = new Map((vendors ?? []).map((v) => [v.id, v.company_name]));
  }

  // Group vendor products by GW product
  const vendorsByGwProductId = new Map<string, VendorMapping[]>();
  for (const vp of vendorProducts ?? []) {
    const existing = vendorsByGwProductId.get(vp.gw_product_id) ?? [];
    existing.push({
      vendorId: vp.vendor_id,
      vendorName: vendorById.get(vp.vendor_id) ?? "Unknown Vendor",
      vendorCode: vp.vendor_code,
      salePrice: vp.sale_price_per_unit,
      hideVendor: vp.hide_vendor,
    });
    vendorsByGwProductId.set(vp.gw_product_id, existing);
  }

  return rows.map((p) => ({
    id: p.id,
    name: p.name,
    brand: p.brand,
    manufacturer: p.manufacturer,
    canManage: actor.role === "superuser",
    typeId: p.type_id ?? null,
    categoryId: p.category_id ?? null,
    groupId: p.group_id ?? null,
    vendors: vendorsByGwProductId.get(p.id) ?? [],
    vendorCount: (vendorsByGwProductId.get(p.id) ?? []).length,
  }));
}
