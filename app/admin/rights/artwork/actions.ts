"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { requireAdmin } from "@/lib/auth/authorization";
import { artworkId, episodeCoordinate } from "@/lib/portal/artwork";

export async function saveArtwork(form: FormData) {
  await requireAdmin();
  const item = form.get("item");
  const season = episodeCoordinate(form.get("season"));
  const episode = episodeCoordinate(form.get("episode"));
  const scope = form.get("scope");
  const revision = form.get("revision");
  const base = "/admin/rights/artwork";
  if (!artworkId(item) || season === null || episode === null || (scope !== "title" && scope !== "episode") ||
      typeof revision !== "string" || !/^\d{1,9}$/.test(revision)) redirect(base + "?status=error");
  const params = new URLSearchParams({item, season: String(season), episode: String(episode)});
  const value = (key: string) => {
    const selected = form.get(key);
    return typeof selected === "string" ? selected.trim() || null : null;
  };
  const isTitle = scope === "title";
  const db = await createClient();
  const {data, error} = await db.rpc("anime_save_artwork", {
    p_item:item, p_season:isTitle ? 0 : season, p_episode:isTitle ? 0 : episode,
    p_expected:Number(revision), p_synopsis:value("synopsis"), p_genre:isTitle ? value("genre") : null,
    p_episode_title:isTitle ? null : value("episode_title"), p_thumbnail:value("thumbnail"),
    p_poster:isTitle ? value("poster") : null, p_hero:isTitle ? value("hero") : null, p_preview:value("preview"),
  });
  params.set("status", error || data !== true ? "error" : "saved");
  if (!error && data === true) {
    revalidatePath("/portal");
    revalidatePath("/watch/[id]", "page");
  }
  redirect(base + "?" + params);
}
