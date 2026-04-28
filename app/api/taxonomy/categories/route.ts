import { NextRequest, NextResponse } from "next/server";
import { getProductCategories, getProductCategoriesByTypes } from "@/lib/data/taxonomy";

export async function GET(request: NextRequest) {
  const { searchParams } = request.nextUrl;
  const typeIdsParam = searchParams.get("typeIds");
  const typeId = searchParams.get("typeId");

  const ids = typeIdsParam
    ? typeIdsParam.split(",").filter(Boolean)
    : typeId
      ? [typeId]
      : null;

  if (!ids || ids.length === 0) {
    return NextResponse.json({ error: "typeId or typeIds is required" }, { status: 400 });
  }
  try {
    const categories =
      ids.length === 1
        ? await getProductCategories(ids[0])
        : await getProductCategoriesByTypes(ids);
    return NextResponse.json(categories);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
