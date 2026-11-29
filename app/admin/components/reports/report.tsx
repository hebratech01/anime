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
  return <div className="film-table" role="region" aria-label={caption} tabIndex={0}><table>
    <caption>{caption}</caption><thead><tr><th scope="col">{pivot?columnName:rowName}</th>{horizontal.map(x=><th scope="col" key={x.id}><Heading axis={x}/></th>)}</tr></thead>
    <tbody>{vertical.map(y=><tr key={y.id}><th scope="row"><Heading axis={y}/></th>{horizontal.map(x=><td key={x.id}>{pivot?value(x.id,y.id):value(y.id,x.id)}</td>)}</tr>)}</tbody>
  </table></div>;
}
export function formatPeriod(date:string, level:string) {
  const month=Number(date.slice(5,7));
  if(level==="year")return date.slice(0,4);
  if(level==="quarter")return "Q"+Math.ceil(month/3)+" "+date.slice(0,4);
  return new Intl.DateTimeFormat("en",{month:"short",year:"numeric",timeZone:"UTC"}).format(new Date(date+"T00:00:00Z"));
}
