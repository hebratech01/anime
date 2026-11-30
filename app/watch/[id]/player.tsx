"use client";

export default function Player({ authorization, resume }: { authorization: string; resume:number }) {
  const source = "/watch/stream/" + authorization;
  return <video src={source} onLoadedMetadata={e=>{const v=e.currentTarget;if(resume>0&&resume<v.duration)v.currentTime=resume;}} controls preload="metadata" style={{maxWidth:"100%"}} onPlaying={() => { void fetch(source,{method:"POST"}).catch(() => {}); }}/>;
}
