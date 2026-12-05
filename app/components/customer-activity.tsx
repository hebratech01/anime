import Link from "next/link";
import {createClient} from "@/lib/supabase/server";
import "./customer-activity.css";
const tasks=[["active_periods","Current plan","/portal/plan"],["queued_periods","Queued paid periods","/portal/plan"],["pending_refunds","Refunds in progress","/portal/plan"]] as const;
export default async function CustomerActivity(){
 const db=await createClient();const {data,error}=await db.rpc("anime_customer_overview");
 const raw:Record<string,unknown>=!error&&data&&typeof data==="object"&&!Array.isArray(data)?data:{};
 const n=(key:string)=>typeof raw[key]==="number"&&Number.isSafeInteger(raw[key])&&(raw[key] as number)>=0?raw[key] as number:null;
 const fmt=(key:string)=>{const v=n(key);if(key==="active_periods")return v===1?"Active":v===0?"Inactive":"Unavailable";return v===null?"—":v.toLocaleString("en-PH");};
 return <section className="customer-activity anime" aria-label="My subscription">
 <header><h2>My subscription</h2><Link href="/portal/plan">Manage plan →</Link></header>
 {error&&<p role="status">Activity is temporarily unavailable.</p>}
 <div className="customer-activity-items">{tasks.map(([key,label,href])=><Link key={key} href={href}><strong>{fmt(key)}</strong><span>{label}</span></Link>)}</div>
 
 </section>;
}
