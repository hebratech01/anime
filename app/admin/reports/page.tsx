import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {closedMonths,coveredHistory} from "@/lib/insights";
import InsightSeries from "@/app/components/insight-series";
import "./bi.css";
const reports=[
 ["/admin/finance-cube","Approved financial OLAP","Slice, compare and drill into approved monthly evidence"],
 ["/admin/viewing","Viewing explorer","Playback starts, verified endings and viewing time"],
 ["/admin/subscriptions","Subscription explorer","First payments, terminations and closing plans"],
 ["/admin/accounts?view=analysis","Account analysis","Current role counts and registration cohorts"],
 ["/admin/supplier-activity","Supplier activity","Application and invitation evidence"]
] as const;
export default async function Page(){
 await requireAdmin();const db=await createClient();const {data,error}=await db.rpc("anime_bi_closed_months");const history=coveredHistory(closedMonths(),error?null:data);
 return <main className="film-intelligence"><header><p>ANIME / CONTENT INTELLIGENCE</p><h1>Audience &amp; subscription intelligence</h1><p><Link href="/admin/reporting">Reporting periods</Link> · <Link href="/admin/opportunities">Opportunities</Link> · <Link href="/admin/investigations">Investigations</Link></p><p>Explore audience behavior, prepaid access and supplier performance.</p></header>
 <nav className="bi-report-links" aria-label="Business questions">{reports.map(([href,title,description])=><Link key={href} href={href}><strong>{title}</strong><span>{description}</span></Link>)}</nav>
 {error?<p role="alert">Monthly report service is unavailable. Existing report explorers remain accessible.</p>:history.some(h=>h.value===null)?<p role="status">Some closed months lack current approved evidence. <Link href="/admin/reporting">Review reporting periods</Link>.</p>:null}
 <InsightSeries title="Paid periods started (approved monthly evidence)" history={history} explore="/admin/finance-cube"/>
 <p>Operational account and supply actions remain separate from analytical results.</p></main>;
}
