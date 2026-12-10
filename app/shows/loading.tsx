import {CatalogShell,CatalogGrid} from "./structure";
export default function LoadingShows(){
 return <CatalogShell>
  <div className="ac-search" aria-hidden="true"><div className="ac-search-row"><svg className="ac-search-icon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 4 4"/></svg><input placeholder="Search anime…" disabled/></div><div className="ac-tabs"><span>All anime</span><span>New releases</span><span>Coming soon</span></div><div className="ac-filter-grid">{["Genre","Release year","Broadcast season","Sort"].map(t=><div key={t} className="ac-filter-placeholder"><span>{t}</span><div className="ac-placeholder"/></div>)}</div></div>
  <p className="ac-context" role="status">Loading catalog…</p>
  <section className="ac-section" aria-hidden="true"><div className="ac-heading-placeholder ac-placeholder"/><CatalogGrid>{Array.from({length:5},(_,i)=><div className="ac-title" key={i}><div className="ac-cover ac-placeholder"/><div className="ac-body"><div className="ac-placeholder ac-line"/><div className="ac-placeholder ac-line short"/></div></div>)}</CatalogGrid></section>
 </CatalogShell>
}
