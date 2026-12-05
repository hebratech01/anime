import {mediaStatus,type MediaStatus} from "@/lib/portal/delivery-media";
import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {uuid,pageNumber} from "@/lib/portal/content-operations";
import {recordClearance} from "./actions";
import "@/app/components/commercial.css";
type Row={delivery_id:string;request_id:string;item_id:string;revision:number;stage:string;title:string;version_key:string;contract_ref:string;acceptance_ref:string;state:string;clearance_id:string|null};
const states:Record<string,string>={ready:"Ready for rights review",cleared:"Clearance recorded",renewal_review:"Renewal review required",source_hold:"Supplier or submission needs review",contract_hold:"Contract held",scope_review:"Territory or rights dates need separate review",independent_review:"Awaiting independent rights reviewer"};
export default async function Page({searchParams}:{searchParams:Promise<{delivery?:string;page?:string;result?:string}>}){
 await requireAdmin();const q=await searchParams,delivery=uuid(q.delivery),p=pageNumber(q.page);
 const db=await createClient(),r=await db.rpc("anime_clearance_intake_queue",{p_page:p,p_delivery:delivery});
 const w:{rows:Row[];can_review:boolean}|null=!r.error&&Array.isArray(r.data?.rows)?r.data:null;
 const href=(n:number)=>"/admin/rights/clearance?"+new URLSearchParams({page:String(n),...(delivery?{delivery}:{})});
 const media=new Map<string,MediaStatus|null>(await Promise.all((w?.rows??[]).slice(0,25).map(async x=>{const r=await db.rpc("anime_delivery_media_status",{p_delivery:x.delivery_id});return [x.delivery_id,r.error?null:mediaStatus(r.data,x.delivery_id)] as const;})));
 return <main className="commercial"><nav><Link href="/admin/contracts">Contracts</Link> · <Link href="/admin/rights/publication">Publication</Link> / Media clearance</nav>
 <header><h1>Accepted media clearance</h1><p>Record independently verified release evidence for an accepted, contracted episode version. This does not publish an episode.</p></header>
 {q.result&&<p role={q.result==="saved"?"status":"alert"}>{q.result==="saved"?"Clearance recorded. Open publication to schedule it.":"Could not record clearance. Check the exact delivery, approved media and rights."}</p>}
 {delivery&&<p><Link href="/admin/rights/clearance">View all accepted media</Link></p>}
 {!w?<p role="alert">Media clearance intake is unavailable. Existing publication and rights monitoring remain accessible.</p>:!w.rows.length?<p>No matching accepted episode deliveries.</p>:w.rows.slice(0,25).map(x=><article key={x.delivery_id}><h2>{x.title} · {x.stage==="license"?"Licensed":"Commissioned"}</h2>
 <p>{states[x.state]??"Review unavailable"} · Revision {x.revision}</p><p>Accepted version: {x.version_key}</p><p>Contract: {x.contract_ref} · Acceptance: {x.acceptance_ref}</p>
 <p><Link href={"/admin/supply-work?"+new URLSearchParams({item:x.item_id,version:String(x.revision)})}>Review exact submission</Link>{x.clearance_id&&<> · <Link href="/admin/rights/publication">Open publication</Link></>}</p>
 {x.state==="ready"&&w.can_review&&media.get(x.delivery_id)?.state==="attached"&&<p><Link href={"/admin/rights/media/"+x.delivery_id}>Inspect accepted episode</Link> · {media.get(x.delivery_id)?.review_duration??"Unverified"} seconds</p>}{x.state==="ready"&&w.can_review&&!["legacy","attached"].includes(media.get(x.delivery_id)?.state??"")&&<p>Exact accepted media is unavailable; clearance is held.</p>}{x.state==="ready"&&w.can_review&&(media.get(x.delivery_id)?.state==="legacy"||media.get(x.delivery_id)?.state==="attached"&&!!media.get(x.delivery_id)?.review_duration)&&<details><summary>Record release clearance</summary><form action={recordClearance}><input type="hidden" name="delivery" value={x.delivery_id}/>
 <label>Verified catalog title key<input name="title_key" maxLength={160} required/></label>
 <label>Season<input type="number" name="season" min="1" max="10000" required/></label><label>Episode<input type="number" name="episode" min="1" max="100000" required/></label>
 <label>Existing private MP4 object path<input name="path" maxLength={500} required defaultValue={media.get(x.delivery_id)?.state==="attached"?media.get(x.delivery_id)?.path:undefined} readOnly={media.get(x.delivery_id)?.state==="attached"}/></label><label>Verified duration in seconds<input type="number" name="duration" min="1" max="86400" required defaultValue={media.get(x.delivery_id)?.review_duration??undefined} readOnly={media.get(x.delivery_id)?.state==="attached"}/></label>
 <label>Cleared country codes, comma separated<input name="countries" placeholder="PH" required maxLength={500}/></label>
 <label>Rights begin (PHT)<input type="datetime-local" name="from" required/></label><label>Rights end, exclusive (PHT)<input type="datetime-local" name="until" required/></label>
 {([["rights","Executed rights evidence"],["qc","Exact media quality and duration review"],["web","Web streaming clearance"],["service","Service readiness review"],["scope","Approved exact title, episode, scope and media mapping"]] as const).map(([k,label])=><label key={k}>{label}<input name={k} maxLength={300} required/></label>)}
 <label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>Independently verify the contracted episode, exact immutable private media and cleared streaming rights.</label><button>Record clearance</button></form></details>}
 </article>)}
 {w&&(p>1||w.rows.length>25)&&<nav aria-label="Clearance pages">{p>1&&<Link href={href(p-1)}>Previous</Link>} · Page {p} · {w.rows.length>25&&p<100000&&<Link href={href(p+1)}>Next</Link>}</nav>}
 </main>;
}
