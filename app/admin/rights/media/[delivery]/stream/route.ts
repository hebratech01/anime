import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {uuid} from "@/lib/portal/content-operations";
import {rangeAllowed} from "@/lib/portal/delivery-media";
import {readMedia} from "../read";
export const dynamic="force-dynamic";
export const runtime="nodejs";
const headers={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff","Accept-Ranges":"bytes"};
const fail=(status:number)=>new Response(null,{status,headers});
export async function GET(request:Request,{params}:{params:Promise<{delivery:string}>}){
 await requireAdmin();
 const delivery=uuid((await params).delivery),query=new URL(request.url).searchParams,version=query.get("version"),range=request.headers.get("range");
 if(!delivery||!version||version.length>200||query.getAll("version").length!==1)return fail(404);
 if(!rangeAllowed(range))return fail(416);
 const allowed=await readMedia(delivery);
 if(!allowed?.can_inspect||allowed.object_version!==version||!allowed.path)return fail(403);
 const db=createAdminClient();if(!db)return fail(503);
 const signed=await db.storage.from("anime-licensed-media").createSignedUrl(allowed.path,30);
 if(signed.error||!signed.data)return fail(404);
 const source=await fetch(signed.data.signedUrl,{cache:"no-store",signal:request.signal,headers:range?{Range:range}:{}});
 if(!source.ok||!source.body)return fail(source.status===416?416:502);
 const still=await readMedia(delivery);
 if(!still?.can_inspect||still.object_version!==version||still.path!==allowed.path){await source.body.cancel();return fail(403);}
 const reader=source.body.getReader();let nextCheck=Date.now()+5000;
 const body=new ReadableStream({async pull(controller){
  if(Date.now()>=nextCheck){const current=await readMedia(delivery);if(!current?.can_inspect||current.object_version!==version||current.path!==allowed.path){await reader.cancel();controller.error(new Error("Media permission changed"));return;}nextCheck=Date.now()+5000;}
  const chunk=await reader.read();if(chunk.done)controller.close();else controller.enqueue(chunk.value);
 },cancel(reason){return reader.cancel(reason);}});
 const h=new Headers({...headers,"Content-Type":"video/mp4","Content-Disposition":"inline"});
 for(const k of ["content-length","content-range"]){const v=source.headers.get(k);if(v)h.set(k,v);}
 return new Response(body,{status:source.status,headers:h});
}
