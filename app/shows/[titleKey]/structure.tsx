import type {ReactNode} from "react";
export function DetailHero({cover,children}:{cover:ReactNode;children:ReactNode}){
 return <section className="ac-detail-hero">{cover}<div className="ac-detail-info">{children}</div></section>
}
