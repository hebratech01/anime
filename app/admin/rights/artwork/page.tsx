import Link from "next/link";
import Form from "next/form";
import AnimeArtwork from "@/app/components/anime-artwork";
import { requireAdmin } from "@/lib/auth/authorization";
import { createClient } from "@/lib/supabase/server";
import { artworkId, episodeCoordinate, type Asset, type Presentation } from "@/lib/portal/artwork";
import { saveArtwork } from "./actions";
import "@/app/components/commercial.css";

type Workspace = {
  titles: {id: string; title: string}[];
  assets: Asset[];
  title: Presentation | null;
  episode: Presentation | null;
};
const slots = {thumbnail: "Primary thumbnail", poster: "Poster", hero: "Banner", preview: "Preview art"} as const;

export default async function ArtworkPage({searchParams}: {searchParams: Promise<Record<string, string | undefined>>}) {
  await requireAdmin();
  const q = await searchParams;
  const item = artworkId(q.item) ? q.item : null;
  const season = episodeCoordinate(q.season) ?? 1;
  const episode = episodeCoordinate(q.episode) ?? 1;
  const db = await createClient();
  const {data, error} = await db.rpc("anime_artwork_admin", {p_item:item,p_season:season,p_episode:episode});
  const work = !error && data?.titles && Array.isArray(data.assets) ? data as Workspace : null;
  return <main className="commercial anime-artwork-editor">
    <nav><Link href="/admin/rights">Rights</Link> · <Link href="/admin/rights/publication">Episode publication</Link></nav>
    <header><h1>Catalog artwork</h1></header>
    {q.status === "saved" && <p role="status">Saved.</p>}
    {q.status === "error" && <p role="alert">Could not save. Reload and check the selected assets.</p>}
    {!work ? <p role="alert">Artwork records are unavailable.</p> : <>
      <Form action="/admin/rights/artwork">
        <label>Title<select name="item" defaultValue={item ?? ""} required>
          <option value="">Select a title</option>
          {work.titles.map(t => <option key={t.id} value={t.id}>{t.title}</option>)}
        </select></label>
        <label>Season<input name="season" type="number" min={1} max={9999} defaultValue={season} required /></label>
        <label>Episode<input name="episode" type="number" min={1} max={9999} defaultValue={episode} required /></label>
        <button>Open</button>
      </Form>
      {item && work.titles.some(t => t.id === item) && <>
        <Editor key={item + "-title"} {...{item,season,episode}} scope="title" entry={work.title} assets={work.assets.filter(a => a.scope === "title")} />
        <Editor key={item + "-" + season + "-" + episode} {...{item,season,episode}} scope="episode" entry={work.episode}
          assets={work.assets.filter(a => a.scope === "episode" && a.season === season && a.episode === episode)} />
        {!!work.episode?.stills.length && <section><h2>Episode stills</h2><ul className="anime-artwork-choices">
          {work.episode.stills.map(still => <li key={still.asset_key}><AnimeArtwork asset={still} /></li>)}
        </ul></section>}
      </>}
    </>}
  </main>;
}

function Editor({item,season,episode,scope,entry,assets}: {
  item:string;season:number;episode:number;scope:"title"|"episode";entry:Presentation|null;assets:Asset[];
}) {
  const isTitle = scope === "title";
  return <section><h2>{isTitle ? "Title details" : "Episode details"}</h2>
    {!!assets.length && <ul className="anime-artwork-choices" aria-label="Available artwork">
      {assets.map(asset => <li key={asset.asset_key}><AnimeArtwork asset={asset} /><span>{asset.asset_key}</span></li>)}
    </ul>}
    <form action={saveArtwork}>
      <input type="hidden" name="item" value={item} />
      <input type="hidden" name="season" value={season} />
      <input type="hidden" name="episode" value={episode} />
      <input type="hidden" name="scope" value={scope} />
      <input type="hidden" name="revision" value={entry?.revision ?? 0} />
      {isTitle ? <label>Genre<input name="genre" maxLength={60} defaultValue={entry?.genre ?? ""} /></label> :
        <label>Episode title<input name="episode_title" maxLength={180} defaultValue={entry?.episode_title ?? ""} /></label>}
      <label>Synopsis<textarea name="synopsis" maxLength={800} defaultValue={entry?.synopsis ?? ""} /></label>
      {(isTitle ? ["thumbnail","poster","hero","preview"] as const : ["thumbnail","preview"] as const).map(slot =>
        <label key={slot}>{slots[slot]}<select name={slot} defaultValue={entry?.[slot]?.asset_key ?? ""}>
          <option value="">None</option>
          {assets.map(asset => <option value={asset.asset_key} key={asset.asset_key}>{asset.asset_key}</option>)}
        </select></label>)}
      <button>Save {scope}</button>
    </form>
  </section>;
}
