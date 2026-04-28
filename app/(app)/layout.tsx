import Link from "next/link";
import { redirect } from "next/navigation";

import { AppNav } from "@/components/app/app-nav";
import { Button } from "@/components/ui/button";
import { signOut } from "@/app/auth/actions";
import { getActorContext } from "@/lib/auth/actor";
import { createClient } from "@/lib/supabase/server";

export default async function AuthenticatedLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/login?error=Please%20sign%20in%20to%20continue");
  }

  const actor = await getActorContext();
  const actorSummary = actor.companyName ? `${actor.role} @ ${actor.companyName}` : actor.role;
  const actorSummaryLabel = actor.isImpersonating ? `Viewing as ${actorSummary}` : actorSummary;

  return (
    <div className="relative min-h-screen overflow-hidden">
      <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(90rem_40rem_at_10%_-10%,_color-mix(in_oklab,var(--primary)_12%,transparent),transparent),radial-gradient(80rem_40rem_at_100%_0%,_color-mix(in_oklab,var(--accent)_18%,transparent),transparent)]" />

      <div className="relative mx-auto flex min-h-screen w-full max-w-7xl flex-col px-4 py-6 sm:px-6 sm:py-8">
        <header className="rounded-2xl border bg-card/70 p-4 backdrop-blur sm:p-5">
          <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <Link href="/dashboard" className="text-2xl font-semibold tracking-tight">
                GWFC Platform
              </Link>
              <p className="text-sm text-muted-foreground">Water infrastructure catalog and pricing workflow</p>
            </div>

            <div className="flex items-center gap-3">
              <div className="hidden items-end gap-1 text-right sm:flex sm:flex-col">
                <span className="rounded-full bg-secondary px-3 py-1 text-xs text-muted-foreground">
                  {user.email}
                </span>
                <span className="text-xs font-medium text-foreground/80">
                  {actorSummaryLabel}
                </span>
              </div>
              <form action={signOut}>
                <Button type="submit" variant="outline">
                  Sign out
                </Button>
              </form>
            </div>
          </div>

          <div className="mt-4">
            <AppNav actor={actor} />
          </div>
        </header>

        <main className="mt-6 flex-1">{children}</main>
      </div>
    </div>
  );
}
