import { redirect } from "next/navigation";

import { getActorContext } from "@/lib/auth/actor";
import { canAccessWaProducts } from "@/lib/auth/actor-shared";
import { listWaCodesWithPricing } from "@/lib/data/catalog";
import { WaCodesTable } from "./wa-codes-table";

export default async function WaCodesPage() {
  const actor = await getActorContext();

  if (!canAccessWaProducts(actor)) {
    redirect("/dashboard");
  }

  const waCodes = await listWaCodesWithPricing(200, actor);

  return <WaCodesTable waCodes={waCodes} />;
}

