import {CatalogShell,CatalogGrid} from "./structure";
export default function LoadingShows(){
 return <CatalogShell>
  <div className="ac-search"><label htmlFor="loading-anime-search">Search anime</label><div className="ac-search-row"><input id="loading-anime-search" placeholder="Search by title…" disabled/><button disabled>Clear</button></div></div>
  <div className="ac-tabs" aria-hidden="true"><span>All anime</span><span>New releases</span><span>Coming soon</span></div>
  <p className="ac-context" role="status">Loading catalog…</p>
  <section className="ac-section" aria-hidden="true"><div className="ac-heading-placeholder ac-placeholder"/><CatalogGrid>{Array.from({length:4},(_,i)=><div className="ac-title" key={i}><div className="ac-cover ac-placeholder"/><div className="ac-body"><div className="ac-placeholder ac-line"/><div className="ac-placeholder ac-line short"/><div className="ac-placeholder ac-line short"/><div className="ac-placeholder ac-line short"/><div className="ac-placeholder ac-line short"/></div></div>)}</CatalogGrid></section>
 </CatalogShell>
}
