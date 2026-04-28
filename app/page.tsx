import Link from "next/link";

import { createClient } from "@/lib/supabase/server";

export default async function Home() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  return (
    <main className="relative min-h-screen overflow-hidden">
      <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(90rem_50rem_at_0%_-10%,_color-mix(in_oklab,var(--primary)_20%,transparent),transparent),radial-gradient(80rem_45rem_at_100%_10%,_color-mix(in_oklab,var(--accent)_30%,transparent),transparent)]" />

      <section className="relative mx-auto flex min-h-screen w-full max-w-5xl flex-col justify-center px-6 py-12 sm:px-10">
        <div className="max-w-3xl rounded-3xl border bg-card/80 p-8 shadow-sm backdrop-blur sm:p-10">
          <p className="text-xs uppercase tracking-[0.24em] text-muted-foreground">GWFC Digital Workspace</p>
          <h1 className="mt-3 text-4xl font-semibold tracking-tight sm:text-5xl">
            Specification-driven water infrastructure catalog
          </h1>
          <p className="mt-5 text-base text-muted-foreground sm:text-lg">
            Centralize companies, product taxonomy, WA mapping, and commercial pricing in one operational workspace.
          </p>

          <div className="mt-7 flex flex-wrap gap-2">
            {user ? (
              <Link
                href="/dashboard"
                className="inline-flex h-10 items-center justify-center rounded-full bg-primary px-5 text-sm font-medium text-primary-foreground transition hover:bg-primary/85"
              >
                Open dashboard
              </Link>
            ) : (
              <>
                <Link
                  href="/signup"
                  className="inline-flex h-10 items-center justify-center rounded-full bg-primary px-5 text-sm font-medium text-primary-foreground transition hover:bg-primary/85"
                >
                  Create account
                </Link>
                <Link
                  href="/login"
                  className="inline-flex h-10 items-center justify-center rounded-full border border-border bg-background px-5 text-sm font-medium transition hover:bg-muted"
                >
                  Sign in
                </Link>
              </>
            )}
          </div>

          <div className="mt-8 grid gap-3 text-sm sm:grid-cols-3">
            <article className="rounded-xl border bg-background/75 p-4">
              <p className="font-medium">Master Data</p>
              <p className="mt-1 text-muted-foreground">Companies, products, and specs in one source of truth.</p>
            </article>
            <article className="rounded-xl border bg-background/75 p-4">
              <p className="font-medium">WA Mapping</p>
              <p className="mt-1 text-muted-foreground">Water authority code relationships with criticality tracking.</p>
            </article>
            <article className="rounded-xl border bg-background/75 p-4">
              <p className="font-medium">Commercial Layer</p>
              <p className="mt-1 text-muted-foreground">Vendor pricing and customer code context for fast quoting.</p>
            </article>
          </div>

          <p className="mt-6 text-xs text-muted-foreground">
            Session: <span className="font-mono">{user?.email ?? "not signed in"}</span>
          </p>
        </div>
      </section>
    </main>
  );
}
