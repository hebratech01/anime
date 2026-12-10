// Only allow a local episode route as a post-login destination.
export function episodeReturn(value:unknown):string|null{
 return typeof value==="string"&&/^\/watch\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value)?value:null;
}
export function episodeLogin(next:unknown,error?:string):string{
 const p=new URLSearchParams();
 const safe=episodeReturn(next);
 if(safe)p.set("next",safe);
 if(error)p.set("error",error);
 return "/login"+(p.size?"?"+p:"");
}
