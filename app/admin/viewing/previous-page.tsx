import { requireAdmin } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";
import { Matrix, ReportHeader, formatPeriod, reportHref, type Axis } from "../components/reports/report";
import { ReportForm, ReportLink, ResultStatus } from "../components/reports/navigation";

const route="/admin/viewing";
const measures={
  starts:["Playback starts","What gets played?"],
  viewers:["Distinct viewers","Which titles reach viewers?"],
  completions:["Confirmed endings","What gets finished?"],
  content_seconds:["Verified content seconds","How much content is viewed?"],
} as const;
type Metric=keyof typeof measures;
type Row=Record<Metric,number|null>&{period:string;title_name:string;title_id:string;season_number:number|null;episode_number:number|null};
type Client=NonNullable<ReturnType<typeof createAdminClient>>;
const manila=new Intl.DateTimeFormat("en-CA",{year:"numeric",month:"2-digit",day:"2-digit",timeZone:"Asia/Manila"});

async function readRows(client:Client,from:string,to:string,title:string,level:string,by:string) {
  const rows:Row[]=[];
  for(let offset=0;;offset+=500) {
    const {data,error}=await client.rpc("anime_viewing_report",{p_from:from,p_to:to,p_title:title||null,p_level:level,p_date_level:by})
      .order("period").order("title_id").order("season_number").order("episode_number").range(offset,offset+499);
    if(error) throw new Error("Viewing report unavailable");
    rows.push(...data as Row[]);
    if(data.length<500)return rows;
  }
}

