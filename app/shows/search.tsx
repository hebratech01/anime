"use client";
import {useEffect,useRef,useState,useTransition} from "react";
import {useRouter} from "next/navigation";
import {catalogHref,type CatalogFilters} from "./params";

export default function CatalogSearch({filters,years,genres}:{filters:CatalogFilters;years:number[];genres:string[]}){
 const router=useRouter();
 const [draft,setDraft]=useState(filters);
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
  const next={...current.current,...patch,page:"1"};
  current.current=next;setDraft(next);
  if(timer.current)clearTimeout(timer.current);
  if(delay)timer.current=setTimeout(()=>navigate(current.current),350);else navigate(next);
 }
 const active=!!(draft.q||draft.year||draft.season||draft.genre||draft.sort!=="default"||draft.view!=="all");
 return <form className="ac-search" action="/shows" onSubmit={e=>{e.preventDefault();navigate(current.current)}}>
  <div className="ac-search-row"><label className="sr-only" htmlFor="anime-search">Search anime</label><input id="anime-search" ref={input} name="q" type="search" value={draft.q} maxLength={100} placeholder="Search anime…" onChange={e=>update({q:e.target.value},true)}/>
  {draft.q&&<button type="button" onClick={()=>{update({q:""});input.current?.focus()}}>Clear</button>}</div>
  <div className="ac-tabs" role="group" aria-label="Catalog view">{([["all","All anime"],["new","New releases"],["upcoming","Coming soon"]] as const).map(([key,label])=><button type="button" key={key} aria-pressed={draft.view===key} onClick={()=>update({view:key})}>{label}</button>)}</div>
  <div className="ac-filter-grid">
   <label>Genre<select name="genre" value={draft.genre} onChange={e=>update({genre:e.target.value})}><option value="">All genres</option>{[...new Set([...genres,...(draft.genre?[draft.genre]:[])])].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Year<select name="year" value={draft.year} onChange={e=>update({year:e.target.value})}><option value="">All years</option>{[...new Set([...years.map(String),...(draft.year?[draft.year]:[])])].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Season<select name="season" value={draft.season} onChange={e=>update({season:e.target.value})}><option value="">All seasons</option>{["Winter","Spring","Summer","Fall"].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Sort<select name="sort" value={draft.sort} onChange={e=>update({sort:e.target.value as CatalogFilters["sort"]})}><option value="default">Recommended</option><option value="newest">Newest first</option><option value="oldest">Oldest first</option><option value="az">Title A–Z</option></select></label>
  </div>
  <div className="ac-filter-feedback"><span role="status">{pending?"Updating results…":""}</span>{active&&<button type="button" className="ac-reset" onClick={()=>navigate({q:"",view:"all",year:"",season:"",genre:"",sort:"default",page:"1"})}>Reset filters</button>}</div>
 </form>
}
