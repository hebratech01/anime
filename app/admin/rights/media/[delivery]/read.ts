import {createClient} from "@/lib/supabase/server";
import {mediaStatus} from "@/lib/portal/delivery-media";
export async function readMedia(delivery:string){
 const db=await createClient();const r=await db.rpc("anime_delivery_media_status",{p_delivery:delivery});
 return r.error?null:mediaStatus(r.data,delivery);
}
