import { cookies } from "next/headers";

import { type ActorContext, type ActorRole, type CompanyType, type SuperuserOverrideRole } from "@/lib/auth/actor-shared";
import { createAdminClient } from "@/lib/supabase/admin";
import { createClient } from "@/lib/supabase/server";
import type { Database } from "@/lib/supabase/database.types";

type ProfileRole = Database["public"]["Enums"]["user_role"] | "editor" | "user";

type OverrideCookie = {
  companyId: string;
  role: SuperuserOverrideRole;
};

function normalizeActorRole(value: string | null | undefined): ActorRole {
  if (value === "admin" || value === "editor" || value === "user" || value === "wa_user" || value === "superuser") {
    return value;
  }

  if (value === "vendor") {
    return "editor";
  }

  if (value === "customer") {
    return "user";
  }

  return "user";
}

function isOverrideRole(value: string | null | undefined): value is SuperuserOverrideRole {
  return value === "admin" || value === "editor" || value === "user" || value === "wa_user";
}

function parseOverrideCookie(value: string | undefined): OverrideCookie | null {
  if (!value) {
    return null;
  }

  try {
    const parsed = JSON.parse(value) as Partial<OverrideCookie>;
    if (typeof parsed.companyId === "string" && isOverrideRole(parsed.role)) {
      return {
        companyId: parsed.companyId,
        role: parsed.role,
      };
    }
  } catch {
    return null;
  }

  return null;
}

export async function getActorContext(): Promise<ActorContext> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    throw new Error("User is not authenticated");
  }

  const { data: profile } = await supabase
    .from("profiles")
    .select("role, company_id")
    .eq("id", user.id)
    .maybeSingle();

  const baseRole = normalizeActorRole((profile?.role as ProfileRole | null | undefined) ?? null);
  const canImpersonate = baseRole === "superuser";
  const override = canImpersonate
    ? parseOverrideCookie(cookies().get("gwfc_override")?.value)
    : null;

  let role: ActorRole = baseRole;
  let companyId: string | null = profile?.company_id ?? null;
  let companyName: string | null = null;
  let companyTypes: CompanyType[] = [];
  let isImpersonating = false;

  const admin = createAdminClient();

  if (override) {
    role = override.role;
    companyId = override.companyId;
    isImpersonating = true;
  }

  if (companyId) {
    const { data: companyRow } = await admin
      .from("companies")
      .select("company_name, company_types")
      .eq("id", companyId)
      .maybeSingle();
    companyName = companyRow?.company_name ?? null;
    companyTypes = companyRow?.company_types ?? [];
  }

  return {
    userId: user.id,
    email: user.email ?? null,
    baseRole,
    role,
    companyId,
    companyName,
    companyTypes,
    isImpersonating,
    canImpersonate,
    overrideRole: override?.role ?? null,
    overrideCompanyId: override?.companyId ?? null,
  };
}
