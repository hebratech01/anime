import { headers } from "next/headers";
import Player from "./player";
import Link from "next/link";
import { requirePortal } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

export default async function Episode({ params }: { params: Promise<{ id: string }> }) {
  const { user, account } = await requirePortal();
  const { id } = await params;
  const db = createAdminClient();
  const country = process.env.VERCEL === "1" ? (await headers()).get("x-vercel-ip-country") : null;
  const allowed = db && account.account_type === "subscriber" && country && /^[0-9a-f-]{36}$/i.test(id)
    ? await db.rpc("anime_open_episode", { p_actor: user.id, p_listing: id, p_country: country }).maybeSingle<{authorization:string;path:string;expires:string}>() : null;
  const grant = allowed?.data;
  return <main className="sr-shell sp-panel an-watch" data-dept="anime"><Link href="/portal">Back to catalog</Link><h1>Watch episode</h1>
    {grant ? <Player authorization={grant.authorization}/> :
    <p>Playback is unavailable for this account, location, or release.</p>}
  </main>;
}
