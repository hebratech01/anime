"use client";
import {useEffect,useRef,useTransition} from "react";
import {useRouter} from "next/navigation";

export default function CatalogSearch({query,view}:{query:string;view:string}) {
 const router=useRouter();
 const input=useRef<HTMLInputElement>(null);
 const timer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const [pending,startTransition]=useTransition();
 useEffect(()=>{if(input.current&&document.activeElement!==input.current) input.current.value=query;},[query]);
 useEffect(()=>()=>{if(timer.current)clearTimeout(timer.current)},[view]);
 function search(value:string) {
  if(timer.current)clearTimeout(timer.current);
  const q=value.trim().slice(0,100);
  startTransition(()=>router.replace("/shows?"+new URLSearchParams({q,view}),{scroll:false}));
 }
 return <form className="ac-search" action="/shows" onSubmit={e=>{e.preventDefault();search(input.current?.value??"")}}>
  <input type="hidden" name="view" value={view}/>
  <label htmlFor="anime-search">Search anime</label>
  <div className="ac-search-row"><input id="anime-search" ref={input} name="q" type="search" defaultValue={query} maxLength={100} placeholder="Search by title…" onChange={e=>{const value=e.target.value;if(timer.current)clearTimeout(timer.current);timer.current=setTimeout(()=>search(value),350)}}/>
  <button type="button" onClick={()=>{if(input.current){input.current.value="";input.current.focus()}search("")}}>Clear</button></div>
  <span className="sr-only" role="status">{pending?"Updating catalog…":""}</span>
 </form>;
}
