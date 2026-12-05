"use server";
import {redirect} from "next/navigation";
import {revalidatePath} from "next/cache";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {checkoutReady,startCheckout} from "@/lib/payments/checkout";
import {recoverXenditPlanPayment} from "@/lib/payments/xendit";

const plan="/portal/plan";
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
export async function payForPeriod(form:FormData) {
  const {user,account}=await requirePortal();
  if(account.account_type!=="subscriber")redirect("/portal");
  const key=form.get("requestKey");
  if(!checkoutReady() || typeof key!=="string" || !uuid.test(key)) redirect(plan+"?notice=unavailable");
  const result=await createAdminClient()?.rpc("anime_begin_plan_purchase",{p_actor:user.id,p_request_key:key});
  if(!result?.data || result.error)redirect(plan+"?notice=unavailable");
  if(result.data.state!=="pending")redirect(plan);
  let url:string;
  try {
    const checkout=await startCheckout({orderId:result.data.purchase_id,amountCentavos:result.data.amount_centavos,label:"Anime · 30 days",returnPath:plan});
    url=checkout.checkoutUrl;
  } catch {redirect(plan+"?notice=pending");}
  redirect(url);
}
export async function requestPeriodRefund(form:FormData) {
  const {user,account}=await requirePortal();
  if(account.account_type!=="subscriber")redirect("/portal");
  const purchase=form.get("purchase");
  if(typeof purchase!=="string" || !uuid.test(purchase))redirect(plan+"?notice=unavailable");
  const result=await createAdminClient()?.rpc("anime_request_unused_refund",{p_actor:user.id,p_purchase:purchase});
  if(result?.error||!result?.data)redirect(plan+"?notice=unavailable");
  revalidatePath(plan);
  redirect(plan+"?notice=refund-requested");
}

export async function checkPlanPayment(form:FormData){
 const {user,account}=await requirePortal();
 if(account.account_type!=="subscriber")redirect("/portal");
 const purchase=form.get("purchase");
 if(typeof purchase!=="string"||!uuid.test(purchase))redirect(plan+"?notice=payment-unavailable");
 const result=await recoverXenditPlanPayment(user.id,purchase.toLowerCase());
 revalidatePath(plan);
 redirect(plan+"?notice="+(result==="updated"?"payment-updated":result==="pending"?"payment-pending":result==="ended"?"payment-ended":"payment-unavailable"));
}
