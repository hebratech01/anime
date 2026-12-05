"use server";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {uuid} from "@/lib/portal/content-operations";
export async function assignBrief(form:FormData){
 const staff=await requireAdmin(),db=createAdminClient(),approval=uuid(form.get("approval")),qualification=uuid(form.get("qualification"));
 const path="/admin/supply-work/briefs";
 if(!db||!approval||!qualification||form.get("confirmed")!=="yes")redirect(path+"?result=error");
 const r=await db.rpc("department_assign_approved_brief",{p_staff:staff.id,p_approval:approval,p_qualification:qualification});
 redirect(path+"?result="+(!r.error&&r.data==="assigned"?"saved":"error"));
}
