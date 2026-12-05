import PurchaseHistory from "./purchase-history";
import Link from "next/link";
import { redirect } from "next/navigation";
import SubscriberNav from "@/app/components/subscriber-nav";
import { requirePortal } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

type Period={number:number;from:string;until:string;endedEarly:boolean};
type Plan={state:"active"|"inactive"|"unavailable";from:string|null;until:string|null;periods:Period[]};
const dates=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"});
const format=(value:string)=>dates.format(new Date(value));
export default async function PlanPage({searchParams}:{searchParams:Promise<{page?:string;receipts?:string;notice?:string}>}) {
  const {user,account}=await requirePortal();
  if(account.account_type!=="subscriber") redirect("/portal");
  const query=await searchParams;
  const page=/^[1-9]\d{0,4}$/.test(query.page??"")?Number(query.page):1;
  const result=await createAdminClient()?.rpc("anime_my_plan",{p_actor:user.id,p_page:page});
  const data:Plan|null=result?.error?null:result?.data??null;
  return <main className="sr-shell sp-panel an-plan" data-dept="anime"><SubscriberNav current="plan"/><header className="sr-top"><div><h1>My plan</h1><p>₱200 · 30 days of prepaid access</p></div></header>
    {query.notice&&<p className="sr-alert" role="status">{query.notice==="refund-requested"?"Your refund request is under review.":query.notice==="payment-updated"?"Purchase records refreshed. Check the latest receipt and access dates.":query.notice==="payment-pending"?"Payment is still pending. If you already paid, check the same purchase again.":query.notice==="payment-ended"?"The payment provider reports that this checkout ended. Payment is not confirmed. If you were charged, do not pay again; contact support.":query.notice==="payment-unavailable"?"Payment could not be verified. If you already paid, do not make another payment; check again later or contact support.":query.notice==="pending"?"Payment is pending verification. Return here to check the same purchase.":"This action is unavailable. Check your current plan."}</p>}
    <div className="an-plan-grid"><section className="sr-card an-plan-access"><h2>Current access</h2>
    {data?.state==="active"&&data.from&&data.until?<><strong className="an-access-status">Active</strong><dl className="an-access-dates"><div><dt>Started</dt><dd>{format(data.from)} PHT</dd></div><div><dt>Access until</dt><dd>{format(data.until)} PHT</dd></div></dl></>:
      <p role="status">{data?.state==="inactive"?"No active paid period.":"Plan status is unavailable."}</p>}</section>
    <PurchaseHistory actor={user.id} activeUntil={data?.until??null} planState={data?.state??"unavailable"} page={/^[1-9]\d{0,4}$/.test(query.receipts??"")?Number(query.receipts):1}/>
    <section className="sr-card an-plan-periods"><h2>Paid periods</h2>
    {!data?<p role="status">Paid history is unavailable.</p>:data.periods.length===0?<p>{page===1?"No verified paid periods yet.":"No more paid periods."}</p>:
      <ul className="sr-list">{data.periods.slice(0,12).map(p=><li key={p.number} className="sr-list-item"><div><strong>{p.number===1?"First paid period":"Paid renewal"}</strong><small>{format(p.from)} – {format(p.until)} PHT{p.endedEarly?" · Ended early":""}</small></div></li>)}</ul>}
    <nav className="sr-pages" aria-label="Paid period history">{page>1&&<Link href={"/portal/plan?page="+(page-1)}>Previous</Link>}{data&&data.periods.length>12&&<Link href={"/portal/plan?page="+(page+1)}>Next</Link>}</nav></section></div>
  </main>;
}
