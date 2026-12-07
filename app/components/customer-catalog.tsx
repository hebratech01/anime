import SavedItems,{SaveItem} from "./saved-items";
import AnimeArtwork from "./anime-artwork";
import SearchHistory from "./search-history";
import type { ListingPresentation } from "@/lib/portal/artwork";
import CustomerActivity from "./customer-activity";
import SchoolSamples from "./school-samples";
import { headers } from "next/headers";
import SubscriberNav from "./subscriber-nav";
import Form from "next/form";
import Link from "next/link";
import { departmentId, departmentName } from "@/lib/portal/config";
import { catalogConfig } from "@/lib/portal/customer-config";
import { createAdminClient } from "@/lib/supabase/admin";

type Listing = { id: string; title: string; label: string; price?: number; available?: number };
type Upcoming = Listing & {release_at:string};
type Result = { upcoming?:Upcoming[]; items: Listing[]; access: { state: "active" | "inactive" | "unavailable"; endsAt?: string } | null };

const pesos = new Intl.NumberFormat("en-PH", { style: "currency", currency: "PHP" });
type Continue = { id:string; title:string; season:number; episode:number; position_seconds:number };

export default async function CustomerCatalog({ id, displayName, query, page }: { id: string; displayName: string; query?: string; page?: string }) {
  const search = typeof query === "string" ? query.trim().slice(0,100) : "";
  const requested = typeof page === "string" && /^\d{1,6}$/.test(page) ? Number(page) : 1;
  const current = Math.max(1, Math.min(100000, requested));
  const client = createAdminClient();
  const country=process.env.VERCEL==="1"?(await headers()).get("x-vercel-ip-country"):null;
  const [response,recent]=await Promise.all([
    client?.rpc("department_customer_catalog",{p_actor:id,p_query:search,p_page:current}),
    !search && current===1 && country ? client?.rpc("anime_continue_watching",{p_actor:id,p_country:country}):null
  ]);
  const continued:Continue[]=recent?.data??[];
  const data: Result | null = response?.error || !Array.isArray(response?.data?.items) ? null : response.data;
  const items = data?.items.slice(0,24) ?? [];
  const upcoming=data?.upcoming??[];
  const artworkIds=[...new Set([...items,...upcoming,...continued].map(item=>item.id))];
  const artResult = artworkIds.length ? await client?.rpc("anime_listing_presentation",{p_listings:artworkIds}) : null;
  const presentation: Record<string,ListingPresentation> = !artResult?.error && artResult?.data ? artResult.data : {};
  const stamp=(seconds:number)=>`${Math.floor(Math.max(0,seconds)/60)}:${String(Math.floor(Math.max(0,seconds)%60)).padStart(2,"0")}`;
  const canAdvance = (data?.items.length ?? 0) > 24;
  const pageHref = (pageNumber: number) => "/portal?" + new URLSearchParams({ q: search, page: String(pageNumber) });


  return <main className="sr-shell sp-panel an-viewer" data-dept={departmentId}>
    <SubscriberNav current="watch"/>
    <header className="sr-top"><div><p className="sr-kicker">{departmentName}</p><h1>Watch</h1><p>{displayName}</p></div></header>
    <SavedItems key={id} account={id} heading="Watchlist" kinds={["episode"]}/>{continued.length>0&&<section className="sr-card an-resume"><h2>Continue watching</h2><ul className="sr-list an-show-grid">{continued.map(r=><li key={r.id} className="sr-list-item"><AnimeArtwork asset={presentation[r.id]?.episode?.thumbnail??presentation[r.id]?.title?.thumbnail} className="anime-artwork-card"/><div><strong><Link prefetch={false} href={`/watch/${r.id}`}>{r.title} · S{r.season} E{r.episode}</Link></strong><small>Resume at {stamp(r.position_seconds)}</small>{presentation[r.id]?.duration_seconds>0&&<progress aria-label="Watch progress" value={Math.min(r.position_seconds,presentation[r.id].duration_seconds)} max={presentation[r.id].duration_seconds}/>}</div></li>)}</ul></section>}
    <section className="sr-card" aria-labelledby="browse">
      <h2 id="browse">Available episodes</h2>
      <Form action="/portal" className="sr-filter">
        <label>Search by title<input type="search" name="q" defaultValue={search} maxLength={100} /></label>
        <button type="submit">Search</button>
        {search ? <Link className="sr-link" href="/portal">Clear search</Link> : null}
      </Form>
      <SearchHistory key={id} account={id} query={search}/>
      {!data ? <p className="sr-alert" role="status">{catalogConfig.error}</p>
        : !items.length ? <p role="status">{current > 1 ? "There are no more results." : search ? "No matching results." : catalogConfig.empty}</p> : null}
      <ul className="sr-list an-show-grid">{items.map(entry => <li key={entry.id} className="sr-list-item">
        <AnimeArtwork asset={presentation[entry.id]?.episode?.thumbnail ?? presentation[entry.id]?.title?.thumbnail} className="anime-artwork-card"/>
        <div><strong><Link prefetch={false} href={`/watch/${entry.id}`}>{entry.title}</Link></strong><small>{data?.access?.state==="active"?"Watch now":"Subscription required"} · {entry.label}{entry.price !== undefined ? " · " + pesos.format(entry.price/100) : ""}</small></div>
        <SaveItem account={id} kind="episode" id={entry.id} title={entry.title} label={entry.label}/>
      </li>)}</ul>
      <p className="sr-note">{catalogConfig.action}</p>
      {data && (current > 1 || canAdvance) ? <nav className="sr-pages" aria-label="Catalog pages">
        {current > 1 ? <Link href={pageHref(current - 1)}>Previous</Link> : null}
        <span>Page {current}</span>
        {canAdvance ? <Link href={pageHref(current + 1)}>Next</Link> : null}
      </nav> : null}
    </section>{current===1&&upcoming.length>0&&<section className="sr-card"><h2>Coming soon</h2><ul className="sr-list an-show-grid">{upcoming.map(entry=><li key={entry.id} className="sr-list-item"><AnimeArtwork asset={presentation[entry.id]?.episode?.thumbnail??presentation[entry.id]?.title?.thumbnail} className="anime-artwork-card"/><div><strong>{entry.title}</strong><small>{entry.label}</small><small>Coming {new Intl.DateTimeFormat("en-PH",{month:"short",day:"numeric",year:"numeric",timeZone:"Asia/Manila"}).format(new Date(entry.release_at))}</small></div><SaveItem account={id} kind="episode" id={entry.id} title={entry.title} label={entry.label}/></li>)}</ul></section>}{current===1&&<SchoolSamples search={search}/>}<CustomerActivity/>
  </main>;
}
