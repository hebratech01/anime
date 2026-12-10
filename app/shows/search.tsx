"use client";
import {useEffect,useRef,useState,useTransition} from "react";
import {useRouter} from "next/navigation";
import {catalogHref,changeCatalogFilters,type CatalogFilters} from "./params";

export default function CatalogSearch({filters,years,genres,currentPeriod}:{filters:CatalogFilters;years:number[];genres:string[];currentPeriod:{year:number;season:string}|null}){
 const router=useRouter();
 const [draft,setDraft]=useState(filters);
 const [expanded,setExpanded]=useState(false);
 const current=useRef(filters);
 const timer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const input=useRef<HTMLInputElement>(null);
 const [pending,startTransition]=useTransition();
 const signature=JSON.stringify(filters);
 useEffect(()=>{const next=JSON.parse(signature) as CatalogFilters;current.current=next;setDraft(next)},[signature]);
 useEffect(()=>()=>{if(timer.current)clearTimeout(timer.current)},[]);
 function navigate(next:CatalogFilters){
  if(timer.current){clearTimeout(timer.current);timer.current=null}
  current.current=next;setDraft(next);
  startTransition(()=>router.replace(catalogHref({...next,q:next.q.trim(),page:"1"}),{scroll:false}));
 }
 function update(patch:Partial<CatalogFilters>,delay=false){
  const next=changeCatalogFilters(current.current,patch);
  current.current=next;setDraft(next);
  if(timer.current)clearTimeout(timer.current);
  if(delay)timer.current=setTimeout(()=>navigate(current.current),350);else navigate(next);
 }
 const newView=draft.view==="new";
 const year=newView?String(currentPeriod?.year??""):draft.year;
 const season=newView?(currentPeriod?.season??""):draft.season;
 const sortLabels={default:"Catalog order",newest:"Newest first",oldest:"Oldest first",az:"Title A–Z"} as const;
 const chips: {key:"genre"|"year"|"season"|"sort";label:string}[]=[];
 if(draft.genre)chips.push({key:"genre",label:draft.genre});
 if(draft.year)chips.push({key:"year",label:draft.year});
 if(draft.season)chips.push({key:"season",label:draft.season});
 if(draft.sort!=="default")chips.push({key:"sort",label:sortLabels[draft.sort]});
 function clearAdvanced(){navigate({...current.current,genre:"",year:"",season:"",sort:"default",page:"1"})}
 function remove(key:typeof chips[number]["key"]){if(key==="sort")update({sort:"default"});else update({[key]:""})}
 return <form className="ac-search" data-pending={pending?"true":"false"} action="/shows" onSubmit={e=>{e.preventDefault();navigate(current.current)}}>
  <div className="ac-discovery-toolbar"><div className="ac-search-row"><svg className="ac-search-icon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 4 4"/></svg><label className="sr-only" htmlFor="anime-search">Search anime</label><input id="anime-search" ref={input} name="q" type="search" value={draft.q} maxLength={100} placeholder="Search anime…" onChange={e=>update({q:e.target.value},true)}/>
  {draft.q&&<button type="button" onClick={()=>{update({q:""});input.current?.focus()}}>Clear</button>}</div><button type="button" className="ac-filter-toggle" aria-expanded={expanded} aria-controls="anime-advanced-filters" onClick={()=>setExpanded(v=>!v)}><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/><circle cx="8" cy="7" r="2" fill="var(--sr-card)"/><circle cx="15" cy="12" r="2" fill="var(--sr-card)"/><circle cx="10" cy="17" r="2" fill="var(--sr-card)"/></svg>Filters{chips.length>0&&<span className="ac-filter-count">{chips.length}</span>}<span aria-hidden="true">{expanded?"▴":"▾"}</span></button></div>
  <div className="ac-tabs" role="group" aria-label="Catalog view">{([["all","All anime"],["new","New releases"],["upcoming","Coming soon"]] as const).map(([key,label])=><button type="button" key={key} aria-pressed={draft.view===key} onClick={()=>update({view:key})}>{label}</button>)}</div>
  <div id="anime-advanced-filters" className="ac-advanced-filters" hidden={!expanded}><div className="ac-filter-grid">
   <label>Genre<select name="genre" value={draft.genre} onChange={e=>update({genre:e.target.value})}><option value="">All genres</option>{[...new Set([...genres,...(draft.genre?[draft.genre]:[])])].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Release year<select name="year" value={year} onChange={e=>update({year:e.target.value})}><option value="">All years</option>{[...new Set([...years.map(String),...(year?[year]:[])])].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Broadcast season<select name="season" value={season} onChange={e=>update({season:e.target.value})}><option value="">All seasons</option>{["Winter","Spring","Summer","Fall"].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Sort<select name="sort" value={draft.sort} onChange={e=>update({sort:e.target.value as CatalogFilters["sort"]})}><option value="default">Catalog order</option><option value="newest">Newest first</option><option value="oldest">Oldest first</option><option value="az">Title A–Z</option></select></label>
  </div></div>
  {chips.length>0&&<div className="ac-active-filters" aria-label="Active filters">{chips.map(c=><button type="button" key={c.key} className="ac-chip" aria-label={"Remove "+c.label+" filter"} onClick={()=>remove(c.key)}>{c.label}<span aria-hidden="true">×</span></button>)}<button type="button" className="ac-reset" onClick={clearAdvanced}>Clear filters</button></div>}
  <span className={pending?"ac-pending":"sr-only"} role="status">{pending?"Updating results…":""}</span>
 </form>
}
