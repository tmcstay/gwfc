import Link from "next/link";

import { getActorContext } from "@/lib/auth/actor";
import type { CompanyBranchRow, CompanyRow } from "@/lib/data/catalog";
import { listCompaniesWithBranches } from "@/lib/data/catalog";

const defaultHiddenCompanyFields: Array<keyof CompanyRow> = [
  "id",
  "created_at",
  "updated_at",
];

const defaultHiddenBranchFields: Array<keyof CompanyBranchRow> = [
  "id",
  "company_id",
  "created_at",
  "updated_at",
];

function formatFieldValue(value: unknown): string {
  if (value === null || value === undefined) {
    return "-";
  }

  if (Array.isArray(value)) {
    return value.length > 0 ? value.join(", ") : "-";
  }

  if (typeof value === "boolean") {
    return value ? "true" : "false";
  }

  return String(value);
}

function toTitle(input: string): string {
  return input
    .split("_")
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(" ");
}

function renderFieldGrid<T extends Record<string, unknown>>(
  record: T,
  hiddenFields: Array<keyof T>,
) {
  return (
    <dl className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
      {(Object.keys(record) as Array<keyof T>)
        .filter((field) => !hiddenFields.includes(field))
        .map((field) => (
          <div key={String(field)} className="rounded-lg border bg-background/70 p-3">
            <dt className="text-xs uppercase tracking-[0.12em] text-muted-foreground">
              {toTitle(String(field))}
            </dt>
            <dd className="mt-1 break-words text-sm">{formatFieldValue(record[field])}</dd>
          </div>
        ))}
    </dl>
  );
}

type CompaniesPageProps = {
  searchParams?: {
    system?: string;
  };
};

export default async function CompaniesPage({ searchParams }: CompaniesPageProps) {
  const actor = await getActorContext();
  const showAllFields = searchParams?.system === "1";
  const hiddenCompanyFields = showAllFields ? [] : defaultHiddenCompanyFields;
  const hiddenBranchFields = showAllFields ? [] : defaultHiddenBranchFields;

  const companies = await listCompaniesWithBranches(100, actor);

  return (
    <section className="rounded-2xl border bg-card/80 p-6">
      <h1 className="text-2xl font-semibold tracking-tight">Companies</h1>
      <p className="mt-1 text-sm text-muted-foreground">
        Expand each company to view all fields and nested branch details.
      </p>

      <div className="mt-3 flex items-center gap-2 text-sm">
        <span className="text-muted-foreground">Field mode:</span>
        <Link href="/companies" className="rounded-full border bg-background px-3 py-1 hover:bg-muted">
          Business view
        </Link>
        <Link
          href="/companies?system=1"
          className="rounded-full border bg-background px-3 py-1 hover:bg-muted"
        >
          Show all fields
        </Link>
      </div>

      {companies.length === 0 ? (
        <p className="mt-5 text-sm text-muted-foreground">No companies visible for this user.</p>
      ) : (
        <div className="mt-5 space-y-3">
          {companies.map((company) => (
            <details key={company.id} className="rounded-xl border bg-background/60 p-4">
              <summary className="cursor-pointer list-none">
                <div className="flex flex-wrap items-center gap-2">
                  <h2 className="text-lg font-medium">{company.company_name}</h2>
                  <span className="rounded-full bg-secondary px-2.5 py-1 text-xs text-muted-foreground">
                    {company.branches.length} branch{company.branches.length === 1 ? "" : "es"}
                  </span>
                </div>
                {showAllFields ? (
                  <p className="mt-1 text-xs text-muted-foreground">{company.id}</p>
                ) : null}
              </summary>

              <div className="mt-4">
                {renderFieldGrid(
                  company,
                  hiddenCompanyFields,
                )}
              </div>

              <div className="mt-5">
                <h3 className="text-sm font-semibold">Branches</h3>

                {company.branches.length === 0 ? (
                  <p className="mt-2 text-sm text-muted-foreground">No branches for this company.</p>
                ) : (
                  <div className="mt-3 space-y-3">
                    {company.branches.map((branch) => (
                      <details key={branch.id} className="rounded-lg border p-3">
                        <summary className="cursor-pointer list-none text-sm font-medium">
                          {branch.branch_name}
                        </summary>
                        <div className="mt-3">
                          {renderFieldGrid(
                            branch,
                            hiddenBranchFields,
                          )}
                        </div>
                      </details>
                    ))}
                  </div>
                )}
              </div>
            </details>
          ))}
        </div>
      )}

      <div className="mt-5 rounded-lg border border-dashed p-3 text-xs text-muted-foreground">
        To customize hidden fields, edit <span className="font-mono">defaultHiddenCompanyFields</span> and
        <span className="font-mono"> defaultHiddenBranchFields</span> in this file.
      </div>
    </section>
  );
}
