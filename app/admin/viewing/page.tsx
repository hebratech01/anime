import { requireAdmin } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

type Row = {period:string;title_name:string;title_id:string;season_number:number|null;episode_number:number|null;starts:number;completions:number;viewers:number;content_seconds:number};
export default async function Viewing({ searchParams }: {searchParams:Promise<Record<string,string|undefined>>}) {
  await requireAdmin();
  const q=await searchParams;
  const format=(at:Date)=>new Intl.DateTimeFormat("en-CA",{timeZone:"Asia/Manila",year:"numeric",month:"2-digit",day:"2-digit"}).format(at);
  const today=format(new Date());
  const earliest=format(new Date(Date.now()-89*86400000));
  const valid=(value:string|undefined)=>value && /^\d{4}-\d{2}-\d{2}$/.test(value) && value>=earliest && value<=today;
  const from=valid(q.from)? q.from! : earliest;
  const to=valid(q.to) ? q.to! : today;
  const level=["title","season","episode"].includes(q.level??"")?q.level!:"title";
  const by=["month","quarter","year"].includes(q.by??"")?q.by!:"month";
  const title=q.title?.slice(0,160)||null;
  const client=createAdminClient();
  const [report,choices]=await Promise.all([
    client?.rpc("anime_viewing_report",{p_from:from,p_to:to,p_title:title,p_level:level,p_date_level:by}),
    client?.rpc("anime_viewing_report",{p_from:earliest,p_to:today,p_level:"title",p_date_level:"year"})
  ]);
  const rows:Row[]=report?.data ?? [];
  const titles=new Map<string,string>((choices?.data??[]).map((r:Row)=>[r.title_id,r.title_name]));
  const dateLabel=(r:Row)=>by==="year"?r.period.slice(0,4):by==="month"?r.period.slice(0,7):r.period.slice(0,4)+" Q"+Math.ceil(Number(r.period.slice(5,7))/3);
  return <main className="an-console"><h1>Episode viewing</h1><p>Explore locally retained playback starts and verified content coverage over the past 90 days.</p>
    <form className="sr-filter">
      <label>From<input name="from" type="date" min={earliest} max={today} defaultValue={from}/></label>
      <label>Through<input name="to" type="date" min={earliest} max={today} defaultValue={to}/></label>
      <label>Title<select name="title" defaultValue={title??""}><option value="">All titles</option>{Array.from(titles,([id,name])=><option key={id} value={id}>{name}</option>)}</select></label>
      <label>Content level<select name="level" defaultValue={level}>{["title","season","episode"].map(l=><option key={l}>{l}</option>)}</select></label>
      <label>Period<select name="by" defaultValue={by}>{["year","quarter","month"].map(l=><option key={l}>{l}</option>)}</select></label>
      <button>Update report</button>
    </form>
    {from>to?<p>Choose an end date on or after the start date.</p>:!report||report.error?<p>Viewing data is unavailable.</p>:rows.length===0?<p>No playback starts recorded for this selection.</p>:
    <div style={{overflowX:"auto"}}><table><caption>Verified viewing activity</caption><thead><tr>{["Period","Content","Starts","Distinct viewers","Confirmed endings","Verified content seconds"].map(h=><th scope="col" key={h}>{h}</th>)}</tr></thead>
      <tbody>{rows.map(r=><tr key={JSON.stringify([r.period,r.title_id,r.season_number,r.episode_number])}><td>{dateLabel(r)}</td><th scope="row">{r.title_name}{r.season_number!==null && " · Season "+r.season_number}{r.episode_number!==null && " · Episode "+r.episode_number}</th><td>{r.starts}</td><td>{r.viewers}</td><td>{r.completions}</td><td>{r.content_seconds}</td></tr>)}</tbody></table></div>}
    <p>Endings and content seconds count verified progress evidence. Repeated seconds within one attempt count once.</p>
  </main>;
}
