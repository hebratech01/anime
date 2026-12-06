import AnimeArtwork from "./anime-artwork";
import {createClient} from "@/lib/supabase/server";
import type { Presentation } from "@/lib/portal/artwork";
import Link from "next/link";
import DeliveryUpload from "./delivery-upload";
import type {MediaStatus} from "@/lib/portal/delivery-media";
const names:Record<string,string>={legacy:"Existing delivery — original inspection workflow",held:"Current supplier or contract needs review",changed:"Attached media version unavailable",attached:"Exact episode file attached",uploaded:"Uploaded — awaiting receipt",awaiting_file:"Awaiting episode file"};
export default async function DeliveryMedia({id,status,staff}:{id:string;status:MediaStatus|null;staff:boolean}){
 if(!status)return staff?null:<p>Episode file status unavailable.</p>;
 const db=await createClient();
 const art=await db.rpc("anime_delivery_presentation",{p_delivery:id});
 const presentation:Presentation|null=art.error?null:art.data;
 return <section className="delivery-media"><h4>Episode file</h4><AnimeArtwork asset={presentation?.thumbnail} className="anime-artwork-card"/><p role="status">{names[status.state]}</p>
 {status.state==="attached"&&<p>{Math.ceil((status.bytes??0)/1024).toLocaleString("en-PH")} KB · {status.review_duration?status.review_duration+" seconds inspected":"Awaiting independent inspection"}</p>}
 {!staff&&(status.can_upload||status.can_attach)&&<DeliveryUpload key={id+status.state} delivery={id} attachOnly={status.can_attach===true}/>}
 {staff&&status.can_inspect&&<Link href={"/admin/rights/media/"+id}>Inspect exact episode</Link>}
 {staff&&status.can_accept&&<p>Inspection recorded by you. Positive acceptance is available.</p>}
 {status.state==="changed"&&<p role="alert">Do not accept or release this delivery. The recorded private object is no longer current.</p>}
 </section>;
}
