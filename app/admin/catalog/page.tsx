import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import SubmitButton from "@/app/components/feedback/submit-button";
import {scheduleEpisode,withdrawEpisode} from "./actions";

type Row={id:string;item_id:string;revision:number;title:string;season:number;episode:number;countries:string[];
 rights_start:string;rights_end:string;visible_from:string|null;visible_until:string|null;state:string;may_withdraw:boolean};
const states:Record<string,string>={ready:"Ready to schedule",media_unavailable:"Check private media",expired:"Rights window ended",scheduled:"Scheduled",live:"Live",withdrawn:"Withdrawn"};
const notices:Record<string,string>={scheduled:"Episode scheduled.",withdrawn:"Episode withdrawn.",changed:"The release could not be updated. Check the approved window, media and current decision.",invalid:"Enter a valid Manila date and time."};
const time=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"});
const date=(value:string)=>time.format(new Date(value));
export default async function Catalog({searchParams}:{searchParams:Promise<{page?:string;notice?:string}>}) {
 const staff=await requireAdmin(),q=await searchParams;
 const page=/^[1-9]\d{0,4}$/.test(q.page??"")?Number(q.page):1;
 const response=await createAdminClient()?.rpc("anime_release_queue",{p_staff:staff.id,p_page:page});
 const rows:Row[]=response?.data??[];
 return <main className="sr-shell" data-dept="anime"><header className="sr-top"><div><h1>Catalog</h1><p>Schedule cleared episodes and manage streaming availability.</p></div>
 <Link className="sr-link" href="/admin/supply-work">Supplier submissions</Link></header>
 {q.notice&&notices[q.notice]&&<p role="status" className="sr-alert">{notices[q.notice]}</p>}
 {!response||response.error?<p role="alert">Release records are unavailable.</p>:!rows.length?<p>No cleared episode releases on this page.</p>:
 rows.slice(0,25).map(r=><section className="sr-card" key={r.id}><header><h2>{r.title} · S{r.season} E{r.episode}</h2><p>{states[r.state]}</p></header>
 <dl className="sr-facts"><div><dt>Licensed window · PHT</dt><dd>{date(r.rights_start)} – {date(r.rights_end)}</dd></div>
 <div><dt>Cleared countries</dt><dd>{r.countries.join(", ")}</dd></div>
 {r.visible_from&&r.visible_until&&<div><dt>Scheduled window · PHT</dt><dd>{date(r.visible_from)} – {date(r.visible_until)}</dd></div>}</dl>
 <Link className="sr-link" href={`/admin/supply-work?item=${r.item_id}&version=${r.revision}`}>View submitted version {r.revision}</Link>
 {r.state==="ready"&&<form className="sp-form" action={scheduleEpisode}><input type="hidden" name="clearance" value={r.id}/>
 <details><summary>Use a shorter release window</summary><label>Start · Manila time<input name="start" type="datetime-local"/></label>
 <label>End · Manila time<input name="end" type="datetime-local"/></label></details>
 <p>Scheduling opens this episode at the later of the approved start or now, through the approved end.</p>
 <SubmitButton pendingLabel="Scheduling…">Schedule episode</SubmitButton></form>}
 {r.may_withdraw&&<details><summary>Withdraw episode</summary><form className="sp-form" action={withdrawEpisode}>
 <input type="hidden" name="clearance" value={r.id}/><label>Reason<select required name="reason" defaultValue=""><option value="" disabled>Select reason</option>
 <option value="rights">Rights withdrawn</option><option value="media">Media issue</option><option value="service">Service unavailable</option><option value="replaced">Release replaced</option></select></label>
 <p>Withdrawal ends catalog visibility and access to this episode.</p><SubmitButton pendingLabel="Withdrawing…">Confirm withdrawal</SubmitButton></form></details>}
 </section>)}
 <nav aria-label="Catalog pages" className="sr-pages">{page>1&&<Link href={"/admin/catalog?page="+(page-1)}>Previous</Link>}{rows.length>25&&<Link href={"/admin/catalog?page="+(page+1)}>Next</Link>}</nav></main>;
}
