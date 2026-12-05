import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {assignBrief} from "./actions";
import "@/app/components/commercial.css";
type Brief={id:string;title:string;revision:number;scope:string;starts_at:string;expires_at:string;assigned:number};
type Supplier={id:string;name:string};
const date=(v:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT";
export default async function Page({searchParams}:{searchParams:Promise<{result?:string}>}){
 const staff=await requireAdmin(),q=await searchParams;
 const r=await createAdminClient()?.rpc("department_brief_assignments",{p_staff:staff.id});
 const w:{briefs:Brief[];suppliers:Supplier[]}|null=r&&!r.error&&Array.isArray(r.data?.briefs)&&Array.isArray(r.data?.suppliers)?r.data:null;
 return <main className="commercial"><nav><Link href="/admin/supply-work">Supply submissions</Link> / Approved production briefs</nav><header><h1>Production briefs</h1><p>Invite a currently qualified Prime Producer to submit a proposal for an assigned, approved brief.</p></header>
 {q.result&&<p role={q.result==="saved"?"status":"alert"}>{q.result==="saved"?"Brief assignment recorded. The supplier can open the invitation.":"Assignment unavailable. Check the current brief and supplier qualification."}</p>}
 {!w?<p role="alert">Brief assignments unavailable.</p>:!w.briefs.length?<section><p>No current approved briefs are assigned to you.</p><Link href="/admin/opportunities">Open opportunities</Link></section>:w.briefs.map(b=><section key={b.id}><h2>{b.title} · r{b.revision}</h2><p>{date(b.starts_at)} – {date(b.expires_at)}</p><p className="commercial-scope">{b.scope}</p><p>{b.assigned} active assignments</p>
 {!w.suppliers.length?<p>No currently qualified Prime Producers.</p>:<form action={assignBrief}><input type="hidden" name="approval" value={b.id}/><label>Qualified Prime Producer<select name="qualification" required defaultValue=""><option disabled value="">Choose producer</option>{w.suppliers.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
 <label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>Confirm this supplier may respond to the exact approved brief. This is not a contract or spending approval.</label><button>Assign brief</button></form>}</section>)}
 <p>New production commissions still require a separate HQ Owner decision and executed contract.</p></main>;
}
