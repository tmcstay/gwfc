import { NextResponse } from "next/server";

const allowed = new Set(["off", "vendor_iplex", "vendor_derwent", "wa_sew"]);

export async function GET(request: Request) {
  const requestUrl = new URL(request.url);
  const persona = requestUrl.searchParams.get("persona") ?? "off";
  const next = requestUrl.searchParams.get("next") ?? "/products";
  const safeNext = next.startsWith("/") ? next : "/products";

  const response = NextResponse.redirect(new URL(safeNext, requestUrl.origin));

  if (allowed.has(persona)) {
    response.cookies.set("gwfc_actor", persona, {
      path: "/",
      sameSite: "lax",
      httpOnly: false,
      maxAge: 60 * 60 * 24,
    });
  }

  return response;
}
