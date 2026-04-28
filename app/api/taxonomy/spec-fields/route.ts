import { NextRequest, NextResponse } from "next/server";
import { getApplicableSpecFields } from "@/lib/data/taxonomy";

export async function GET(request: NextRequest) {
  const { searchParams } = request.nextUrl;
  const typeId = searchParams.get("typeId");
  const categoryId = searchParams.get("categoryId");
  const groupId = searchParams.get("groupId");

  if (!typeId || !categoryId || !groupId) {
    return NextResponse.json(
      { error: "typeId, categoryId and groupId are all required" },
      { status: 400 }
    );
  }
  try {
    const specFields = await getApplicableSpecFields(typeId, categoryId, groupId);
    return NextResponse.json(specFields);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
