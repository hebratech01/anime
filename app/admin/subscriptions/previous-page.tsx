import { requireAdmin } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";
import { Matrix, ReportHeader, formatPeriod, reportHref } from "../components/reports/report";
import { ReportForm, ReportLink, ResultStatus } from "../components/reports/navigation";

const route="/admin/subscriptions";
const measures={
  new_accounts:["First paid subscriptions","When do subscribers first pay?"],
  terminated_accounts:["Early terminations","When does paid access end early?"],
  closing_accounts:["Active at period end","How many accounts stay active?"],
} as const;
type Measure=keyof typeof measures;
type Period={period_start:string;new_accounts:number;terminated_accounts:number;closing_accounts:number|null};

export default async function Subscriptions({searchParams}:{searchParams:Promise<Record<string,string|undefined>>}) {
  await requireAdmin();
  const q=await searchParams;
  const now=Number(new Intl.DateTimeFormat("en",{year:"numeric",timeZone:"Asia/Manila"}).format(new Date()));
  const year=Number.isInteger(Number(q.year)) && Number(q.year)>=2000 && Number(q.year)<=now?Number(q.year):now;
  const level=q.level==="year"||q.level==="month"?q.level:"quarter";
  const quarter=level==="month" && /^[1-4]$/.test(q.quarter??"") ? q.quarter! : "";
  const measure:Measure=Object.hasOwn(measures,q.measure??"") ? q.measure as Measure : "new_accounts";
  const pivot=q.layout==="columns", compare=q.compare==="previous" && year>2000;
  const state={year:String(year),level,quarter,measure,layout:pivot?"columns":"rows",compare:compare?"previous":""};
  const href=(changes:Record<string,string>)=>reportHref(route,state,changes);
  const client=createAdminClient();
  if(!client) throw new Error("Subscription report unavailable");
  const years=compare?[year,year-1]:[year];
  const series=await Promise.all(years.map(async y=>{
    const {data,error}=await client.rpc("anime_subscription_activity",{p_year:y,p_level:level});
    if(error)throw new Error("Subscription report unavailable");
    return (data as Period[]).filter(p=>!quarter||Math.ceil(Number(p.period_start.slice(5,7))/3)===Number(quarter));
  }));
  const periods=[...new Set(series.flatMap(items=>items.map(p=>p.period_start.slice(5))))].sort();
  const axes=periods.map(id=>{
    const date=year+"-"+id, number=Math.ceil(Number(id.slice(0,2))/3);
    const label=level==="year"?"Full year":formatPeriod(date,level).replace(" "+year,"");
    return {id,label,href:level==="month"?undefined:href(level==="year"?{level:"quarter",quarter:""}:{level:"month",quarter:String(number)})};
  });
  const maps=series.map(items=>new Map(items.map(p=>[p.period_start.slice(5),p])));
  return <main className="film-report"><ReportHeader title="Subscription activity" scope="₱200 prepaid access · Manila calendar">
    {(Object.keys(measures) as Measure[]).map(k=><ReportLink key={k} active={measure===k} href={href({measure:k})}>{measures[k][1]}</ReportLink>)}
  </ReportHeader><section className="film-results"><ResultStatus/><h2>{measures[measure][0]}</h2>
    <p>{year}{compare?" compared with "+(year-1):""} · {quarter?"Quarter "+quarter+" · ":""}By {level}</p>
    <nav className="film-tools" aria-label="Explore subscriptions">
      {level!=="year"&&<ReportLink href={href({level:level==="month"?"quarter":"year",quarter:""})}>Roll up to {level==="month"?"quarters":"year"}</ReportLink>}
      {level!=="month"&&<ReportLink href={href({level:level==="year"?"quarter":"month",quarter:""})}>Drill into {level==="year"?"quarters":"months"}</ReportLink>}
      <ReportLink href={href({layout:pivot?"rows":"columns"})}>{pivot?"Browse by period":"Browse by year"}</ReportLink>
      {year>2000&&<ReportLink href={href({compare:compare?"":"previous"})}>{compare?"Hide comparison":"Compare prior year"}</ReportLink>}
    <ReportLink href={route}>Reset filters</ReportLink>
    </nav>
    {axes.length?<Matrix caption={measures[measure][0]+" by "+level} rows={axes} columns={years.map(y=>({id:String(y),label:String(y)}))}
      pivot={pivot} rowName="Period" columnName="Year" value={(part,y)=>{
        const row=maps[years.indexOf(Number(y))]?.get(part);
        return !row?"No observation":row[measure]===null?"Period open":row[measure].toLocaleString("en-PH");
      }}/>:<p role="status">No verified paid periods are available for this selection.</p>}
</section>
    <details className="film-options"><summary>Change reporting period</summary>
      <ReportForm action={route}><input type="hidden" name="measure" value={measure}/><input type="hidden" name="layout" value={state.layout}/>
        {quarter&&<input type="hidden" name="quarter" value={quarter}/>}
        <label>Year<input type="number" name="year" min={2000} max={now} required defaultValue={year}/></label>
        <label>Group by<select name="level" defaultValue={level}><option value="year">Year</option><option value="quarter">Quarter</option><option value="month">Month</option></select></label>
        <label>Comparison<select name="compare" defaultValue={state.compare}><option value="">Selected year</option><option value="previous">Previous year</option></select></label>
      </ReportForm></details>
    <p className="film-note">{measure==="closing_accounts"?"Closing balances count distinct accounts immediately before period end. Open periods have no closing balance.":measure==="terminated_accounts"?"Each account counts once per selected period when paid access terminates early. Scheduled expiries are excluded.":"Each account counts once at the start of its first verified paid period."}</p></main>;
}
