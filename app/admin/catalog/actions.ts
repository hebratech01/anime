"use server";
import {redirect} from "next/navigation";
import {revalidatePath} from "next/cache";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";

const catalog="/admin/catalog";
function manilaDate(value:FormDataEntryValue|null) {
  if(value===null||value==="")return null;
  if(typeof value!=="string"||!/^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(value)) redirect(catalog+"?notice=invalid");
  const date=new Date(value+":00+08:00");
  if(!Number.isFinite(date.getTime())||new Date(date.getTime()+8*3600000).toISOString().slice(0,16)!==value) redirect(catalog+"?notice=invalid");
  return date.toISOString();
}
export async function scheduleEpisode(form:FormData) {
  const staff=await requireAdmin();
  const result=await createAdminClient()?.rpc("anime_schedule_episode",{p_staff:staff.id,p_clearance:form.get("clearance"),
    p_from:manilaDate(form.get("start")),p_until:manilaDate(form.get("end"))});
  if(!result||result.error)redirect(catalog+"?notice=changed");
  revalidatePath(catalog);revalidatePath("/");revalidatePath("/portal");
  redirect(catalog+"?notice=scheduled");
}
export async function withdrawEpisode(form:FormData) {
  const staff=await requireAdmin();
  const result=await createAdminClient()?.rpc("anime_withdraw_episode",{p_staff:staff.id,p_clearance:form.get("clearance"),p_reason:form.get("reason")});
  if(!result||result.error)redirect(catalog+"?notice=changed");
  revalidatePath(catalog);revalidatePath("/");revalidatePath("/portal");
  redirect(catalog+"?notice=withdrawn");
}
