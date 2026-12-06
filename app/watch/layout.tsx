import type { ReactNode } from "react";
import { redirect } from "next/navigation";
import { requirePortal } from "@/lib/auth/authorization";

export default async function Layout({children}: {children: ReactNode}) {
  const { account } = await requirePortal();
  if (account.account_type !== "subscriber") redirect("/portal");
  return children;
}
