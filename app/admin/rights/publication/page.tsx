import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {pageNumber} from "@/lib/portal/content-operations";
import {savePublication} from "./actions";
import "@/app/components/commercial.css";
import "@/app/components/settlement.css";
type Release={id:string;item_id:string;revision:number;title:string;season:number;episode:number;countries:string[];rights_start:string;rights_end:string;visible_from:string|null;visible_until:string|null;state:string;may_withdraw:boolean;duration_seconds:number;delivery_id:string|null};
const labels:Record<string,string>={ready:"Ready to schedule",scheduled:"Scheduled",live:"Published",withdrawn:"Withdrawn",expired:"Expired",media_unavailable:"Media unavailable"};
const date=(v:string|null)=>v?new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT":"—";
export default async function Page({searchParams}:{searchParams:Promise<{page?:string;result?:string}>}){
 const staff=await requireAdmin(),q=await searchParams,p=pageNumber(q.page);
 const r=await createAdminClient()?.rpc("anime_release_queue",{p_staff:staff.id,p_page:p});
 const rows:Release[]|null=r&&!r.error&&Array.isArray(r.data)?r.data:null;
 return <main className="commercial settlement"><nav><Link href="/admin/contracts">Contracts</Link> · <Link href="/admin/rights">Rights monitoring</Link> · <Link href="/admin/rights/clearance">Media clearance</Link> / Publication</nav>
 <header><h1>Episode publication</h1><p>Schedule cleared, accepted episode versions or withdraw an existing release.</p></header>
 {q.result&&<p role={q.result==="saved"?"status":"alert"}>{q.result==="saved"?"Publication decision recorded.":"Could not record the decision. Check the current clearance, media and release window."}</p>}
 {!rows?<p role="alert">Publication records are unavailable.</p>:!rows.length?<section><p>No cleared episodes on this page.</p><Link href="/admin/contracts">Review contracted deliveries</Link></section>:rows.slice(0,25).map(x=><article id={"episode-"+x.id} key={x.id}>
 <header><div><h2>{x.title}</h2><small>Season {x.season} · Episode {x.episode} · {x.countries.join(", ")}</small></div><strong>{labels[x.state]??"Unavailable"}</strong></header>
 <dl className="settlement-details"><dt>Approved runtime</dt><dd>{x.duration_seconds} seconds</dd><dt>Rights start</dt><dd>{date(x.rights_start)}</dd><dt>Rights end (exclusive)</dt><dd>{date(x.rights_end)}</dd><dt>Publication begins</dt><dd>{date(x.visible_from)}</dd><dt>Publication ends</dt><dd>{date(x.visible_until)}</dd></dl>
 <p><Link href={"/admin/supply-work?"+new URLSearchParams({item:x.item_id,version:String(x.revision)})}>Exact supplier submission</Link> · <Link href={"/admin/rights/artwork?"+new URLSearchParams({item:x.item_id,season:String(x.season),episode:String(x.episode)})}>Edit episode artwork</Link>{x.delivery_id&&<> · <Link href={"/admin/rights/clearance?delivery="+x.delivery_id}>Exact media clearance</Link> · <Link href={"/admin/rights/media/"+x.delivery_id}>Inspect media</Link></>}</p>
 {x.state==="scheduled"&&<p role="status">Upcoming — not available for subscriber playback until {date(x.visible_from)}.</p>}{x.state==="media_unavailable"&&<p role="alert">The approved media version is unavailable. Review the media before rescheduling.</p>}{x.state==="ready"&&<details><summary>Schedule episode</summary><form action={savePublication}><input type="hidden" name="clearance" value={x.id}/><input type="hidden" name="page" value={p}/><input type="hidden" name="op" value="schedule"/>
 <label>Publication begins (PHT; blank = earliest permitted)<input type="datetime-local" name="from"/></label><label>Publication ends (PHT; blank = rights end)<input type="datetime-local" name="until"/></label>
 <label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>Confirm release within approved rights and the cleared media version.</label><button>Record schedule</button></form></details>}
 {x.may_withdraw&&<details><summary>Withdraw publication</summary><form action={savePublication}><input type="hidden" name="clearance" value={x.id}/><input type="hidden" name="page" value={p}/><input type="hidden" name="op" value="withdraw"/>
 <label>Reason<select name="reason" required defaultValue=""><option value="" disabled>Choose reason</option><option value="rights">Rights</option><option value="media">Media quality</option><option value="service">Service availability</option><option value="replaced">Replaced release</option></select></label>
 <label className="commercial-check"><input type="checkbox" name="confirmed" value="yes" required/>Confirm that this episode must stop being available.</label><button>Withdraw episode</button></form></details>}
 </article>)}
 {rows&&(p>1||rows.length>25)&&<nav className="settlement-filters" aria-label="Publication pages">{p>1&&<Link href={path(p-1)}>Previous</Link>}<span>Page {p}</span>{rows.length>25&&p<100000&&<Link href={path(p+1)}>Next</Link>}</nav>}
 </main>;
}
const path=(p:number)=>"/admin/rights/publication?page="+p;
