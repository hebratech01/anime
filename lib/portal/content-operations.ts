// Pure input validation for the existing editorial and approved-brief RPCs.
export function uuid(raw:unknown):string|null {
 return typeof raw==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(raw)?raw:null;
}
export function manilaDate(raw:unknown):string|null {
 if(typeof raw!=="string"||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(raw))return null;
 const d=new Date(raw+"+08:00");
 return Number.isFinite(d.getTime())&&new Date(d.getTime()+8*3600000).toISOString().slice(0,16)===raw?raw+"+08:00":null;
}
export function releaseWindow(from:unknown,until:unknown):{from:string|null;until:string|null}|null {
 const a=from===""?null:manilaDate(from), b=until===""?null:manilaDate(until);
 if((from!==""&&!a)||(until!==""&&!b)||(a&&b&&Date.parse(a)>=Date.parse(b)))return null;
 return {from:a,until:b};
}
export const reasons=["rights","media","service","replaced"] as const;
export function withdrawalReason(raw:unknown){return typeof raw==="string"&&reasons.some(x=>x===raw)?raw:null;}
export function pageNumber(raw:unknown){return typeof raw==="string"&&/^\d{1,6}$/.test(raw)?Math.max(1,Math.min(100000,Number(raw))):1;}