export default async function Viewing({searchParams}:{searchParams:Promise<Record<string,string|undefined>>}) {
  await requireAdmin();
  const q=await searchParams, today=manila.format(new Date()), earliest=manila.format(new Date(Date.now()-89*86400000));
  const valid=(v:string|undefined)=>v && /^\d{4}-\d{2}-\d{2}$/.test(v) && v>=earliest && v<=today && !Number.isNaN(Date.parse(v)) && new Date(v).toISOString().slice(0,10)===v;
  const from=valid(q.from)?q.from!:earliest,to=valid(q.to)?q.to!:today;
  const title=typeof q.title==="string"?q.title.slice(0,160):"";
  const level=q.level==="season"||q.level==="episode"?q.level:"title";
  const by=q.by==="quarter"||q.by==="year"?q.by:"month";
  const season=level==="episode"&&title&&/^\d{1,9}$/.test(q.season??"")?q.season!:"";
  const metric:Metric=Object.hasOwn(measures,q.measure??"")?q.measure as Metric:"starts";
  const pivot=q.layout==="columns";
  const state={from,to,title,level,season,by,measure:metric,layout:pivot?"columns":"rows"};
  const href=(changes:Record<string,string>)=>reportHref(route,state,changes);
  const client=createAdminClient();
  if(!client)throw new Error("Viewing report unavailable");
  const scope={p_from:from,p_to:to,p_title:title||null,p_season:season?Number(season):null};
  const [all, choices, sampleCoverage, verifiedCoverage]=await Promise.all([from<=to?readRows(client,from,to,title,level,by):Promise.resolve([]),readRows(client,earliest,today,"","title","year"),from<=to?client.rpc("anime_player_sample_coverage",scope):Promise.resolve(null),from<=to?client.rpc("anime_verified_coverage",scope):Promise.resolve(null)]);
  const verified=verifiedCoverage&&!verifiedCoverage.error?verifiedCoverage.data as {eligible_starts:number;sealed_starts:number;last_received_at:string|null;observed_at:string}:null;
  const sample=sampleCoverage&&!sampleCoverage.error?sampleCoverage.data as {eligible_starts:number;sampled_starts:number;last_sample_at:string|null}:null;
  const rows=all.filter(r=>!season||r.season_number===Number(season));
  const titles=new Map(choices.map(r=>[r.title_id,r.title_name]));
  const contents=new Map<string,Axis>(), periods=new Set<string>(), cells=new Map<string,Map<string,number|null>>();
  for(const r of rows) {
    const id=JSON.stringify([r.title_id,r.season_number,r.episode_number]);
    const label=r.title_name+(r.season_number===null?"":" · Season "+r.season_number)+(r.episode_number===null?"":" · Episode "+r.episode_number);
    contents.set(id,{id,label,href:level==="episode"?undefined:href({title:r.title_id,level:level==="title"?"season":"episode",season:r.season_number===null?"":String(r.season_number)})});
    periods.add(r.period);
    if(!cells.has(id))cells.set(id,new Map());
    cells.get(id)!.set(r.period,r[metric]);
  }
  const timeAxes=[...periods].sort().map(id=>{
    const next=new Date(id+"T00:00:00Z");next.setUTCMonth(next.getUTCMonth()+(by==="year"?12:3));next.setUTCDate(0);
    const end=next.toISOString().slice(0,10);
    return {id,label:formatPeriod(id,by),href:by==="month"?undefined:href({by:by==="year"?"quarter":"month",from:id>from?id:from,to:end<to?end:to})};
  });
  return <main className="film-report"><ReportHeader title="Episode viewing" scope="Recorded starts and independently attested viewing · Manila calendar">
    {(Object.keys(measures) as Metric[]).map(k=><ReportLink key={k} active={k===metric} href={href({measure:k})}>{measures[k][1]}</ReportLink>)}
  </ReportHeader><section className="film-results"><ResultStatus/><h2>{measures[metric][0]}</h2><p>{title?titles.get(title)??"Selected title":"All titles"} · {from} through {to} · By {level} and {by}</p>
    <section className="film-note" aria-label="Independent evidence coverage"><strong>Independent viewing evidence</strong>{from>to?<p>Choose a valid date range.</p>:!verified?<p>Evidence coverage unavailable.</p>:verified.eligible_starts===0?<p>No eligible playback starts.</p>:<><p>{verified.sealed_starts.toLocaleString("en-PH")} of {verified.eligible_starts.toLocaleString("en-PH")} eligible starts have complete independently attested coverage ({Math.round(verified.sealed_starts/verified.eligible_starts*100)}%).</p>{verified.sealed_starts<verified.eligible_starts&&<p>Confirmed endings and content seconds are unavailable for groups with incomplete evidence.</p>}</>}{verified?.last_received_at&&<p>Last evidence received: {new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(verified.last_received_at))} PHT</p>}</section>
    <section className="film-note" aria-label="Player progress coverage"><strong>Player progress coverage</strong>{from>to?<p>Choose a valid date range.</p>:!sample?<p>Coverage unavailable.</p>:sample.eligible_starts===0?<p>No playback starts to evaluate.</p>:<p>{sample.sampled_starts.toLocaleString("en-PH")} of {sample.eligible_starts.toLocaleString("en-PH")} recorded starts have a browser checkpoint ({Math.round(sample.sampled_starts/sample.eligible_starts*100)}%).</p>}<p>Browser checkpoints support resume; they are not verified viewing time or endings.</p></section>
    <nav className="film-tools" aria-label="Explore viewing">
      <ReportLink href={href({from:manila.format(new Date(Date.now()-29*86400000)),to:today})}>Last 30 days</ReportLink>
      <ReportLink href={href({from:earliest,to:today})}>Full retained window</ReportLink>
      {level!=="title"&&<ReportLink href={href({level:level==="episode"?"season":"title",season:""})}>Roll up to {level==="episode"?"seasons":"titles"}</ReportLink>}
      {level!=="episode"&&<ReportLink href={href({level:level==="title"?"season":"episode",season:""})}>Drill into {level==="title"?"seasons":"episodes"}</ReportLink>}
      {by!=="year"&&<ReportLink href={href({by:by==="month"?"quarter":"year"})}>Group by {by==="month"?"quarter":"year"}</ReportLink>}
      {by!=="month"&&<ReportLink href={href({by:by==="year"?"quarter":"month"})}>Group by {by==="year"?"quarter":"month"}</ReportLink>}
      <ReportLink href={href({layout:pivot?"rows":"columns"})}>{pivot?"Browse by content":"Browse by period"}</ReportLink>
      {title&&<ReportLink href={href({title:"",season:"",level:"title"})}>Compare all titles</ReportLink>}
    <ReportLink href={route}>Reset filters</ReportLink>
    </nav>
    {from>to?<p role="alert">Choose an end date on or after the start date.</p>:!rows.length?<p role="status">No eligible playback starts recorded for this selection.</p>:
      <Matrix caption={measures[metric][0]+" by "+level+" and "+by} rows={[...contents.values()]} columns={timeAxes} pivot={pivot}
        rowName="Content" columnName="Period" value={(content,time)=>{const value=cells.get(content)?.get(time);return value===null?"Evidence incomplete":value===undefined?"No observation":value.toLocaleString("en-PH");}}/>}
</section>
    <details className="film-options" open={from>to||undefined}><summary>Filter titles and dates</summary>
      <ReportForm action={route}><input type="hidden" name="measure" value={metric}/><input type="hidden" name="layout" value={state.layout}/>
        {season&&<input type="hidden" name="season" value={season}/>}
        <label>From<input type="date" name="from" min={earliest} max={today} defaultValue={from} required/></label>
        <label>Through<input type="date" name="to" min={earliest} max={today} defaultValue={to} required/></label>
        <label>Title<select name="title" defaultValue={title}><option value="">All titles</option>{[...titles].map(([key,name])=><option value={key} key={key}>{name}</option>)}</select></label>
        <label>Content level<select name="level" defaultValue={level}>{["title","season","episode"].map(l=><option key={l}>{l}</option>)}</select></label>
        <label>Time level<select name="by" defaultValue={by}>{["year","quarter","month"].map(l=><option key={l}>{l}</option>)}</select></label>
      </ReportForm></details><p className="film-note">{metric==="viewers"?"Accounts are counted once within each displayed content and time group.":metric==="content_seconds"?"Repeated positions within an attempt count once. This measure requires independently attested complete attempt coverage; it does not prove human attention.":metric==="completions"?"An independently attested ending counts once in the attempt’s start period. Missing evidence is not zero.":"Each eligible playback attempt counts once in its start period."}</p></main>;
}
