import { redirect } from "next/navigation";

import { getActorContext } from "@/lib/auth/actor";
import { canAccessSecuritySettings } from "@/lib/auth/actor-shared";

function ruleCard(title: string, body: string) {
  return (
    <article className="rounded-2xl border bg-card/80 p-5">
      <h2 className="text-lg font-medium">{title}</h2>
      <p className="mt-2 text-sm text-muted-foreground">{body}</p>
    </article>
  );
}

export default async function SecuritySettingsPage() {
  const actor = await getActorContext();

  if (!canAccessSecuritySettings(actor)) {
    redirect("/dashboard");
  }

  return (
    <section className="space-y-5">
      <div className="rounded-2xl border bg-card/80 p-6">
        <p className="text-xs uppercase tracking-[0.2em] text-muted-foreground">Settings</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight">Security</h1>
        <p className="mt-2 max-w-3xl text-sm text-muted-foreground">
          Superuser-only security overview for access behavior across products, water authority data, pricing,
          and global impersonation overrides.
        </p>
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        {ruleCard(
          "Global Override",
          "The dashboard override sets the active company and role for the current session. That override applies across navigation, server-side data queries, and page-level access checks."
        )}
        {ruleCard(
          "WA Access",
          "Only superusers and companies marked as water authorities can access WA Codes. Non-superuser WA users are scoped to their own authority records only."
        )}
        {ruleCard(
          "Vendor Product Visibility",
          "Vendor-side users can view vendor products, but manage permissions stay limited to their own company rows unless the actor is a superuser."
        )}
        {ruleCard(
          "Restricted Settings",
          "This page is intentionally hidden from non-superusers in the app navigation and also server-guarded to prevent direct URL access."
        )}
      </div>

      <article className="rounded-2xl border border-dashed bg-card/70 p-5 text-sm text-muted-foreground">
        Active session: <span className="font-medium text-foreground">{actor.email ?? "Unknown user"}</span>
        <br />
        Effective actor: <span className="font-medium text-foreground">{actor.role}</span>
        {actor.companyName ? <span className="font-medium text-foreground"> {`@ ${actor.companyName}`}</span> : null}
        {actor.isImpersonating ? (
          <>
            <br />
            Override source: <span className="font-medium text-foreground">dashboard test mode</span>
          </>
        ) : null}
      </article>
    </section>
  );
}