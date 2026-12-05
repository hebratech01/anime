import {randomUUID} from "node:crypto";
import Link from "next/link";
import SubmitButton from "@/app/components/feedback/submit-button";
import {checkoutReady} from "@/lib/payments/checkout";
import {createAdminClient} from "@/lib/supabase/admin";
import {payForPeriod,requestPeriodRefund,checkPlanPayment} from "./actions";
import {xenditSandboxReady} from "@/lib/payments/xendit";

type Refund={reason:string;state:string;amount:number;currency:string};
type Receipt={purchase_id:string;state:string;activated_at:string|null;ends_at:string|null;terminated_at:string|null;
 amount:number|null;currency:string|null;refunds:Refund[]};
const dates=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"});
const format=(d:Date|string)=>dates.format(new Date(d));
const money=(amount:number,currency:string)=>new Intl.NumberFormat("en-PH",{style:"currency",currency}).format(amount/100);
const status:Record<string,string>={requested:"Refund under review",approved:"Refund approved · Payment pending",confirmed:"Refund confirmed",declined:"Refund declined"};
export default async function PurchaseHistory({actor,activeUntil,planState,page}:{actor:string;activeUntil:string|null;planState:string;page:number}) {
  const result=await createAdminClient()?.rpc("anime_plan_receipts",{p_actor:actor,p_page:page});
  if(!result?.data||result.error)return <section className="sr-card an-plan-receipts"><h2>Receipts</h2><p role="status">Payment history is unavailable.</p></section>;
  const {queued,items}=result.data as {queued:string|null;items:Receipt[]};
  const now=Date.now(), start=Math.max(now,activeUntil?Date.parse(activeUntil):now), end=start+30*86400000;
  return <>
    {queued&&<section className="sr-card an-plan-renew"><h2>Scheduled renewal</h2><p>{format(queued)} – {format(new Date(Date.parse(queued)+30*86400000))} PHT</p></section>}
    {!queued&&planState!=="unavailable"&&checkoutReady()&&<section className="sr-card an-plan-renew"><h2>{activeUntil?"Renew for ₱200":"Buy 30 days for ₱200"}</h2>
      <p>Expected access from {format(new Date(start))} to {format(new Date(end))} PHT. Payment confirmation sets the final dates.</p>
      <form action={payForPeriod}><input type="hidden" name="requestKey" value={randomUUID()}/><SubmitButton pendingLabel="Opening checkout…">Continue to pay ₱200</SubmitButton></form>
    </section>}
    <section className="sr-card an-plan-receipts"><h2>Purchases and refunds</h2>
      {items.length===0?<p>No purchases on this page.</p>:<ul className="sr-list">{items.slice(0,12).map(p=><li key={p.purchase_id} className="sr-list-item"><div>
        <strong>{p.state==="paid"&&p.amount&&p.currency?money(p.amount,p.currency)+" paid":p.state==="refund_due"?"Payment awaiting refund review":p.state==="closed"?"Purchase closed":"Awaiting confirmed payment"}</strong>
        <small>Purchase {p.purchase_id}</small>
        {p.state==="pending"&&xenditSandboxReady()&&<form action={checkPlanPayment} className="an-check-payment"><input type="hidden" name="purchase" value={p.purchase_id}/><SubmitButton pendingLabel="Checking payment…">Check payment status</SubmitButton></form>}
        {p.activated_at&&p.ends_at&&<small>Receipt period · {format(p.activated_at)} – {format(p.ends_at)} PHT</small>}
        {p.refunds.map((r,i)=><small key={i}>{status[r.state]??"Refund under review"} · {money(r.amount,r.currency)}</small>)}
        {p.activated_at&&Date.parse(p.activated_at)>now&&!p.terminated_at&&p.refunds.every(r=>r.reason!=="unused_future")&&<form action={requestPeriodRefund}>
          <input type="hidden" name="purchase" value={p.purchase_id}/><SubmitButton pendingLabel="Requesting refund…">Request ₱200 refund for unused renewal</SubmitButton></form>}
      </div></li>)}</ul>}
      <nav aria-label="Purchase history pages" className="sr-pages">{page>1&&<Link href={"/portal/plan?receipts="+(page-1)}>Previous receipts</Link>}
        {items.length>12&&<Link href={"/portal/plan?receipts="+(page+1)}>More receipts</Link>}</nav>
    </section></>;
}
