import type { ReactNode } from "react";
import { ReportLink } from "./navigation";
import "./reports.css";

export function reportHref(path:string, state:Record<string,string>, changes:Record<string,string>) {
  const params=new URLSearchParams();
  for(const [key,value] of Object.entries({...state,...changes})) if(value) params.set(key,value);
  return path+"?"+params.toString();
}

export function ReportHeader({ title, scope, children }: {title:string;scope:string;children:ReactNode}) {
  return <header className="film-heading"><div><h1>{title}</h1><p>{scope}</p></div><nav aria-label="Report questions" className="film-questions">{children}</nav></header>;
}

export type Axis = {id:string;label:string;href?:string};
function Heading({axis}:{axis:Axis}) {
  return axis.href?<ReportLink href={axis.href}>{axis.label}</ReportLink>:axis.label;
}
export function Matrix({ caption, rows, columns, value, pivot, rowName, columnName }: {
  caption:string;rows:Axis[];columns:Axis[];value:(row:string,column:string)=>string; pivot:boolean;rowName:string;columnName:string;
}) {
  const horizontal=pivot?rows:columns, vertical=pivot?columns:rows;
  const read=(group:Axis,item:Axis)=>pivot?value(item.id,group.id):value(group.id,item.id);
  return <>
    <section className="film-sequence" aria-label={caption}>
      {vertical.map(group=><article key={group.id}>
        <h3><Heading axis={group}/></h3>
        {horizontal.length===1 ? <p className="film-single"><span>{horizontal[0].label}</span><strong>{read(group,horizontal[0])}</strong></p> :
        <details open={vertical.length===1 || undefined}>
          <summary>{`Compare ${horizontal.length} ${(pivot?rowName:columnName).toLowerCase()} groups`}</summary>
          <dl>{horizontal.map(item=><div key={item.id}>
            <dt><Heading axis={item}/></dt>
            <dd>{read(group,item)}</dd>
          </div>)}</dl>
        </details>}
      </article>)}
    </section>
    <details className="film-sheet"><summary>Open comparison table</summary>
    <div className="film-table" role="region" aria-label={caption} tabIndex={0}><table>
    <caption>{caption}</caption><thead><tr><th scope="col">{pivot?columnName:rowName}</th>{horizontal.map(x=><th scope="col" key={x.id}><Heading axis={x}/></th>)}</tr></thead>
    <tbody>{vertical.map(y=><tr key={y.id}><th scope="row"><Heading axis={y}/></th>{horizontal.map(x=><td key={x.id}>{pivot?value(x.id,y.id):value(y.id,x.id)}</td>)}</tr>)}</tbody>
  </table></div></details></>;
}
export function formatPeriod(date:string, level:string) {
  const month=Number(date.slice(5,7));
  if(level==="year")return date.slice(0,4);
  if(level==="quarter")return "Q"+Math.ceil(month/3)+" "+date.slice(0,4);
  return new Intl.DateTimeFormat("en",{month:"short",year:"numeric",timeZone:"UTC"}).format(new Date(date+"T00:00:00Z"));
}
