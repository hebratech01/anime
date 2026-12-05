"use client";
import {useState} from "react";
import {useRouter} from "next/navigation";
import {createClient} from "@/lib/supabase/client";
import {deliveryPath,maxUploadBytes,mp4Header,uploadFileAllowed} from "@/lib/portal/delivery-media";
export default function DeliveryUpload({delivery,attachOnly}:{delivery:string;attachOnly:boolean}){
 const [file,setFile]=useState<File|null>(null),[busy,setBusy]=useState(false),[message,setMessage]=useState("");
 const router=useRouter();
 async function submit(){
  if(busy)return;
  const path=deliveryPath(delivery);if(!path)return;
  setBusy(true);setMessage("");
  try{
   const db=createClient();
   if(!attachOnly){
    if(!file||!uploadFileAllowed(file.name,file.size,file.type)||!mp4Header(new Uint8Array(await file.slice(0,12).arrayBuffer()))){setMessage("Choose a valid MP4 file up to "+Math.floor(maxUploadBytes/1024/1024)+" MB.");return;}
    setMessage("Uploading private episode file…");
    const stored=await db.storage.from("anime-licensed-media").upload(path,file,{contentType:"video/mp4",upsert:false,cacheControl:"0"});
    if(stored.error){setMessage("Upload not confirmed. Refresh the delivery status before retrying; existing files are never overwritten.");router.refresh();return;}
   }
   setMessage("Checking stored file…");
   const r=await db.rpc("anime_attach_delivery_media",{p_delivery:delivery});
   if(r.error||r.data!==true){setMessage("File receipt could not be confirmed. Refresh and attach the existing upload if available.");router.refresh();return;}
   setMessage("Episode attached to this delivery.");setFile(null);router.refresh();
  }catch{setMessage("Upload or receipt interrupted. Refresh the delivery status.");router.refresh();}
  finally{setBusy(false);}
 }
 return <div className="media-upload">{!attachOnly&&<label>Episode MP4 (up to 50 MB)<input type="file" accept="video/mp4,.mp4" disabled={busy} onChange={e=>setFile(e.target.files?.[0]??null)}/></label>}
 <button type="button" onClick={submit} disabled={busy||(!attachOnly&&!file)}>{busy?"Processing…":attachOnly?"Confirm uploaded file":"Upload episode"}</button>
 {message&&<p role="status" aria-live="polite">{message}</p>}
 <button type="button" disabled={busy} onClick={()=>router.refresh()}>Refresh status</button>
 </div>;
}
