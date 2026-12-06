import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import "@/app/components/commercial.css";
import "@/app/components/settlement.css";

const filters={attention:"Needs attention",all:"All clearances",expiring:"Expiring",expired:"Expired",revoked:"Revoked",future:"Future",active:"Active"} as const;
type Filter=keyof typeof filters;
const rights={revoked:"Revoked",expired:"Expired",future:"Future term",expiring:"Expiring soon",active:"Active term"} as const;
const publication={withdrawn:"Withdrawn",ended:"Publication ended",media_unavailable:"Media unavailable",unscheduled:"Not scheduled",scheduled:"Scheduled",not_started:"Term not started",live_window:"Published window"} as const;
const renewal={unlinked:"Contract linkage unavailable",successor_scheduled:"Successor scheduled at rights end",contract_recorded:"Renewal contract recorded",commitment_open:"Renewal commitment open",offer_ready:"Qualified renewal offer",no_linked_renewal:"No linked renewal"} as const;
type Row={id:string;item_id:string;revision:number;title:string;season:number;episode:number;countries:string[];rights_start:string;rights_end:string;publication_end:string|null;visible_from:string|null;rights_status:keyof typeof rights;publication_status:keyof typeof publication;renewal_status:keyof typeof renewal;contract_ref:string;request_id:string|null;attention:boolean};
type Data={observed_at:string;window_days:number;summary:Record<"total"|"attention"|"expiring"|"expired"|"revoked"|"future"|"active"|"media_unavailable",number>;rows:Row[]};
const date=(v:string|null)=>v?new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT":"—";
export default async function Page({searchParams}:{searchParams:Promise<{window?:string;status?:string;page?:string}>}){
 await requireAdmin();
 const q=await searchParams;
 const window=[7,30,60,90].includes(Number(q.window))?Number(q.window):30;
 const status:Filter=typeof q.status==="string"&&Object.hasOwn(filters,q.status)?q.status as Filter:"attention";
 const page=typeof q.page==="string"&&/^\d{1,6}$/.test(q.page)?Math.max(1,Math.min(100000,Number(q.page))):1;
 const href=(s:Filter,p=1,w=window)=>"/admin/rights?"+new URLSearchParams({status:s,page:String(p),window:String(w)});
 const db=await createClient();const {data,error}=await db.rpc("anime_rights_workspace",{p_window:window,p_status:status,p_page:page});
 const w:Data|null=!error&&data?.summary&&Array.isArray(data.rows)?data:null;
 return <main className="commercial settlement"><nav><Link href="/admin/contracts">Contracts</Link> · <Link href="/admin/rights/publication">Episode publication</Link> · <Link href="/admin/rights/artwork">Artwork</Link> / Rights</nav>
 <header><h1>Rights monitoring</h1><p>Episode clearance terms, publication windows and renewal status.</p></header>
 <nav className="settlement-filters" aria-label="Expiry horizon">{[7,30,60,90].map(n=><Link key={n} href={href(status,1,n)} aria-current={n===window?"page":undefined}>{n} days</Link>)}</nav>
 {!w?<p role="alert">Rights records unavailable.</p>:<>
 <section><h2>Current clearance status</h2><p>{w.summary.total} clearance records · Checked {date(w.observed_at)}</p>
 <div className="settlement-balances">{([["Needs attention",w.summary.attention,"attention"],["Expiring within "+window+" days",w.summary.expiring,"expiring"],["Expired",w.summary.expired,"expired"],["Revoked",w.summary.revoked,"revoked"]] as const).map(([label,n,s])=><div key={s}><small>{label}</small><strong>{n.toLocaleString("en-PH")}</strong><Link href={href(s)}>View records</Link></div>)}</div>
 <p>Counts are clearance records, not unique titles or episodes. Attention may include publication problems.</p></section>
 <section><h2>Clearance queue</h2><nav className="settlement-filters" aria-label="Rights status">{(Object.keys(filters) as Filter[]).map(s=><Link key={s} href={href(s)} aria-current={s===status?"page":undefined}>{filters[s]}</Link>)}</nav>
 {!w.rows.length?<p role="status">{w.summary.total===0?"No cleared episode records yet.":"No clearance records match this filter."}</p>:w.rows.slice(0,25).map(r=><article key={r.id}><header><div><h3>{r.title}</h3><small>Season {r.season} · Episode {r.episode} · {r.countries.join(", ")}</small></div><strong>{rights[r.rights_status]}</strong></header>
 <dl className="settlement-details"><dt>Rights start</dt><dd>{date(r.rights_start)}</dd><dt>Rights end (exclusive)</dt><dd>{date(r.rights_end)}</dd><dt>Publication</dt><dd>{publication[r.publication_status]}</dd><dt>Publication end</dt><dd>{date(r.publication_end)}</dd><dt>Renewal</dt><dd>{renewal[r.renewal_status]}</dd><dt>Contract</dt><dd>{r.contract_ref}</dd></dl>
 <p><Link href={"/admin/supply-work?item="+r.item_id+"&version="+r.revision}>View source offer</Link> · <Link href="/admin/contracts">Open contracts and renewals</Link></p></article>)}
 {(page>1||w.rows.length>25)&&<nav className="settlement-filters" aria-label="Clearance pages">{page>1&&<Link href={href(status,page-1)}>Previous</Link>}<span>Page {page}</span>{w.rows.length>25&&page<100000&&<Link href={href(status,page+1)}>Next</Link>}</nav>}
 </section><p>A scheduled successor is not a guarantee of future availability. Rights and publication dates are checked independently.</p></>}
 </main>;
}
