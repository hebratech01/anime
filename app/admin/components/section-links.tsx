"use client";

import Link from "@/app/components/workspace-link";
import { usePathname } from "next/navigation";
import { departmentId } from "@/lib/portal/config";
import styles from "./supplier-tabs.module.css";

const supplierViews = [
  { href: "/admin/relations", label: "Invitations & Messages" },
  { href: "/admin/onboarding", label: "Applications" },
  { href: "/admin/contracts", label: "Contracts" },
  { href: "/admin/settlements", label: "Settlements" },
  { href: "/admin/supplier-activity", label: "Activity" },
] as const;

function within(path: string, href: string) {
  return path === href || path.startsWith(href + "/");
}

const contentViews = [{href:"/admin/rights",label:"Rights monitoring"},{href:"/admin/rights/publication",label:"Episode publication"},{href:"/admin/supply-work",label:"Catalog submissions"},{href:"/admin/supply-work/briefs",label:"Production briefs"},{href:"/admin/rights/clearance",label:"Clearance review"}] as const;
function activeContentView(path:string){return [...contentViews].sort((a,b)=>b.href.length-a.href.length).find(v=>within(path,v.href));}
function activeSupplierView(path: string) {
  if (within(path, "/admin/onboarding/invite")) return supplierViews[0];
  return supplierViews.find(view => within(path, view.href));
}

export default function SectionLinks({ homeLabel }: { homeLabel: string }) {
  const path = usePathname();
  return (
    <>
      <Link href="/admin" aria-current={path === "/admin" ? "page" : undefined}>{homeLabel}</Link>
      <Link href="/admin/rights" aria-current={activeContentView(path)?"location":undefined}>Content</Link>
      <Link href="/admin/accounts" aria-current={within(path, "/admin/accounts") ? "page" : undefined}>Subscribers &amp; accounts</Link>
      <Link href="/admin/plan-refunds" aria-current={(within(path, "/admin/plan-refunds")||within(path,"/admin/refund-exceptions")||within(path,"/admin/payment-checks")) ? "page" : undefined}>Subscriber care</Link>
      <Link href="/admin/reports" aria-current={(within(path,"/admin/reports")||within(path,"/admin/viewing")||within(path,"/admin/subscriptions")||within(path,"/admin/finance-cube")||within(path,"/admin/reporting")||within(path,"/admin/opportunities")||within(path,"/admin/investigations")||within(path,"/admin/disclosure-review")) ? "location" : undefined}>Reports</Link>
      <Link href={supplierViews[0].href} aria-current={activeSupplierView(path) ? "page" : undefined}>Suppliers</Link>
    </>
  );
}

export function SupplierTabs() {
  const path=usePathname();
  const content=activeContentView(path);
  const active = activeSupplierView(path);
  if(content)return <nav className={styles.tabs} data-dept={departmentId} aria-label="Content operations">{contentViews.map(view=><Link key={view.href} href={view.href} aria-current={content===view?"page":undefined}>{view.label}</Link>)}</nav>;
  if (!active) return null;

  return (
    <nav className={styles.tabs} data-dept={departmentId} aria-label="Suppliers">
      {supplierViews.map(view => (
        <Link key={view.href} href={view.href} aria-current={active === view ? "page" : undefined}>{view.label}</Link>
      ))}
    </nav>
  );
}

export function AnalyticsTabs() {
  const path = usePathname();
  if (!["/admin/viewing","/admin/subscriptions"].includes(path)) return null;
  return <nav aria-label="Breadcrumb" className="film-breadcrumb"><Link href="/admin/reports">Reports</Link><span aria-hidden="true"> / </span><span>{path==="/admin/viewing"?"Viewing":"Subscriptions"}</span></nav>;
}
