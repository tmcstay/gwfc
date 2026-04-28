import { getActorContext } from "@/lib/auth/actor";
import { listGwProductsWithVendors } from "@/lib/data/catalog";
import { ProductsClient } from "./products-client";

export default async function ProductsPage() {
  const actor = await getActorContext();
  const products = await listGwProductsWithVendors(actor, 1000);

  return (
    <section className="rounded-2xl border bg-card/80 p-6">
      <h1 className="text-2xl font-semibold tracking-tight">Products</h1>
      <p className="mt-1 text-sm text-muted-foreground">
        Showing all GW products. Click the vendor count badge to see which vendors have mapped to each product.
      </p>

      <ProductsClient products={products} />
    </section>
  );
}
