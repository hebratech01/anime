export type CatalogFilters={q:string;view:"all"|"new"|"upcoming";year:string;season:string;genre:string;sort:"default"|"newest"|"oldest"|"az";page:string};
export function catalogFilters(p:Record<string,unknown>):CatalogFilters{
 const filters:CatalogFilters={q:typeof p.q==="string"?p.q.trim().slice(0,100):"",view:p.view==="new"||p.view==="upcoming"?p.view:"all",
 year:typeof p.year==="string"&&/^\d{4}$/.test(p.year)&&Number(p.year)>=1900&&Number(p.year)<=2200?p.year:"",
 season:typeof p.season==="string"&&["Winter","Spring","Summer","Fall"].includes(p.season)?p.season:"",
 genre:typeof p.genre==="string"?p.genre.slice(0,100):"",sort:p.sort==="newest"||p.sort==="oldest"||p.sort==="az"?p.sort:"default",
 page:typeof p.page==="string"&&/^\d{1,6}$/.test(p.page)?String(Math.max(1,Math.min(100000,Number(p.page)))):"1"};
 // New releases derives the current Tokyo quarter in the database; never freeze a quarter in the URL.
 return filters.view==="new"?{...filters,year:"",season:""}:filters;
}
export function changeCatalogFilters(current:CatalogFilters,patch:Partial<CatalogFilters>):CatalogFilters{
 const next={...current,...patch,page:"1"};
 if(patch.view==="new")return {...next,year:"",season:""};
 if(current.view==="new"&&("year" in patch||"season" in patch))return {...next,view:"all"};
 return next;
}
export function catalogParams(f:CatalogFilters):URLSearchParams{
 const p=new URLSearchParams();
 for(const [k,v] of Object.entries(f.view==="new"?{...f,year:"",season:""}:f))if(v&&!(k==="view"&&v==="all")&&!(k==="sort"&&v==="default")&&!(k==="page"&&v==="1"))p.set(k,v);
 return p;
}
export function catalogHref(f:CatalogFilters){const p=catalogParams(f);return "/shows"+(p.size?"?"+p:"")}
