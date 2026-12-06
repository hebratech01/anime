import {createClient} from "@/lib/supabase/server";
import "./school-samples.css";
import AnimeArtwork from "./anime-artwork";
import type { Presentation } from "@/lib/portal/artwork";
type Sample={id:string;title:string;summary:string;slug:string;kind:string;content:unknown;presentation?:Presentation|null};
export default async function SchoolSamples({search}:{search:string}){
 const db=await createClient();
 const {data,error}=await db.rpc("school_customer_samples",{p_query:search});
 if(error||!Array.isArray(data)||!data.length)return null;
 const rows=data as Sample[];
 return <section className="sr-card school-samples" aria-label="School demo previews"><header><p className="school-tag">School demonstration · Free preview</p><h2>Animated concept preview</h2><p>Original teaser artwork, separate from subscription playback. Not a commercial release.</p></header>
 {rows.map(s=><article key={s.id}><h3>{s.title}</h3>
 <AnimeArtwork asset={s.presentation?.thumbnail ?? s.presentation?.poster}/>
 {s.presentation?.genre&&<small>{s.presentation.genre}</small>}<p>{s.presentation?.synopsis ?? s.summary}</p><Preview sample={s}/></article>)}</section>;
}
function Preview({sample}:{sample:Sample}){
 const c=sample.content as {scene?:string;caption?:string}|null;
 if(sample.kind!=="animation"||c?.scene!=="glass-ferry")return <p>Preview unavailable.</p>;
 return <details className="school-reader"><summary>Open animated teaser</summary><figure><svg className="school-scene" viewBox="0 0 640 360" role="img" aria-label="Illustrated ferry crossing a blue harbor at sunset">
 <defs><linearGradient id="ferry-sky" x2="0" y2="1"><stop stopColor="#211c4e"/><stop offset="1" stopColor="#dca28e"/></linearGradient></defs>
 <rect width="640" height="360" fill="url(#ferry-sky)"/><circle cx="470" cy="114" r="55" fill="#ffe1b4"/><path d="M0 190L120 122 240 176 360 145 480 186 640 110V225H0Z" fill="#4e557b"/><rect y="208" width="640" height="152" fill="#17374b"/><path d="M0 240H640M30 278H610M70 314H580" stroke="#79b9ce" strokeOpacity=".45" strokeWidth="3"/><path d="M408 230H532M423 248H517M445 265H495" stroke="#f7cf92" strokeWidth="5" strokeLinecap="round"/>
 <g className="school-ferry"><path d="M0 240H146L126 266H19Z" fill="#dce7eb"/><rect x="36" y="205" width="76" height="35" rx="4" fill="#b9d5d8"/><rect x="48" y="214" width="15" height="12" fill="#233750"/><rect x="75" y="214" width="15" height="12" fill="#233750"/><path d="M80 205V187H92V205" stroke="#dce7eb" strokeWidth="3"/><path d="M-42 270H26M-64 279H-5" stroke="#d7f2ee" strokeOpacity=".55" strokeWidth="3"/></g>
 <text x="24" y="38" fill="#fff" fontSize="18" fontFamily="sans-serif" letterSpacing="4">GLASS FERRY</text></svg><figcaption>{c.caption}</figcaption></figure></details>;
}
