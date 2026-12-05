import Link from "next/link";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {reconcileXenditPlanRefund,xenditSandboxReady} from "@/lib/payments/xendit";
import {createAdminClient} from "@/lib/supabase/admin";
import "@/app/components/commercial.css";
import "@/app/components/settlement.css";

const route="/admin/plan-refunds";
const views={requested:"Requests",approved:"Awaiting refund",history:"History"} as const;
type View=keyof typeof views;
type Row={id:string;reason:string;state:string;amount:string;currency:string;created_at:string;decided_at:string|null;confirmed_at:string|null;purchase_id:string;provider:string;charge_ref:string;charge_at:string;applied:boolean;activated_at:string|null;ends_at:string|null;terminated_at:string|null;proposal_evidence:string|null;review_evidence:string|null;decision_ref:string|null;provider_ref:string|null;eligible:boolean;can_propose:boolean;can_review:boolean;can_approve:boolean};
type Data={summary:Record<View,number>;rows:Row[]};
const reason:Record<string,string>={unused_future:"Unused future period",duplicate:"Duplicate charge",wrong_amount:"Incorrect charge",ineligible:"Ineligible purchase",service_ended:"Service ended early"};
const state:Record<string,string>={requested:"Requested",approved:"Approved — refund pending",confirmed:"Refund confirmed",declined:"Declined"};
const date=(v:string|null)=>v?new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT":"—";
const money=(s:string,c:string)=>{if(!/^\d+$/.test(s))return "—";if(c!=="PHP")return c+" "+s+" minor units";const n=BigInt(s);return "₱"+(n/BigInt(100)).toLocaleString("en-PH")+"."+String(n%BigInt(100)).padStart(2,"0");};
async function save(form:FormData){"use server";
 await requireAdmin();const s=(k:string)=>String(form.get(k)??"").trim();const id=s("id"),op=s("op"),evidence=s("evidence");
 if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)||!["propose","approve","decline"].includes(op)||!evidence||evidence.length>200||form.get("confirmed")!=="yes")redirect(route+"?result=error");
 const db=await createClient();const out=op==="propose"?await db.rpc("anime_propose_routine_refund",{p_refund:id,p_evidence:evidence}):await db.rpc("anime_review_routine_refund",{p_refund:id,p_approved:op==="approve",p_evidence:evidence});
 redirect(route+"?view="+(out.error?"requested&result=error":(op==="approve"?"approved":op==="decline"?"history":"requested")+"&result=saved"));
}
async function reconcile(form:FormData){"use server";
 const user=await requireAdmin();const id=String(form.get("id")??"").trim().toLowerCase(),provider=String(form.get("provider_refund")??"").trim();
 const result=await reconcileXenditPlanRefund(user.id,id,provider);
 redirect(route+"?view=approved&result="+(result==="updated"?"refund-verified":result==="pending"?"refund-pending":result==="not-found"?"refund-not-found":"refund-unavailable"));
}
export default async function Page({searchParams}:{searchParams:Promise<{view?:string;page?:string;result?:string}>}){
 const user=await requireAdmin();const q=await searchParams;
 const view:View=typeof q.view==="string"&&Object.hasOwn(views,q.view)?q.view as View:"requested";
 const page=typeof q.page==="string"&&/^\d{1,6}$/.test(q.page)?Math.max(1,Math.min(100000,Number(q.page))):1;
 const href=(v:View,p=1)=>route+"?"+new URLSearchParams({view:v,page:String(p)});
 const db=await createClient();const {data,error}=await db.rpc("anime_refund_workspace",{p_view:view,p_page:page});
 const w:Data|null=!error&&data?.summary&&Array.isArray(data.rows)?data:null;
 const eligibleRefunds=new Set<string>();
 if(view==="approved"&&w&&xenditSandboxReady()){
  const server=createAdminClient();
  if(server)await Promise.all(w.rows.slice(0,25).filter(r=>r.provider==="xendit"&&r.state==="approved").map(async r=>{const s=await server.rpc("anime_xendit_refund_snapshot",{p_actor:user.id,p_refund:r.id});if(!s.error&&s.data?.state==="approved")eligibleRefunds.add(r.id);}));
 }
 return <main className="commercial settlement"><header><h1>Subscriber refunds</h1><p>Review subscription refund requests and confirmed payments.</p><Link href="/admin/refund-exceptions">Exceptional payment review →</Link> <Link href="/admin/payment-checks">Payment checks →</Link></header>
 {q.result&&<p role={["saved","refund-verified","refund-pending"].includes(q.result)?"status":"alert"}>{q.result==="saved"?"Review recorded.":q.result==="refund-verified"?"Refund verified. See History for the confirmed receipt.":q.result==="refund-pending"?"Refund is still pending at Xendit.":q.result==="refund-not-found"?"No matching refund was found for this payment. This check did not send money.":q.result==="refund-unavailable"?"Could not verify this refund. Check the provider reference and approval.":"Could not record the review. Check current eligibility and authority."}</p>}
 {!w?<p role="alert">Refund records unavailable.</p>:<>
 <nav className="settlement-filters" aria-label="Refund status">{(Object.keys(views) as View[]).map(v=><Link href={href(v)} key={v} aria-current={view===v?"page":undefined}>{views[v]} · {w.summary[v]}</Link>)}</nav>
 <section><h2>{views[view]}</h2>{w.rows.length===0?<p role="status">No refund records in this view.</p>:w.rows.slice(0,25).map(r=><article key={r.id}><header><div><h3>{reason[r.reason]??r.reason}</h3><small>{date(r.created_at)}</small></div><div className="settlement-amount"><strong>{money(r.amount,r.currency)}</strong><span>{state[r.state]??r.state}</span></div></header>
 {r.state==="requested"&&<p>{r.proposal_evidence?"Awaiting independent review":r.eligible?"Eligible for routine review":"Requires exceptional or updated evidence review"}</p>}
 <details><summary>Purchase and refund evidence</summary><dl className="settlement-details"><dt>Purchase</dt><dd>{r.purchase_id}</dd><dt>Charge</dt><dd>{r.provider} · {r.charge_ref}</dd><dt>Charge date</dt><dd>{date(r.charge_at)}</dd><dt>Applied to access</dt><dd>{r.applied?"Yes":"No"}</dd>{r.activated_at&&<><dt>Paid period</dt><dd>{date(r.activated_at)} – {date(r.ends_at)}</dd><dt>Termination</dt><dd>{date(r.terminated_at)}</dd></>}{r.proposal_evidence&&<><dt>Proposal evidence</dt><dd>{r.proposal_evidence}</dd></>}{r.review_evidence&&<><dt>Finance evidence</dt><dd>{r.review_evidence}</dd></>}{r.decision_ref&&<><dt>Decision</dt><dd>{r.decision_ref} · {date(r.decided_at)}</dd></>}{r.provider_ref&&<><dt>Confirmed refund</dt><dd>{r.provider_ref} · {date(r.confirmed_at)}</dd></>}</dl></details>
 {r.can_propose&&<details><summary>Propose refund</summary><form action={save}><input type="hidden" name="id" value={r.id}/><input type="hidden" name="op" value="propose"/><p>Refund amount: {money(r.amount,r.currency)}</p><label>Verified purchase and refund evidence<input name="evidence" required maxLength={200}/></label><label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>I verified this charge and refund eligibility.</label><button>Submit for review</button></form></details>}
 {r.can_review&&<details><summary>Independent finance review</summary><form action={save}><input type="hidden" name="id" value={r.id}/><label>Decision<select name="op">{r.can_approve&&<option value="approve">Approve exact refund</option>}<option value="decline">Decline request</option></select></label>{r.reason==="unused_future"&&r.can_approve&&<p>Approval ends this unused future period. The current paid period remains unchanged.</p>}<label>Independent verification evidence<input name="evidence" required maxLength={200}/></label><label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>I independently verified this refund decision.</label><button>Record decision</button></form></details>}
 {eligibleRefunds.has(r.id)&&<details><summary>Verify existing Xendit refund</summary><form action={reconcile}><input type="hidden" name="id" value={r.id}/><p>Refund reference: <code>{"loxada-test-anime-refund-"+r.id}</code></p><label>Xendit refund ID (optional)<input name="provider_refund" minLength={40} maxLength={40} placeholder="rfd-…" autoComplete="off"/></label><p>Verify an existing refund only. This does not send a refund.</p><button>Check refund status</button></form></details>}
 </article>)}
 {(page>1||w.rows.length>25)&&<nav className="settlement-filters" aria-label="Refund pages">{page>1&&<Link href={href(view,page-1)}>Previous</Link>}<span>Page {page}</span>{w.rows.length>25&&page<100000&&<Link href={href(view,page+1)}>Next</Link>}</nav>}
 </section></>}
 </main>;
}
