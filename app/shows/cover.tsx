"use client";
import {useState} from "react";
export function safePoster(value:unknown):string|null{
 return typeof value==="string"&&/^\/artwork\/[A-Za-z0-9/_-]+\.(webp|png|jpg|jpeg|svg)$/.test(value)?value:null;
}
export default function Cover({path,title}:{path?:string|null;title:string}){
 const src=safePoster(path);
 const [failed,setFailed]=useState<string|null>(null);
 return <div className="ac-cover">
  {src&&failed!==src?
   // eslint-disable-next-line @next/next/no-img-element
   <img src={src} alt="" width={400} height={600} loading="lazy" decoding="async" onError={()=>setFailed(src)}/>:
   <div className="ac-cover-fallback" role="img" aria-label={"No poster available for "+title}><svg viewBox="0 0 24 24" width="32" height="32" fill="none" stroke="currentColor" strokeWidth="1.5" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="m4 17 5-5 4 4 3-3 4 4"/><circle cx="16" cy="9" r="1.5"/></svg><span>Poster unavailable</span></div>}
 </div>
}
