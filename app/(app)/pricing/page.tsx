import { getActorContext } from "@/lib/auth/actor";
import { listPriceRows } from "@/lib/data/catalog";

export default async function PricingPage() {
  const actor = await getActorContext();
  const prices = await listPriceRows(50, actor);

  return (
    <section className="rounded-2xl border bg-card/80 p-6">
      <h1 className="text-2xl font-semibold tracking-tight">Pricing</h1>
      <p className="mt-1 text-sm text-muted-foreground">Vendor pricing rows by WA code relationship.</p>

      <div className="mt-5 overflow-x-auto">
        <table className="w-full min-w-[700px] text-left text-sm">
          <thead>
            <tr className="border-b text-muted-foreground">
              <th className="py-2 pr-3 font-medium">Vendor Code</th>
              <th className="py-2 pr-3 font-medium">Customer Code</th>
              <th className="py-2 pr-3 font-medium">Price</th>
            </tr>
          </thead>
          <tbody>
            {prices.length === 0 ? (
              <tr>
                <td className="py-4 text-muted-foreground" colSpan={3}>No pricing rows visible for this user.</td>
              </tr>
            ) : (
              prices.map((row) => (
                <tr key={row.id} className="border-b/60">
                  <td className="py-3 pr-3 font-mono">{row.vendor_code || "-"}</td>
                  <td className="py-3 pr-3 font-mono text-muted-foreground">{row.customer_code || "-"}</td>
                  <td className="py-3 pr-3">${Number(row.price).toFixed(2)}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </section>
  );
}
