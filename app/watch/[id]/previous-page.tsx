import { headers } from "next/headers";
import { redirect } from "next/navigation";
import Link from "next/link";
import Player from "./player";
import SubscriberNav from "@/app/components/subscriber-nav";
import { requirePortal } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

type EpisodeInfo={title:string;season:number;episode:number;state:"eligible"|"plan"|"region"|"unavailable";resume:number|null;next:string|null};
export default async function Episode({params}:{params:Promise<{id:string}>}) {
  const {user,account}=await requirePortal();
  if(account.account_type!=="subscriber") redirect("/portal");
  const {id}=await params;
  const db=createAdminClient();
  const country=process.env.VERCEL==="1"?(await headers()).get("x-vercel-ip-country"):null;
  const args={p_actor:user.id,p_listing:id,p_country:country};
  const result=db&&/^[0-9a-f-]{36}$/i.test(id)?await db.rpc("anime_episode_info",args):null;
  const info:EpisodeInfo|null=result?.error?null:result?.data??null;
  const allowed=info?.state==="eligible"?await db?.rpc("anime_open_episode",args).maybeSingle<{authorization:string}>():null;
  return <main className="sr-shell sp-panel an-watch" data-dept="anime"><SubscriberNav current="watch"/>
    <h1>{info?info.title:"Episode unavailable"}</h1>{info&&<p>Season {info.season} · Episode {info.episode}</p>}
    {allowed?.data?<Player key={allowed.data.authorization} authorization={allowed.data.authorization} resume={info?.resume??0}/>:
      <section className="sr-card" role="status">{info?.state==="plan"?<><p>This episode requires active prepaid access.</p><Link className="sr-link" href="/portal/plan">View my plan</Link></>:
        <p>{info?.state==="region"?"Streaming rights do not cover this episode in your location.":"Playback is currently unavailable for this release."}</p>}</section>}
    {allowed?.data&&info?.next&&<Link className="sr-link" prefetch={false} href={"/watch/"+info.next}>Next eligible episode</Link>}
  </main>;
}
