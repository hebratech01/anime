import {CatalogShell,CatalogGrid} from "./structure";
export default function LoadingShows(){
 return <CatalogShell>
  <div className="ac-search" aria-hidden="true"><div className="ac-search-row"><input placeholder="Search anime…" disabled/></div><div className="ac-tabs"><span>All anime</span><span>New releases</span><span>Coming soon</span></div><div className="ac-filter-grid">{["Genre","Year","Season","Sort"].map(t=><div key={t} className="ac-filter-placeholder"><span>{t}</span><div className="ac-placeholder"/></div>)}</div><div className="ac-filter-feedback"/></div>
  <p className="ac-context" role="status">Loading catalog…</p>
  <section className="ac-section" aria-hidden="true"><div className="ac-heading-placeholder ac-placeholder"/><CatalogGrid>{Array.from({length:5},(_,i)=><div className="ac-title" key={i}><div className="ac-cover ac-placeholder"/><div className="ac-body"><div className="ac-placeholder ac-line"/><div className="ac-placeholder ac-line short"/></div></div>)}</CatalogGrid></section>
 </CatalogShell>
}
