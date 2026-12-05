const uuid=(v:string)=>/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(v)?v:null;
export type MediaStatus={state:"legacy"|"held"|"changed"|"attached"|"uploaded"|"awaiting_file";can_upload?:boolean;can_attach?:boolean;can_inspect?:boolean;can_review?:boolean;can_accept?:boolean;bytes?:number|null;path?:string;object_version?:string|null;review_duration?:number|null;review_evidence?:string|null};
export const maxUploadBytes=50*1024*1024;
export function deliveryPath(delivery:string){return uuid(delivery)?"deliveries/"+delivery.toLowerCase()+".mp4":null;}
export function mediaStatus(raw:unknown,delivery:string):MediaStatus|null{
 if(!raw||typeof raw!=="object"||Array.isArray(raw))return null;
 const r=raw as MediaStatus;
 if(r.state==="legacy")return {state:"legacy"};
 if(!["held","changed","attached","uploaded","awaiting_file"].includes(r.state)||r.path!==deliveryPath(delivery)||["can_upload","can_attach","can_inspect","can_review","can_accept"].some(k=>typeof (r as unknown as Record<string,unknown>)[k]!=="boolean"))return null;
 if(r.state==="attached"&&(!Number.isSafeInteger(r.bytes)||Number(r.bytes)<=0||typeof r.object_version!=="string"||!r.object_version||r.object_version.length>200))return null;
 if(r.review_duration!==null&&(!Number.isSafeInteger(r.review_duration)||Number(r.review_duration)<1||Number(r.review_duration)>86400))return null;
 if(r.review_evidence!==null&&(typeof r.review_evidence!=="string"||!r.review_evidence.trim()||r.review_evidence.length>300))return null;
 if(r.state!=="attached"&&(r.can_inspect||r.can_review||r.can_accept)||r.state!=="uploaded"&&r.can_attach||r.state!=="awaiting_file"&&r.can_upload||r.can_review&&!r.can_inspect||r.can_accept&&(!r.can_inspect||!r.review_duration))return null;
 return r;
}
export function mp4Header(bytes:Uint8Array){return bytes.length>=12&&String.fromCharCode(...bytes.slice(4,8))==="ftyp";}
export function uploadFileAllowed(name:string,size:number,type:string){return /\.mp4$/i.test(name)&&Number.isSafeInteger(size)&&size>=12&&size<=maxUploadBytes&&(!type||type==="video/mp4");}
export function mediaPreview(delivery:string,version:string){return "/admin/rights/media/"+delivery+"/stream?"+new URLSearchParams({version});}
export function rangeAllowed(range:string|null){return range===null||/^bytes=(?:\d{1,16}-\d{0,16}|-\d{1,16})$/.test(range);}
export function acceptanceMax(status:MediaStatus|null,quantity:number){return status?.state==="legacy"||status?.can_accept===true?quantity:0;}
