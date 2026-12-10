import {CatalogShell} from "../structure";
import {DetailHero} from "./structure";
export default function LoadingTitle(){
 return <CatalogShell>
  <p className="ac-detail-back" role="status">Loading title…</p>
  <DetailHero cover={<div className="ac-cover ac-placeholder" aria-hidden="true"/>}>
   <div className="ac-line short ac-placeholder" aria-hidden="true"/>
   <div className="ac-detail-title-placeholder ac-placeholder" aria-hidden="true"/>
   <div className="ac-line ac-placeholder" aria-hidden="true"/>
   <div className="ac-line ac-placeholder" aria-hidden="true"/>
   <div className="ac-detail-text-placeholder ac-placeholder" aria-hidden="true"/>
  </DetailHero>
  <section className="ac-section"><h2>Seasons and episodes</h2><p className="ac-meta">Loading episode availability…</p></section>
 </CatalogShell>
}
