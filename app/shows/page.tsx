import Link from "next/link";
import {createAdminClient} from "@/lib/supabase/admin";
import CatalogSearch from "./search";
import Cover from "./cover";
import {CatalogShell,CatalogGrid} from "./structure";
import {catalogFilters,catalogHref,catalogParams} from "./params";

type Title={title_key:string;title:string;premiere_on:string|null;season:string|null;season_year:number|null;season_count:number;episode_count:number;is_new:boolean;release_at:string|null;availability:"listed"|"upcoming";poster_path:string|null;genre:string|null};
type Catalog={season:string;year:number;total:number;years:number[];genres:string[];items:Title[]};
const count=(n:number)=>n+" episode"+(n===1?"":"s");
const localDates=new Intl.DateTimeFormat("en-PH",{month:"short",day:"numeric",year:"numeric",timeZone:"Asia/Manila"});
export default async function Shows({searchParams}:{searchParams:Promise<Record<string,string|string[]|undefined>>}){
 const filters=catalogFilters(await searchParams);
 const page=Number(filters.page);
 const result=await createAdminClient()?.rpc("anime_public_catalog_v2",{p_query:filters.q,p_page:page,p_view:filters.view,p_year:filters.year?Number(filters.year):null,p_season:filters.season||null,p_genre:filters.genre||null,p_sort:filters.sort});
 const data:Catalog|null=!result?.error&&Array.isArray(result?.data?.items)?result.data:null;
 const items=data?.items??[];
 const context=catalogParams(filters);
 const filtered=!!(filters.q||filters.genre||filters.year||filters.season||filters.sort!=="default");
 const heading=filters.view==="new"&&data?data.season+" "+data.year:null;
 return <CatalogShell>
  <CatalogSearch filters={filters} years={data?.years??[]} genres={data?.genres??[]} currentPeriod={data?{year:data.year,season:data.season}:null}/>
  <div className="ac-summary">{data&&(filtered||page>1)&&<p className="ac-context" role="status">{data.total+" result"+(data.total===1?"":"s")}</p>}</div>
  {!data?<section className="sr-card" role="alert">The catalog is temporarily unavailable. <Link className="sr-link" href={catalogHref(filters)}>Try again</Link></section>:!items.length?<section className="sr-card" role="status"><p>{filtered?"No titles match your filters.":filters.view==="new"?"No new releases for "+(heading??"this season")+".":filters.view==="upcoming"?"No upcoming releases announced.":"No titles available yet."}</p>{filtered?<Link className="sr-link" href={catalogHref({...filters,q:"",year:"",season:"",genre:"",sort:"default",page:"1"})}>Clear filters</Link>:filters.view!=="all"?<Link className="sr-link" href="/shows">Browse all anime</Link>:null}</section>:<section className="ac-section ac-results" aria-label={heading??(filters.view==="upcoming"?"Coming soon":"All anime")}>{heading&&<h2>{heading}</h2>}<CatalogGrid>{items.map(t=><Link key={t.title_key} className="ac-title ac-clickable" href={"/shows/"+encodeURIComponent(t.title_key)+(context.size?"?"+context:"")}>
   <Cover path={t.poster_path} title={t.title}/>
   <div className="ac-body"><h3 title={t.title}>{t.title}</h3><p className="ac-meta">{t.availability==="upcoming"?(t.release_at?"Streaming "+localDates.format(new Date(t.release_at)):"Coming soon"):[filters.view==="new"?null:t.season_year,count(t.episode_count)].filter(Boolean).join(" · ")}</p></div>
  </Link>)}</CatalogGrid></section>}
  {data&&(page>1||data.total>page*24)&&<nav className="sr-pages" aria-label="Catalog pages">{page>1&&<Link href={catalogHref({...filters,page:String(page-1)})}>Previous</Link>}<span>Page {page} of {Math.max(1,Math.ceil(data.total/24))}</span>{data.total>page*24&&page<100000&&<Link href={catalogHref({...filters,page:String(page+1)})}>Next</Link>}</nav>}
 </CatalogShell>
}
