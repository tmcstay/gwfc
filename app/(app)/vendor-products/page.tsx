import Link from "next/link";
import { getActorContext } from "@/lib/auth/actor";
import { listVendorProducts } from "@/lib/data/catalog";
import { Button } from "@/components/ui/button";
import { VendorProductsClient } from "./vendor-products-client";

export default async function VendorProductsPage() {
  const actor = await getActorContext();
  const products = await listVendorProducts(1000, actor);

  return (
    <section className="rounded-2xl border bg-card/80 p-6">
      <h1 className="text-2xl font-semibold tracking-tight">Vendor Products</h1>
      <p className="mt-1 text-sm text-muted-foreground">
        Browse all vendor products mapped to GW products. Filter by vendor and clearance status.
      </p>

      <VendorProductsClient products={products} />
    </section>
  );
}
