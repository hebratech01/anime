import Link from "next/link";
import { createAdminClient } from "@/lib/supabase/admin";
import CatalogSearch from "./search";
import { CatalogShell, CatalogGrid } from "./structure";

type Title = { title_key: string; title: string; premiere_on: string | null; season: string | null; season_year: number | null; season_count: number; episode_count: number; is_new: boolean; demo: boolean; availability: "listed" | "preview" | "upcoming" };
type Catalog = { season: string; year: number; items: Title[] };
const dates = new Intl.DateTimeFormat("en-PH",{ dateStyle:"medium",timeZone:"UTC" });
const count = (n:number,word:string) => n + " " + word + (n===1?"":"s");

export default async function Shows({searchParams}:{searchParams:Promise<{q?:string;page?:string;view?:string}>}) {
 const params=await searchParams;
 const query=typeof params.q==="string"?params.q.trim().slice(0,100):"";
 const view=params.view==="new"||params.view==="upcoming"?params.view:"all";
 const page=typeof params.page==="string"&&/^\d{1,6}$/.test(params.page)?Math.max(1,Math.min(100000,Number(params.page))):1;
 const result=await createAdminClient()?.rpc("anime_public_seasonal_catalog",{p_query:query,p_page:page,p_view:view});
 const data:Catalog|null=!result?.error&&Array.isArray(result?.data?.items)?result.data:null;
 const items=data?.items.slice(0,24)??[];
 const url=(nextView:string,n=1)=>"/shows?"+new URLSearchParams({q:query,view:nextView,page:String(n)});
 const groups=[{key:"new",heading:data?"New releases · "+data.season+" "+data.year:"New releases",items:items.filter(t=>t.is_new)},
 {key:"library",heading:"Browse the library",items:items.filter(t=>!t.is_new&&t.availability!=="upcoming")},
 {key:"upcoming",heading:"Coming soon",items:items.filter(t=>t.availability==="upcoming")}];
 return <CatalogShell>
  <CatalogSearch query={query} view={view}/>
  <nav className="ac-tabs" aria-label="Catalog filters">
   {[["all","All anime"],["new","New releases"],["upcoming","Coming soon"]].map(([key,label])=><Link key={key} href={url(key)} aria-current={view===key?"page":undefined}>{label}</Link>)}
  </nav>
  <p className="ac-context">{data?data.season+" "+data.year+" · Japanese broadcast season":"Explore anime by broadcast season"}</p>
  {items.some(t=>t.demo)&&<p className="ac-demo-note">Demo titles are fictional catalog previews and do not provide playback.</p>}
  {!data?<div className="sr-card" role="alert">The catalog is temporarily unavailable. <Link className="sr-link" href={url(view,page)}>Try again</Link></div>:items.length===0?<div className="sr-card" role="status">{query?"No anime match your search.":view==="new"?"No releases for this broadcast season yet.":view==="upcoming"?"No upcoming titles to show.":"No titles are available to browse yet."} <Link className="sr-link" href="/shows">Browse all anime</Link></div>:groups.filter(g=>g.items.length>0).map(g=><section key={g.key} className="ac-section"><h2>{g.heading}</h2><CatalogGrid>{g.items.map(t=><Link key={t.title_key} className="ac-title ac-clickable" href={"/shows/"+encodeURIComponent(t.title_key)+"?"+new URLSearchParams({q:query,view,page:String(page)})}>
   <div className="ac-cover" aria-hidden="true"><span>ANIME</span><strong>{t.title}</strong></div>
   <div className="ac-body"><h3>{t.title}</h3>
    <p className="ac-meta">{count(t.season_count,"season")} · {count(t.episode_count,"episode")}</p>
    <p className="ac-meta">{t.season?t.season+" "+t.season_year:"Premiere date unverified"}</p>
    {t.premiere_on&&<p className="ac-meta">{t.availability==="upcoming"?"Premieres ":"Premiered "}{dates.format(new Date(t.premiere_on+"T00:00:00Z"))}</p>}
    <span className="ac-tag">{t.demo?(t.availability==="upcoming"?"Upcoming demo":"Demo preview"):"Published title"}</span><span className="ac-details-action">View details <span aria-hidden="true">→</span></span>
   </div></Link>)}</CatalogGrid></section>)}
  {data&&(page>1||data.items.length>24)&&<nav className="sr-pages" aria-label="Catalog pages">{page>1&&<Link href={url(view,page-1)}>Previous</Link>}<span>Page {page}</span>{data.items.length>24&&page<100000&&<Link href={url(view,page+1)}>Next</Link>}</nav>}
 </CatalogShell>;
}
