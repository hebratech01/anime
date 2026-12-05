"use server";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {uuid,manilaDate} from "@/lib/portal/content-operations";
const path="/admin/rights/clearance";
export async function recordClearance(f:FormData){
 await requireAdmin();
 const s=(k:string)=>String(f.get(k)??"").trim(), id=uuid(s("delivery"));
 const back=id?path+"?delivery="+id+"&result=":path+"?result=";
 const from=manilaDate(s("from")),until=manilaDate(s("until"));
 const countries=s("countries").split(/\s*,\s*/);
 const int=(k:string,min:number,max:number)=>/^\d{1,6}$/.test(s(k))&&Number(s(k))>=min&&Number(s(k))<=max?Number(s(k)):null;
 const season=int("season",1,10000),episode=int("episode",1,100000),duration=int("duration",1,86400);
 if(!id||f.get("confirmed")!=="yes"||!from||!until||Date.parse(from)>=Date.parse(until)||!season||!episode||!duration
 ||countries.length<1||countries.length>100||new Set(countries).size!==countries.length||countries.some(x=>!/^[A-Z]{2}$/.test(x))
 ||!s("title_key")||s("title_key").length>160||s("path").length>500||!/^[a-zA-Z0-9/_-]+[.]mp4$/.test(s("path"))
 ||["rights","qc","web","service","scope"].some(k=>s(k).length<1||s(k).length>300))redirect(back+"error");
 const db=await createClient();
 const r=await db.rpc("anime_record_accepted_clearance",{p_delivery:id,p_title_key:s("title_key"),p_season:season,p_episode:episode,p_path:s("path"),
 p_duration:duration,p_countries:countries,p_from:from,p_until:until,p_rights:s("rights"),p_qc:s("qc"),p_web:s("web"),p_service:s("service"),p_scope:s("scope")});
 redirect(back+(!r.error&&r.data?"saved":"error"));
}
