"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { Building2, Layers, LayoutDashboard, ListChecks, Package, ReceiptText, Shield } from "lucide-react";
import { canAccessSecuritySettings, canAccessWaProducts, type ActorContext } from "@/lib/auth/actor-shared";

const links = [
  { href: "/dashboard", label: "Dashboard", icon: LayoutDashboard },
  { href: "/companies", label: "Companies", icon: Building2 },
  { href: "/products", label: "Products", icon: Package },
  { href: "/vendor-products", label: "Vendor Products", icon: Layers },
  { href: "/wa-codes", label: "WA Codes", icon: ListChecks },
  { href: "/pricing", label: "Pricing", icon: ReceiptText },
  { href: "/settings/security", label: "Security", icon: Shield },
] as const;

function linkClass(isActive: boolean): string {
  const base =
    "inline-flex items-center gap-2 rounded-full px-3 py-1.5 text-sm transition-colors";

  if (isActive) {
    return `${base} bg-primary text-primary-foreground`;
  }

  return `${base} text-muted-foreground hover:bg-secondary hover:text-foreground`;
}

type AppNavProps = {
  actor: ActorContext;
};

export function AppNav({ actor }: AppNavProps) {
  const pathname = usePathname();
  const visibleLinks = links.filter((link) => {
    if (link.href === "/wa-codes") {
      return canAccessWaProducts(actor);
    }

    if (link.href === "/settings/security") {
      return canAccessSecuritySettings(actor);
    }

    return true;
  });

  return (
    <nav className="overflow-x-auto pb-1">
      <ul className="flex w-max min-w-full gap-1">
        {visibleLinks.map((link) => {
          const isActive = pathname === link.href || pathname.startsWith(`${link.href}/`);
          const Icon = link.icon;

          return (
            <li key={link.href}>
              <Link href={link.href} className={linkClass(isActive)}>
                <Icon size={16} />
                <span>{link.label}</span>
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
