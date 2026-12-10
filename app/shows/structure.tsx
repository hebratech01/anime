import Link from "next/link";
import type {ReactNode} from "react";
import "./catalog.css";

export function CatalogShell({children}:{children:ReactNode}){
 return <main className="sr-shell sp-panel ac-catalog" data-dept="anime">
  <header className="sr-top"><h1><Link href="/shows" className="ac-brand">Loxada <span>Anime</span></Link></h1>
  <div className="ac-entry-links"><Link className="sr-link" href="/login">Sign in</Link><Link className="ac-primary" href="/register">Create account</Link></div></header>
  {children}
 </main>;
}
export function CatalogGrid({children}:{children:ReactNode}){return <div className="ac-grid">{children}</div>}
