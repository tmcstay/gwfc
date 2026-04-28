"use client";

import { useMemo, useState } from "react";
import { ChevronDown, ChevronUp } from "lucide-react";
import { usePathname } from "next/navigation";

import type { ActorContext, SuperuserOverrideRole } from "@/lib/auth/actor-shared";
import { cn } from "@/lib/utils";

type Company = {
  id: string;
  name: string;
};

type Props = {
  actor: ActorContext;
  companies: Company[];
  nextPath?: string;
};

const ROLE_OPTIONS = [
  { value: "admin", label: "Admin" },
  { value: "editor", label: "Editor" },
  { value: "user", label: "User" },
  { value: "wa_user", label: "WA User" },
] as const;

export function SuperuserTestMode({ actor, companies, nextPath }: Props) {
  const pathname = usePathname();
  const [expanded, setExpanded] = useState(actor.isImpersonating);
  const [companyId, setCompanyId] = useState<string>(actor.overrideCompanyId ?? "");
  const [role, setRole] = useState<SuperuserOverrideRole | "">(actor.overrideRole ?? "");
  const [submitting, setSubmitting] = useState(false);

  const redirectPath = nextPath ?? pathname ?? "/dashboard";

  const selectedCompanyName = useMemo(
    () => companies.find((company) => company.id === companyId)?.name ?? actor.companyName ?? null,
    [actor.companyName, companies, companyId]
  );
  const selectedRoleLabel = ROLE_OPTIONS.find((option) => option.value === role)?.label ?? null;
  const isActive = actor.isImpersonating && Boolean(actor.overrideCompanyId && actor.overrideRole);
  const isReady = Boolean(companyId && role);

  if (!actor.canImpersonate) return null;

  const handleApply = () => {
    if (!companyId || !role) {
      return;
    }

    setSubmitting(true);
    window.location.assign(
      `/auth/override?companyId=${encodeURIComponent(companyId)}&role=${encodeURIComponent(role)}&next=${encodeURIComponent(redirectPath)}`
    );
  };

  const handleClear = () => {
    setCompanyId("");
    setRole("");
    setSubmitting(true);
    window.location.assign(`/auth/override?clear=1&next=${encodeURIComponent(redirectPath)}`);
  };

  return (
    <div className="mb-6 rounded-lg border border-amber-200 bg-amber-50/50 p-4">
      <button
        type="button"
        onClick={() => setExpanded(!expanded)}
        aria-expanded={expanded}
        className="flex w-full items-center justify-between gap-3 rounded-md text-left transition-colors hover:bg-amber-100/60 focus:outline-none focus:ring-2 focus:ring-amber-500/40"
      >
        <div>
          <div className="font-semibold text-amber-900">Superuser Test Mode</div>
          <div className="text-xs text-amber-800/80">
            {isActive
              ? `${selectedRoleLabel} @ ${selectedCompanyName ?? "Selected company"}`
              : expanded
                ? "Hide company and role override"
                : "Show company and role override"}
          </div>
        </div>

        <span className="inline-flex items-center gap-2 rounded-full border border-amber-300 bg-white px-3 py-1 text-xs font-medium text-amber-900">
          {expanded ? "Hide" : "Show"}
          {expanded ? (
            <ChevronUp className="h-4 w-4 text-amber-700" />
          ) : (
            <ChevronDown className="h-4 w-4 text-amber-700" />
          )}
        </span>
      </button>

      {expanded && (
        <div className="mt-4 space-y-3 border-t border-amber-200 pt-4">
          <div className="grid gap-3 sm:grid-cols-2">
            <div className="space-y-1">
              <label className="text-sm font-medium text-amber-900">Company</label>
              <select
                value={companyId}
                onChange={(e) => setCompanyId(e.target.value)}
                className={cn(
                  "w-full rounded border border-amber-300 bg-white px-2 py-1.5 text-sm transition-colors",
                  "hover:border-amber-400 focus:border-amber-500 focus:outline-none focus:ring-1 focus:ring-amber-500"
                )}
              >
                <option value="">Select company...</option>
                {companies.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </div>

            <div className="space-y-1">
              <label className="text-sm font-medium text-amber-900">Role</label>
              <select
                value={role}
                onChange={(e) => setRole(e.target.value as SuperuserOverrideRole | "")}
                className={cn(
                  "w-full rounded border border-amber-300 bg-white px-2 py-1.5 text-sm transition-colors",
                  "hover:border-amber-400 focus:border-amber-500 focus:outline-none focus:ring-1 focus:ring-amber-500"
                )}
              >
                <option value="">Select role...</option>
                {ROLE_OPTIONS.map((opt) => (
                  <option key={opt.value} value={opt.value}>
                    {opt.label}
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="flex gap-2 pt-2">
            <button
              type="button"
              onClick={handleApply}
              disabled={!isReady || submitting}
              className={cn(
                "rounded px-3 py-1.5 text-sm font-medium transition-colors",
                isReady && !submitting
                  ? "bg-amber-600 text-white hover:bg-amber-700"
                  : "bg-amber-200 text-amber-400 cursor-not-allowed"
              )}
            >
              {submitting ? "Applying..." : "OK"}
            </button>
            <button
              type="button"
              onClick={handleClear}
              disabled={submitting}
              className="rounded px-3 py-1.5 text-sm font-medium text-amber-700 transition-colors hover:bg-amber-200 disabled:cursor-not-allowed disabled:opacity-60"
            >
              Clear
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
