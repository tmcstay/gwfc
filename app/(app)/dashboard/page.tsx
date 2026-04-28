import Link from "next/link";

import { SuperuserTestMode } from "@/components/superuser-test-mode";
import { getActorContext } from "@/lib/auth/actor";
import { canAccessWaProducts } from "@/lib/auth/actor-shared";
import { listActiveGwProducts, listCompanies, listPriceRows, listWaCodes } from "@/lib/data/catalog";
import { createAdminClient } from "@/lib/supabase/admin";

function statCard(label: string, value: number, hint: string) {
  return (
    <article className="rounded-2xl border bg-card/80 p-5">
      <p className="text-xs uppercase tracking-[0.2em] text-muted-foreground">{label}</p>
      <p className="mt-2 text-3xl font-semibold">{value}</p>
      <p className="mt-2 text-sm text-muted-foreground">{hint}</p>
    </article>
  );
}

export default async function DashboardPage() {
  const actor = await getActorContext();

  const [companies, products, waCodes, prices] = await Promise.all([
    listCompanies(8, actor),
    listActiveGwProducts(8, actor),
    listWaCodes(8, actor),
    listPriceRows(8, actor),
  ]);

  let overrideCompanies: Array<{ id: string; name: string }> = [];
  if (actor.canImpersonate) {
    const admin = createAdminClient();
    const { data } = await admin
      .from("companies")
      .select("id, company_name")
      .order("company_name", { ascending: true })
      .limit(500);

    overrideCompanies = (data ?? []).map((company) => ({
      id: company.id,
      name: company.company_name,
    }));
  }

  return (
    <section className="space-y-5">
      <SuperuserTestMode actor={actor} companies={overrideCompanies} nextPath="/dashboard" />

      <div className="rounded-2xl border bg-card/80 p-6">
        <p className="text-xs uppercase tracking-[0.2em] text-muted-foreground">Overview</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight">Operations Dashboard</h1>
        <p className="mt-2 max-w-2xl text-sm text-muted-foreground">
          A live snapshot of your product master data, WA mapping, and commercial pricing records.
        </p>
      </div>

      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        {statCard("Companies", companies.length, "Vendors, customers, and water authorities")}
        {statCard("GW Products", products.length, "Canonical product master currently visible")}
        {statCard("WA Codes", waCodes.length, "Authority code mappings in scope")}
        {statCard("Price Rows", prices.length, "Vendor pricing relationships available")}
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <article className="rounded-2xl border bg-card/80 p-5">
          <h2 className="text-lg font-medium">Quick Actions</h2>
          <ul className="mt-3 grid gap-2 text-sm">
            <li><Link className="text-primary hover:underline" href="/companies">Review company master data</Link></li>
            <li><Link className="text-primary hover:underline" href="/products">Audit active products and metadata</Link></li>
            {canAccessWaProducts(actor) ? (
              <li><Link className="text-primary hover:underline" href="/wa-codes">Inspect WA mappings and critical flags</Link></li>
            ) : null}
            <li><Link className="text-primary hover:underline" href="/pricing">Validate pricing table records</Link></li>
          </ul>
        </article>

        <article className="rounded-2xl border bg-card/80 p-5">
          <h2 className="text-lg font-medium">Data Freshness</h2>
          <p className="mt-3 text-sm text-muted-foreground">
            This page is server-rendered and reads directly from Supabase under your current session policies.
          </p>
          <p className="mt-2 text-sm text-muted-foreground">
            If counts look low, verify role access and RLS policy coverage for your user profile.
          </p>
        </article>
      </div>
    </section>
  );
}
