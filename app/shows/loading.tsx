import {CatalogShell,CatalogGrid} from "./structure";
export default function LoadingShows(){
 return <CatalogShell>
  <div className="ac-search" aria-hidden="true"><div className="ac-discovery-toolbar"><div className="ac-search-row"><svg className="ac-search-icon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 4 4"/></svg><input placeholder="Search anime…" disabled/></div><button className="ac-filter-toggle" disabled>Filters <span>▾</span></button></div><div className="ac-tabs"><span>All anime</span><span>New releases</span><span>Coming soon</span></div></div>
  <p className="ac-context" role="status">Loading catalog…</p>
  <section className="ac-section ac-results" aria-hidden="true"><CatalogGrid>{Array.from({length:6},(_,i)=><div className="ac-title" key={i}><div className="ac-cover ac-placeholder"/><div className="ac-body"><div className="ac-placeholder ac-line"/><div className="ac-placeholder ac-line short"/></div></div>)}</CatalogGrid></section>
 </CatalogShell>
}
