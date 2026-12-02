import Link from "next/link";
import { requireAdmin } from "@/lib/auth/authorization";
export default async function Reports() {
  await requireAdmin();
  return <main className="an-console"><h1>Reports</h1><div className="an-task-grid">
    <Link href="/admin/viewing"><h2>Viewing</h2><p>Playback starts, distinct viewers, and verified progress by title and episode.</p></Link>
    <Link href="/admin/subscriptions"><h2>Subscriptions</h2><p>First paid periods, early terminations, and closing balances.</p></Link>
    <Link href="/admin/finance-release"><h2>Finance release</h2><p>Review a monthly subscription packet for HQ.</p></Link>
  </div></main>;
}
