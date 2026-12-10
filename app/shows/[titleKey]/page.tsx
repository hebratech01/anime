import Link from "next/link";
import {createAdminClient} from "@/lib/supabase/admin";
import {CatalogShell} from "../structure";
import {DetailHero} from "./structure";
import Cover from "../cover";
import {catalogFilters,catalogParams,catalogHref} from "../params";

type Episode={id:string;season:number;episode:number};
type Detail={title_key:string;title:string;season:string|null;season_year:number|null;premiere_on:string|null;season_count:number;episode_count:number;demo:boolean;availability:"listed"|"preview"|"upcoming";episodes:Episode[]};
type Presentation={title?:{synopsis?:string;genre?:string;poster?:{path?:string}};episode?:{episode_title?:string};duration_seconds?:number};
const dates=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeZone:"UTC"});
const count=(n:number,word:string)=>n+" "+word+(n===1?"":"s");
export default async function TitleDetails({params,searchParams}:{params:Promise<{titleKey:string}>;searchParams:Promise<Record<string,string|string[]|undefined>>}){
 const {titleKey}=await params;
 const p=await searchParams;
 const filters=catalogFilters(p);
 const context=catalogParams(filters);
 const back=catalogHref(filters);
 const db=createAdminClient();
 const result=db&&titleKey.length>0&&titleKey.length<=200?await db.rpc("anime_public_title_detail",{p_title_key:titleKey}):null;
 const detail:Detail|null=!result?.error&&result?.data?.title_key===titleKey&&Array.isArray(result?.data?.episodes)?result.data:null;
 if(!detail)return <CatalogShell><Link className="ac-detail-back" href={back}>← Back to catalog</Link><section className="sr-card" role="status"><h2>{!db||result?.error?"Title details are temporarily unavailable":"Title unavailable"}</h2><p>{!db||result?.error?"Please try again later.":"This title is not currently in the public catalog."}</p>{(!db||result?.error)&&<Link className="sr-link" href={"/shows/"+encodeURIComponent(titleKey)+"?"+context}>Try again</Link>}</section></CatalogShell>;
 const seasons=[...new Set(detail.episodes.map(e=>e.season))].sort((a,b)=>a-b);
 const chosen=seasons.includes(Number(p.episodeSeason))?Number(p.episodeSeason):seasons[0];
 const episodes=detail.episodes.filter(e=>e.season===chosen);
 const presentation:Record<string,Presentation>={};
 if(db&&!detail.demo){
  const ids=[...new Set([detail.episodes[0]?.id,...episodes.map(e=>e.id)].filter((id):id is string=>!!id))];
  for(let i=0;i<ids.length;i+=25){
   const response=await db.rpc("anime_listing_presentation",{p_listings:ids.slice(i,i+25)});
   if(!response.error&&response.data&&typeof response.data==="object")Object.assign(presentation,response.data);
  }
 }
 const titleMeta=Object.values(presentation).find(v=>v.title?.synopsis||v.title?.genre||v.title?.poster)?.title;
 const demoMeta=detail.demo&&db?await db.rpc("anime_demo_artwork",{p_title_key:titleKey}):null;
 const demo=demoMeta?.error?null:demoMeta?.data;
 const poster=detail.demo?demo?.poster_path:titleMeta?.poster?.path;
 const genre=detail.demo?demo?.genre:titleMeta?.genre;
 const synopsis=detail.demo?demo?.synopsis:titleMeta?.synopsis;
 return <CatalogShell>
  <Link className="ac-detail-back" href={back}>← Back to catalog</Link>
  <DetailHero cover={<Cover path={poster} title={detail.title}/>}>
   <p className="ac-context">{detail.demo?(detail.availability==="upcoming"?"Upcoming demo":"Demo preview"):"Published title"}</p>
   <h2>{detail.title}</h2>
   <p className="ac-meta">{count(detail.season_count,"season")} · {count(detail.episode_count,"episode")}</p>
   <p className="ac-meta">{detail.season?detail.season+" "+detail.season_year:"Premiere date unverified"}{detail.premiere_on?" · "+(detail.availability==="upcoming"?"Premieres ":"Premiered ")+dates.format(new Date(detail.premiere_on+"T00:00:00Z")):""}</p>
   {genre&&<p className="ac-meta">{genre}</p>}
   <p>{synopsis||"Synopsis not yet provided."}</p>
  </DetailHero>
  <section className="ac-section" aria-labelledby="episodes-heading"><h2 id="episodes-heading">Seasons and episodes</h2>
   {detail.demo?<div className="sr-card" role="status"><p>This is a fictional catalog preview. The season and episode counts are demo metadata; no playable episodes have been published.</p>{detail.availability==="upcoming"&&<p>Scheduled demo premiere: {detail.premiere_on}</p>}</div>:<>
    <nav className="ac-tabs" aria-label="Choose season">{seasons.map(s=><Link key={s} scroll={false} href={"/shows/"+encodeURIComponent(titleKey)+"?"+new URLSearchParams({...Object.fromEntries(context),episodeSeason:String(s)})+"#episodes-heading"} aria-current={chosen===s?"page":undefined}>Season {s}</Link>)}</nav>
    <ul className="ac-episode-list">{episodes.map(e=><li key={e.id} className="ac-episode-row"><div><strong>Episode {e.episode}{presentation[e.id]?.episode?.episode_title?" · "+presentation[e.id].episode!.episode_title:""}</strong>{typeof presentation[e.id]?.duration_seconds==="number"&&<p className="ac-meta">{Math.ceil(presentation[e.id].duration_seconds!/60)} min</p>}</div><Link prefetch={false} href={"/watch/"+e.id}>Watch episode <span aria-hidden="true">→</span></Link></li>)}</ul>
    <p className="ac-meta">Playback requires a subscriber account, active access and valid streaming rights in your region.</p>
   </>}
  </section>
 </CatalogShell>;
}
