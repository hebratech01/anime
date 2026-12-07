"use server";
import {redirect} from "next/navigation";
import {revalidatePath} from "next/cache";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {uuid,pageNumber,releaseWindow,withdrawalReason} from "@/lib/portal/content-operations";
const path="/admin/rights/publication";
export async function savePublication(form:FormData){
 const staff=await requireAdmin();
 const id=uuid(form.get("clearance")),op=form.get("op"),db=createAdminClient();
 const page=pageNumber(String(form.get("page")??""));const back=(result:string)=>path+"?"+new URLSearchParams({page:String(page),result})+(id?"#episode-"+id:"");
 if(!id||!db||form.get("confirmed")!=="yes")redirect(back("error"));
 let ok=false;
 if(op==="schedule"){
  const dates=releaseWindow(form.get("from"),form.get("until"));
  if(!dates)redirect(back("error"));
  const r=await db.rpc("anime_schedule_episode",{p_staff:staff.id,p_clearance:id,p_from:dates.from,p_until:dates.until});
  ok=!r.error&&Boolean(r.data);
 }else if(op==="withdraw"){
  const reason=withdrawalReason(form.get("reason"));
  if(!reason)redirect(back("error"));
  const r=await db.rpc("anime_withdraw_episode",{p_staff:staff.id,p_clearance:id,p_reason:reason});
  ok=!r.error;
 }
 revalidatePath("/admin/rights");
 revalidatePath("/admin");
 revalidatePath("/portal");
 redirect(back(ok?"saved":"error"));
}
