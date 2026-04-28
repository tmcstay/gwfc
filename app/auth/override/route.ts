import { NextResponse } from "next/server";

const allowedRoles = new Set(["admin", "editor", "user", "wa_user"]);

export async function GET(request: Request) {
  const requestUrl = new URL(request.url);
  const companyId = requestUrl.searchParams.get("companyId") ?? "";
  const role = requestUrl.searchParams.get("role") ?? "";
  const clear = requestUrl.searchParams.get("clear") === "1";
  const next = requestUrl.searchParams.get("next") ?? "/dashboard";
  const safeNext = next.startsWith("/") ? next : "/dashboard";

  const response = NextResponse.redirect(new URL(safeNext, requestUrl.origin));

  if (clear || !companyId || !allowedRoles.has(role)) {
    response.cookies.set("gwfc_override", "", {
      path: "/",
      sameSite: "lax",
      httpOnly: true,
      maxAge: 0,
    });

    return response;
  }

  response.cookies.set("gwfc_override", JSON.stringify({ companyId, role }), {
    path: "/",
    sameSite: "lax",
    httpOnly: true,
    maxAge: 60 * 60 * 24,
  });

  return response;
}