import type { Database } from "@/lib/supabase/database.types";

export type ActorRole = "admin" | "editor" | "user" | "wa_user" | "superuser";
export type SuperuserOverrideRole = Exclude<ActorRole, "superuser">;
export type CompanyType = Database["public"]["Enums"]["company_type"];

export type ActorContext = {
  userId: string;
  email: string | null;
  baseRole: ActorRole;
  role: ActorRole;
  companyId: string | null;
  companyName: string | null;
  companyTypes: CompanyType[];
  isImpersonating: boolean;
  canImpersonate: boolean;
  overrideRole: SuperuserOverrideRole | null;
  overrideCompanyId: string | null;
};

export function isWaterAuthorityActor(actor: Pick<ActorContext, "companyTypes">): boolean {
  return actor.companyTypes.includes("water_authority");
}

export function canAccessSecuritySettings(actor: Pick<ActorContext, "role">): boolean {
  return actor.role === "superuser";
}

export function canAccessWaProducts(actor: Pick<ActorContext, "role" | "companyTypes">): boolean {
  if (actor.role === "superuser") {
    return true;
  }

  return isWaterAuthorityActor(actor);
}