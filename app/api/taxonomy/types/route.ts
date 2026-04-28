import { NextResponse } from "next/server";
import { getProductTypes } from "@/lib/data/taxonomy";

export async function GET() {
  try {
    const types = await getProductTypes();
    return NextResponse.json(types);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
