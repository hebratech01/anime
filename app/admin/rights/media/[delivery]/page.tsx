import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {uuid} from "@/lib/portal/content-operations";
import {mediaPreview} from "@/lib/portal/delivery-media";
import {readMedia} from "./read";
import SubmitButton from "@/app/components/feedback/submit-button";
import "@/app/components/commercial.css";
export const dynamic="force-dynamic";
async function save(form:FormData){
 "use server";
 await requireAdmin();
 const delivery=uuid(form.get("delivery")),version=form.get("version"),raw=form.get("duration"),evidence=String(form.get("evidence")??"").trim();
 if(!delivery)redirect("/admin/contracts");
 const back="/admin/rights/media/"+delivery+"?result=";
 if(typeof version!=="string"||version.length<1||version.length>200||typeof raw!=="string"||!/^\d{1,5}$/.test(raw)||Number(raw)<1||Number(raw)>86400||evidence.length<1||evidence.length>300||form.get("confirmed")!=="yes")redirect(back+"error");
 const status=await readMedia(delivery);
 if(!status?.can_review||status.object_version!==version)redirect(back+"error");
 const db=await createClient();const r=await db.rpc("anime_review_delivery_media",{p_delivery:delivery,p_duration:Number(raw),p_evidence:evidence,p_version:version});
 redirect(back+(!r.error&&r.data===true?"saved":"error"));
}
export default async function Page({params,searchParams}:{params:Promise<{delivery:string}>;searchParams:Promise<{result?:string}>}){
 await requireAdmin();
 const id=uuid((await params).delivery);if(!id)notFound();
 const status=await readMedia(id),q=await searchParams;
 return <main className="commercial"><nav><Link href="/admin/contracts">Contracts</Link> / Episode inspection</nav><h1>Episode inspection</h1>
 {q.result&&<p role={q.result==="saved"?"status":"alert"}>{q.result==="saved"?"Inspection recorded. Return to the contract to record acceptance.":"Inspection not recorded. Check exact current media and delegated authority."}</p>}
 {!status?.can_inspect||!status.object_version?<p role="alert">Exact episode unavailable for inspection.</p>:<>
 <p>Private submitted episode · {Math.ceil((status.bytes??0)/1024)} KB</p>
 <video controls preload="metadata" playsInline src={mediaPreview(id,status.object_version)} style={{width:"100%",maxWidth:900,background:"#111"}}/>
 <details><summary>File version and review evidence</summary><p style={{overflowWrap:"anywhere"}}>{status.object_version}</p>{status.review_duration&&<p>Inspected duration: {status.review_duration} seconds · {status.review_evidence}</p>}</details>
 {status.can_review&&<form action={save}><input type="hidden" name="delivery" value={id}/><input type="hidden" name="version" value={status.object_version}/>
 <label>Verified duration in seconds<input type="number" name="duration" min="1" max="86400" required/></label>
 <label>Quality inspection reference<input name="evidence" maxLength={300} required/></label>
 <label className="commercial-check"><input name="confirmed" type="checkbox" value="yes" required/>I inspected the exact delivered video for playback, audio, duration and contracted episode identity.</label><SubmitButton pendingLabel="Recording inspection…">Record inspection</SubmitButton></form>}
 <p>Inspection is not acceptance, payment, rights clearance or publication.</p></>}
 <Link href="/admin/contracts">Return to contracts</Link> · <Link href={"/admin/rights/clearance?delivery="+id}>Media clearance</Link>
 </main>;
}
