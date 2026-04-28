import { NextRequest, NextResponse } from "next/server";
import { getProductGroups, getProductGroupsByCategories } from "@/lib/data/taxonomy";

export async function GET(request: NextRequest) {
  const { searchParams } = request.nextUrl;
  const categoryIdsParam = searchParams.get("categoryIds");
  const categoryId = searchParams.get("categoryId");

  const ids = categoryIdsParam
    ? categoryIdsParam.split(",").filter(Boolean)
    : categoryId
      ? [categoryId]
      : null;

  if (!ids || ids.length === 0) {
    return NextResponse.json(
      { error: "categoryId or categoryIds is required" },
      { status: 400 }
    );
  }
  try {
    const groups =
      ids.length === 1
        ? await getProductGroups(ids[0])
        : await getProductGroupsByCategories(ids);
    return NextResponse.json(groups);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
