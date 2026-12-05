import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import "./workdesk.css";
import {Film,Clock3,Headphones,ArrowRight,MessageSquare,ClipboardCheck,Wallet} from "lucide-react";
export default async function Page(){
 await requireAdmin();const db=await createClient();const {data,error}=await db.rpc("anime_admin_overview");
 const counts:Record<string,unknown>=!error&&data&&typeof data==="object"&&!Array.isArray(data)?data:{};
 const n=(k:string)=>typeof counts[k]==="number"&&Number.isSafeInteger(counts[k])&&(counts[k] as number)>=0?counts[k] as number:null;
 const fmt=(k:string)=>n(k)?.toLocaleString("en-PH")??"—";
 const stamp=typeof counts.observed_at==="string"&&Number.isFinite(Date.parse(counts.observed_at))?new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(counts.observed_at)):null;

 const rights=[["rights_expiring","Rights expiring in 30 days"],["media_unavailable","Media unavailable"],["rights_attention","All rights attention records"]] as const;
 return <main className="film-desk"><header className="fd-head"><div><p>ANIME / OPERATIONS</p><h1>Control room</h1><span>{stamp?"Updated "+stamp+" PHT":"Live counts unavailable"}</span></div><Link href="/admin/reports" className="fd-secondary">Audience intelligence <ArrowRight size={16}/></Link></header>
 {error&&<p className="fd-alert" role="alert">Work counts unavailable. Workspaces remain accessible.</p>}
 <section className="fd-stage" aria-labelledby="fd-rights-heading"><div className="fd-stage-top"><Film size={24} aria-hidden/><div><h2 id="fd-rights-heading">Catalog & rights</h2><p>Streaming rights, release availability and renewal.</p></div><Link href="/admin/rights">Rights workspace <ArrowRight size={16}/></Link></div><div className="fd-strip">{rights.map(([key,label])=><Link href="/admin/rights" key={key}><strong>{fmt(key)}</strong><span>{label}</span></Link>)}</div><div className="fd-stage-links"><Link href="/admin/supply-work">Catalog submissions</Link><Link href="/admin/contracts">License & production contracts</Link></div></section>
 <div className="fd-grid"><section className="fd-panel"><h2><Headphones size={20}/>Subscriber care</h2><Link href="/admin/plan-refunds"><div><b>Refund requests</b><small>Awaiting review</small></div><strong>{fmt("refunds_requested")}</strong></Link><Link href="/admin/plan-refunds?view=approved"><div><b>Approved refunds</b><small>Awaiting confirmation</small></div><strong>{fmt("refunds_approved")}</strong></Link><Link href="/admin/accounts">Subscriber accounts <ArrowRight size={16}/></Link></section>
 <section className="fd-panel"><h2><MessageSquare size={20}/>Production partners</h2><Link href="/admin/relations"><div><b>Unread conversations</b><small>Licensors & production partners</small></div><strong>{fmt("unread_conversations")}</strong></Link><Link href="/admin/onboarding"><span>Pending applications</span><strong>{fmt("pending_applications")}</strong></Link><Link href="/admin/relations"><span>Accepted invitations</span><strong>{fmt("accepted_invitations")}</strong></Link><Link href="/admin/onboarding/invite">Invite partner <ArrowRight size={16}/></Link></section>
 <section className="fd-panel"><h2><ClipboardCheck size={20}/>Delivery review</h2><Link href="/admin/supply-work"><span>Submitted offers</span><strong>{fmt("submitted_items")}</strong></Link><Link href="/admin/contracts"><span>Deliveries to review</span><strong>{fmt("deliveries_to_review")}</strong></Link><Link href="/admin/rights">Release & rights management <ArrowRight size={16}/></Link></section>
 <section className="fd-panel"><h2><Wallet size={20}/>Supplier settlements</h2><Link href="/admin/settlements"><span>Awaiting transfer</span><strong>{fmt("settlements_to_transfer")}</strong></Link><Link href="/admin/settlements"><span>Awaiting reconciliation</span><strong>{fmt("settlements_to_reconcile")}</strong></Link><Link href="/admin/settlements"><span>Evidence mismatches</span><strong>{fmt("settlement_mismatches")}</strong></Link><Link href="/admin/finance-cube">Subscription finance OLAP <ArrowRight size={16}/></Link></section></div>
 <footer className="fd-links"><Clock3 size={17} aria-hidden/><Link href="/admin/viewing">Viewing explorer</Link><Link href="/admin/subscriptions">Subscription explorer</Link><Link href="/admin/reporting">Reporting periods</Link><Link href="/admin/opportunities">Opportunities</Link><Link href="/admin/investigations">Investigations</Link></footer>
 </main>;
}
