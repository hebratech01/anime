import BlankWorkspace from "@/app/components/blank-workspace";
import { requirePortal } from "@/lib/auth/authorization";
import { redirect } from "next/navigation";
import { accountLabels } from "@/lib/portal/config";

export default async function Layout() {
  const { account } = await requirePortal();
  if (account.account_type !== "subscriber") redirect("/portal");
  return <BlankWorkspace accountType={accountLabels[account.account_type] ?? account.account_type} />;
}
