import { requirePortal } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

type Context = {params: Promise<{authorization:string}>};
async function session(request: Request, context: Context) {
  const {user, account} = await requirePortal();
  const db = createAdminClient();
  const {authorization} = await context.params;
  const country = process.env.VERCEL === "1" && request.headers.get("x-vercel-ip-country");
  if (!db || !country || account.account_type !== "subscriber" || !/^[0-9a-f-]{36}$/i.test(authorization)) return null;
  return { db, args: {p_actor:user.id, p_authorization:authorization, p_country:country} };
}

export async function POST(request: Request, context: Context) {
  if (request.headers.get("origin") !== new URL(request.url).origin) return new Response(null,{status:403});
  const access = await session(request,context);
  if (!access) return new Response(null,{status:403});
  const event = await access.db.rpc("anime_observe_delivery",{...access.args,p_playing:true});
  return new Response(null,{status:event.error ? 403 : 204});
}

export async function GET(request: Request, context: Context) {
  const access = await session(request,context);
  if (!access) return new Response(null,{status:403});
  const {db,args} = access;
  const {data:path,error} = await db.rpc("anime_delivery_path",args);
  if (error || !path) return new Response(null,{status:403});
  const {data} = await db.storage.from("anime-licensed-media").createSignedUrl(path,30);
  if (!data) return new Response(null,{status:404});
  const range = request.headers.get("range");
  if (range && !/^bytes=(?:\d+-\d*|-\d+)$/.test(range)) return new Response(null,{status:416});
  const source = await fetch(data.signedUrl,{cache:"no-store",signal:request.signal,headers:range ? {Range:range} : {}});
  if (!source.ok || !source.body) return new Response(null,{status:source.status === 416 ? 416 : 502});
  const reader = source.body.getReader();
  const first = await reader.read();
  if (first.done || !first.value.byteLength) return new Response(null,{status:502});
  const recorded = await db.rpc("anime_observe_delivery",{...args,p_playing:false});
  if (recorded.error) { await reader.cancel(); return new Response(null,{status:403}); }
  let recheckAt = Date.now() + 5000;
  const stream = new ReadableStream({
    start(controller){controller.enqueue(first.value);},
    async pull(controller) {
      if (Date.now() >= recheckAt) {
        const permission = await db.rpc("anime_delivery_path", args);
        if (permission.error || permission.data !== path) {
          await reader.cancel();
          controller.error(new Error("Playback access ended"));
          return;
        }
        recheckAt = Date.now() + 5000;
      }
      const next = await reader.read();
      if (next.done) controller.close();
      else controller.enqueue(next.value);
    },
    cancel(reason){return reader.cancel(reason);}
  });
  const headers=new Headers({"Content-Type":"video/mp4","Cache-Control":"private, no-store","Accept-Ranges":"bytes","X-Content-Type-Options":"nosniff"});
  for(const key of ["content-range","content-length"]) {const v=source.headers.get(key); if(v) headers.set(key,v);}
  return new Response(stream,{status:source.status,headers});
}
