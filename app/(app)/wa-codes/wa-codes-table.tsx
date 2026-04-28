"use client";

import Image from "next/image";
import { Package, X } from "lucide-react";
import { useEffect, useState } from "react";

import type { WaCodePricingRow, WaCodeRelatedAuthorityRow, WaCodeVendorPriceRow } from "@/lib/data/catalog";

type WaCodesTableProps = {
  waCodes: WaCodePricingRow[];
};

function hasValue(value: unknown): boolean {
  if (value == null) return false;
  if (typeof value === "string") return value.trim().length > 0;
  return true;
}

function asDisplay(value: unknown): string {
  if (value == null) return "";
  return String(value);
}

function formatUpdatedAt(value: string | null): string {
  if (!value) {
    return "No updates";
  }

  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) {
    return "No updates";
  }

  return parsed.toLocaleDateString("en-AU", {
    day: "2-digit",
    month: "short",
    year: "numeric",
  });
}

function availabilityValue(row: WaCodeRelatedAuthorityRow): string {
  if (!row.canViewAvailability) {
    return "Hidden";
  }

  if (row.quantity != null) {
    return String(row.quantity);
  }

  if (row.availability === true) {
    return "Yes";
  }

  return "0";
}

export function WaCodesTable({ waCodes }: WaCodesTableProps) {
  const [activeView, setActiveView] = useState<"wa" | "vendor">("wa");
  const [selectedCompareWa, setSelectedCompareWa] = useState<WaCodePricingRow | null>(null);
  const [showVendorCodes, setShowVendorCodes] = useState(true);
  const [showSharedGwProducts, setShowSharedGwProducts] = useState(false);

  useEffect(() => {
    if (!selectedCompareWa) {
      return;
    }

    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setSelectedCompareWa(null);
      }
    };

    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [selectedCompareWa]);

  const compareFieldRows = selectedCompareWa
    ? [
        { label: "Vendor Code", valueFor: (vendor: WaCodeVendorPriceRow) => vendor.vendorCode },
        {
          label: "Price",
          valueFor: (vendor: WaCodeVendorPriceRow) =>
            vendor.price == null ? null : `$${vendor.price.toFixed(2)}`,
        },
        { label: "Country of Origin", valueFor: (vendor: WaCodeVendorPriceRow) => vendor.countryOfOrigin },
        { label: "Bolts and Nuts", valueFor: (vendor: WaCodeVendorPriceRow) => vendor.boltsNuts },
        { label: "Bolts Quantity", valueFor: (vendor: WaCodeVendorPriceRow) => vendor.boltsQty },
        { label: "Product Name", valueFor: () => selectedCompareWa.productName },
        { label: "Product Type", valueFor: () => selectedCompareWa.productType },
        { label: "Product Category", valueFor: () => selectedCompareWa.productCategory },
        { label: "DN Primary", valueFor: () => selectedCompareWa.dnPrimary },
        { label: "Product Description", valueFor: () => selectedCompareWa.productDescription },
        { label: "Brand", valueFor: () => selectedCompareWa.brand },
        { label: "Manufacturer", valueFor: () => selectedCompareWa.manufacturer },
        { label: "Vendor Description", valueFor: (vendor: WaCodeVendorPriceRow) => vendor.vendorDescription },
        { label: "Angle", valueFor: () => selectedCompareWa.angle },
        { label: "Barrel", valueFor: () => selectedCompareWa.barrel },
        { label: "Bypass", valueFor: () => selectedCompareWa.bypass },
        { label: "Closure", valueFor: () => selectedCompareWa.closure },
        { label: "Coating", valueFor: () => selectedCompareWa.coating },
        { label: "Condition", valueFor: () => selectedCompareWa.condition },
        { label: "Disc", valueFor: () => selectedCompareWa.disc },
        { label: "End Type", valueFor: () => selectedCompareWa.endType },
        { label: "Family", valueFor: () => selectedCompareWa.family },
        { label: "Flange Type", valueFor: () => selectedCompareWa.flangeType },
        { label: "Flanges", valueFor: () => selectedCompareWa.flanges },
        { label: "Length (mm)", valueFor: () => selectedCompareWa.lengthMm },
        { label: "Liner", valueFor: () => selectedCompareWa.liner },
        { label: "OD End", valueFor: () => selectedCompareWa.odEnd },
        { label: "OD Start", valueFor: () => selectedCompareWa.odStart },
        { label: "Offset Type", valueFor: () => selectedCompareWa.offsetType },
        { label: "Offtake DN", valueFor: () => selectedCompareWa.offtakeDn },
        { label: "Offtake (mm)", valueFor: () => selectedCompareWa.offtakeMm },
        { label: "Pressure", valueFor: () => selectedCompareWa.pressure },
        { label: "Range", valueFor: () => selectedCompareWa.range },
        { label: "Seal", valueFor: () => selectedCompareWa.seal },
        { label: "Seat", valueFor: () => selectedCompareWa.seat },
        { label: "Stem", valueFor: () => selectedCompareWa.stem },
        { label: "Top Mount", valueFor: () => selectedCompareWa.topMount },
        { label: "Turns to Close", valueFor: () => selectedCompareWa.turnsToClose },
        { label: "Wedge", valueFor: () => selectedCompareWa.wedge },
        { label: "Weight (kg)", valueFor: () => selectedCompareWa.weightKg },
      ]
        .map((row) => {
          const values = selectedCompareWa.vendors.map((vendor) => row.valueFor(vendor));
          const showRow = values.some((value) => hasValue(value));
          return { label: row.label, values, showRow };
        })
        .filter((row) => row.showRow)
    : [];

  return (
    <>
      <section className="relative z-10 rounded-2xl border border-border bg-transparent p-5">
        <div className="flex flex-col gap-4 md:flex-row md:items-start md:justify-between">
          <div>
            <h1 className="text-2xl font-semibold tracking-tight">WA Codes</h1>
            <p className="mt-1 text-sm text-muted-foreground">
              Toggle between matched water authority products and vendor products for each authority code.
            </p>
          </div>

          <div className="inline-flex rounded-xl border border-border bg-transparent p-1">
            <button
              type="button"
              className={`rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
                activeView === "wa"
                  ? "border border-border bg-background text-foreground"
                  : "border border-transparent bg-transparent text-muted-foreground hover:text-foreground"
              }`}
              onClick={() => setActiveView("wa")}
              aria-pressed={activeView === "wa"}
            >
              WA Products
            </button>
            <button
              type="button"
              className={`rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
                activeView === "vendor"
                  ? "border border-border bg-background text-foreground"
                  : "border border-transparent bg-transparent text-muted-foreground hover:text-foreground"
              }`}
              onClick={() => setActiveView("vendor")}
              aria-pressed={activeView === "vendor"}
            >
              Vendor Products
            </button>

            <div className="ml-4 flex gap-4 border-l border-border/40 pl-4">
              <label className="flex items-center gap-2 text-sm">
                <input
                  type="checkbox"
                  checked={showVendorCodes}
                  onChange={(e) => setShowVendorCodes(e.target.checked)}
                  className="rounded border border-border/60"
                />
                <span>Show vendor codes</span>
              </label>

              <label className="flex items-center gap-2 text-sm">
                <input
                  type="checkbox"
                  checked={showSharedGwProducts}
                  onChange={(e) => setShowSharedGwProducts(e.target.checked)}
                  className="rounded border border-border/60"
                />
                <span>Show shared GW products</span>
              </label>
            </div>
          </div>
        </div>

        <div className="mt-4 max-h-[72vh] overflow-auto rounded-xl border border-border bg-background">
          <table
            className={`w-full table-fixed text-left text-sm text-foreground/90 ${
              activeView === "wa" ? "min-w-[1180px]" : "min-w-[1120px]"
            }`}
          >
            <colgroup>
              {activeView === "wa" ? (
                <>
                  <col className="w-[96px]" />
                  <col className="w-[13%]" />
                  <col className="w-[24%]" />
                  <col className="w-[17%]" />
                  <col className="w-[13%]" />
                  <col className="w-[23%]" />
                  <col className="w-[10%]" />
                </>
              ) : (
                <>
                  <col className="w-[96px]" />
                  <col className="w-[12%]" />
                  <col className="w-[24%]" />
                  <col className="w-[16%]" />
                  <col className="w-[13%]" />
                  <col className="w-[25%]" />
                  <col className="w-[10%]" />
                </>
              )}
            </colgroup>

            <thead className="sticky top-0 z-10 bg-background text-foreground text-sm uppercase tracking-wide">
              <tr>
                <th className="bg-background px-2 py-3" />
                <th className="bg-background px-3 py-3 font-semibold">Water Authority Code</th>
                <th className="bg-background px-3 py-3 font-semibold">Description</th>
                {activeView === "wa" ? (
                  <>
                    <th className="border-l-2 border-border px-3 py-3 font-semibold">Water Authorities</th>
                    <th className="px-3 py-3 font-semibold">Water Authority Code</th>
                    <th className="px-3 py-3 font-semibold">Description</th>
                    <th className="px-3 py-3 font-semibold">Availability</th>
                  </>
                ) : (
                  <>
                    <th className="border-l-2 border-border px-3 py-3 font-semibold">Vendor</th>
                    <th className="px-3 py-3 font-semibold">Vendor Code</th>
                    <th className="px-3 py-3 font-semibold">Description</th>
                    <th className="px-3 py-3 text-center font-semibold">Price</th>
                  </>
                )}
              </tr>
            </thead>

            <tbody className="text-foreground/90">
              {waCodes.length === 0 ? (
                <tr>
                  <td className="px-3 py-5 text-sm text-muted-foreground" colSpan={7}>
                    No WA codes visible for this user.
                  </td>
                </tr>
              ) : (
                waCodes.map((row) => {
                  const authorityRows =
                    row.relatedAuthorities.length > 0
                      ? row.relatedAuthorities
                      : [
                          {
                            authorityId: "",
                            authorityName: "No matched authorities",
                            waCode: "-",
                            waDescription: null,
                            isCurrentAuthority: false,
                            availability: null,
                            quantity: null,
                            updatedAt: null,
                            canViewAvailability: false,
                          },
                        ];
                  const vendorRows =
                    row.vendors.length > 0
                      ? row.vendors
                      : [
                          {
                            vendorName: "No vendor products",
                            vendorCode: null,
                            vendorDescription: null,
                            price: null,
                            countryOfOrigin: null,
                            boltsNuts: null,
                            boltsQty: null,
                            sortIndex: null,
                            logoUrl: null,
                          },
                        ];
                  let detailRows = activeView === "wa" ? authorityRows : vendorRows;

                  // When not showing shared GW products, only show the first authority (current)
                  if (activeView === "wa" && !showSharedGwProducts) {
                    detailRows = detailRows.slice(0, 1);
                  }

                  return detailRows.map((detailRow, index) => (
                    <tr
                      key={`${row.id}-${activeView}-${index}`}
                      className={`${
                        index === 0
                          ? "border-t-2 border-border"
                          : "border-t border-border/40"
                      } transition-colors hover:bg-primary/5`}
                    >
                      {index === 0 && (
                        <>
                          <td
                            rowSpan={detailRows.length}
                            className="cursor-pointer bg-background px-2 py-2 align-middle"
                            onClick={(event) => {
                              event.stopPropagation();
                              setSelectedCompareWa(row);
                            }}
                            onKeyDown={(event) => {
                              if (event.key === "Enter" || event.key === " ") {
                                event.preventDefault();
                                event.stopPropagation();
                                setSelectedCompareWa(row);
                              }
                            }}
                            tabIndex={0}
                            role="button"
                            aria-label={`Compare vendors for water authority code ${row.waCode}`}
                          >
                            <div className="flex h-[80px] w-[80px] items-center justify-center overflow-hidden rounded-lg bg-background">
                              {row.imageUrl ? (
                                <Image
                                  src={row.imageUrl}
                                  alt={row.waCode}
                                  width={80}
                                  height={80}
                                  className="h-full w-full object-contain"
                                />
                              ) : (
                                <Package className="h-7 w-7 text-muted-foreground/50" />
                              )}
                            </div>
                          </td>

                          <td
                            rowSpan={detailRows.length}
                            className="cursor-pointer bg-background px-3 py-2 align-middle"
                            onClick={(event) => {
                              event.stopPropagation();
                              setSelectedCompareWa(row);
                            }}
                            onKeyDown={(event) => {
                              if (event.key === "Enter" || event.key === " ") {
                                event.preventDefault();
                                event.stopPropagation();
                                setSelectedCompareWa(row);
                              }
                            }}
                            tabIndex={0}
                            role="button"
                            aria-label={`Compare vendors for water authority code ${row.waCode}`}
                          >
                            <span className="font-semibold">{row.waCode}</span>
                          </td>

                          <td
                            rowSpan={detailRows.length}
                            className="cursor-pointer break-words bg-background px-3 py-2 align-middle text-sm leading-5 text-foreground/85"
                            onClick={(event) => {
                              event.stopPropagation();
                              setSelectedCompareWa(row);
                            }}
                            onKeyDown={(event) => {
                              if (event.key === "Enter" || event.key === " ") {
                                event.preventDefault();
                                event.stopPropagation();
                                setSelectedCompareWa(row);
                              }
                            }}
                            tabIndex={0}
                            role="button"
                            aria-label={`Compare vendors for water authority code ${row.waCode}`}
                          >
                            <div>{row.waDescription || "-"}</div>
                            {showVendorCodes && row.vendors.length > 0 && (
                              <div className="mt-1 border-t border-border/30 pt-1 text-xs text-muted-foreground">
                                <span className="font-medium">Vendors:</span>{" "}
                                {row.vendors
                                  .map((v) => v.vendorCode || v.vendorName)
                                  .join(", ")}
                              </div>
                            )}
                          </td>
                        </>
                      )}

                      {activeView === "wa" ? (
                        <>
                          <td className="border-l-2 border-border bg-background px-3 py-2 align-middle">
                            <div className="flex items-center gap-2">
                              <span className="break-words font-medium leading-tight">
                                {(detailRow as WaCodeRelatedAuthorityRow).authorityName}
                              </span>
                              {(detailRow as WaCodeRelatedAuthorityRow).isCurrentAuthority ? (
                                <span className="rounded-full border border-border bg-transparent px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-foreground">
                                  Current
                                </span>
                              ) : null}
                            </div>
                          </td>

                          <td className="bg-background px-3 py-2 align-middle font-medium text-foreground/90">
                            {(detailRow as WaCodeRelatedAuthorityRow).waCode || "-"}
                          </td>

                          <td className="break-words bg-background px-3 py-2 align-middle text-foreground/85">
                            {(detailRow as WaCodeRelatedAuthorityRow).waDescription || "-"}
                          </td>

                          <td className="bg-background px-3 py-2 align-middle">
                            <div className="flex items-center justify-between gap-3">
                              <div className="min-w-0 text-xs leading-4 text-muted-foreground">
                                <div>Updated:</div>
                                <div>
                                  {(detailRow as WaCodeRelatedAuthorityRow).canViewAvailability
                                    ? formatUpdatedAt((detailRow as WaCodeRelatedAuthorityRow).updatedAt)
                                    : "Not shared"}
                                </div>
                              </div>
                              <div className="shrink-0 text-right text-base font-semibold text-foreground">
                                {availabilityValue(detailRow as WaCodeRelatedAuthorityRow)}
                              </div>
                            </div>
                          </td>
                        </>
                      ) : (
                        <>
                          <td className="border-l-2 border-border bg-background px-3 py-2 align-middle">
                            <div className="flex items-center gap-2">
                              {(detailRow as WaCodeVendorPriceRow).logoUrl ? (
                                <Image
                                  src={(detailRow as WaCodeVendorPriceRow).logoUrl as string}
                                  alt={(detailRow as WaCodeVendorPriceRow).vendorName}
                                  width={20}
                                  height={20}
                                  className="shrink-0 rounded object-contain"
                                />
                              ) : null}
                              <span className="break-words font-medium leading-tight">
                                {(detailRow as WaCodeVendorPriceRow).vendorName}
                              </span>
                            </div>
                          </td>

                          <td className="bg-background px-3 py-2 align-middle font-medium text-foreground/90">
                            {(detailRow as WaCodeVendorPriceRow).vendorCode || "-"}
                          </td>

                          <td className="break-words bg-background px-3 py-2 align-middle text-foreground/85">
                            {(detailRow as WaCodeVendorPriceRow).vendorDescription || "-"}
                          </td>

                          <td className="bg-background px-3 py-2 align-middle text-center font-semibold">
                            {(detailRow as WaCodeVendorPriceRow).price == null ? (
                              <span className="text-muted-foreground/50">-</span>
                            ) : (
                              `$${(detailRow as WaCodeVendorPriceRow).price?.toFixed(2)}`
                            )}
                          </td>
                        </>
                      )}
                    </tr>
                  ));
                })
              )}
            </tbody>
          </table>
        </div>
      </section>

      {selectedCompareWa ? (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 sm:p-6">
          <button
            type="button"
            className="absolute inset-0 bg-foreground/25 backdrop-blur-[2px]"
            onClick={() => setSelectedCompareWa(null)}
            aria-label="Close vendor comparison"
          />

          <div
            role="dialog"
            aria-modal="true"
            aria-label="WA vendor comparison"
            className="relative z-10 w-full max-w-5xl rounded-2xl border border-border bg-background p-5 shadow-xl"
          >
            <button
              type="button"
              className="absolute right-3 top-3 inline-flex h-8 w-8 items-center justify-center rounded-md text-muted-foreground transition-colors hover:bg-muted hover:text-foreground"
              onClick={() => setSelectedCompareWa(null)}
              aria-label="Close"
            >
              <X className="h-4 w-4" />
            </button>

            <h2 className="pr-10 text-xl font-semibold tracking-tight">
              WA {selectedCompareWa.waCode} · Vendor Comparison
            </h2>
            <p className="mt-1 text-sm text-muted-foreground">
              Compare all vendor products linked to this WA code.
            </p>

            <div className="mt-4 max-h-[65vh] overflow-auto rounded-xl border border-border bg-background">
              <table className="w-full min-w-[940px] text-left text-sm">
                <thead className="sticky top-0 z-10 bg-background text-foreground text-xs uppercase tracking-wide">
                  <tr>
                    <th className="px-3 py-2 font-semibold">Attribute</th>
                    {selectedCompareWa.vendors.map((vendor, index) => (
                      <th key={`${selectedCompareWa.id}-header-${vendor.vendorName}-${index}`} className="px-3 py-2 font-semibold">
                        {vendor.vendorName}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {selectedCompareWa.vendors.length === 0 ? (
                    <tr>
                      <td className="px-3 py-4 text-muted-foreground" colSpan={2}>
                        No vendor products found for this WA code.
                      </td>
                    </tr>
                  ) : compareFieldRows.length === 0 ? (
                    <tr>
                      <td className="px-3 py-4 text-muted-foreground" colSpan={selectedCompareWa.vendors.length + 1}>
                        No matching attributes found across vendor products.
                      </td>
                    </tr>
                  ) : (
                    compareFieldRows.map((row) => (
                      <tr key={`${selectedCompareWa.id}-${row.label}`} className="border-t border-border/50 align-top">
                        <td className="whitespace-nowrap px-3 py-2 font-medium text-muted-foreground">{row.label}</td>
                        {row.values.map((value, index) => (
                          <td key={`${selectedCompareWa.id}-${row.label}-${index}`} className="px-3 py-2">
                            {hasValue(value) ? asDisplay(value) : "-"}
                          </td>
                        ))}
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      ) : null}
    </>
  );
}
