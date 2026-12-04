"use client";

import {useCallback,useEffect,useRef} from "react";

type State="playing"|"paused"|"ended";

export default function Player({authorization,resume}:{authorization:string;resume:number}) {
  const video=useRef<HTMLVideoElement>(null);
  const sequence=useRef(0);
  const started=useRef(false);
  const source="/watch/stream/"+authorization;
  const sample=useCallback((state:State)=>{
    const v=video.current;
    if(!v||!Number.isFinite(v.currentTime)||(!started.current&&state!=="playing"))return;
    if(state==="playing"){
      if(v.paused||v.seeking||v.readyState<2)return;
      started.current=true;
    }
    void fetch(source,{
      method:"POST",headers:{"Content-Type":"application/json"},keepalive:true,
      body:JSON.stringify({sequence:++sequence.current,position:Math.floor(v.currentTime),state})
    }).catch(()=>{});
  },[source]);
  useEffect(()=>{
    const interval=window.setInterval(()=>sample("playing"),15000);
    const checkpoint=()=>{
      const v=video.current;
      if(v&&started.current&&!v.seeking)sample(v.ended?"ended":"paused");
    };
    const onVisibility=()=>{if(document.visibilityState==="hidden")checkpoint();};
    window.addEventListener("pagehide",checkpoint);
    document.addEventListener("visibilitychange",onVisibility);
    return ()=>{
      window.clearInterval(interval);
      window.removeEventListener("pagehide",checkpoint);
      document.removeEventListener("visibilitychange",onVisibility);
    };
  },[sample]);
  return <video ref={video} src={source} onLoadedMetadata={e=>{
    const v=e.currentTarget;if(resume>0&&resume<v.duration)v.currentTime=resume;
  }} controls preload="metadata" style={{maxWidth:"100%"}}
    onPlaying={()=>sample("playing")}
    onPause={e=>sample(e.currentTarget.ended?"ended":"paused")}
    onSeeked={e=>{const v=e.currentTarget;if(started.current)sample(v.ended?"ended":v.paused?"paused":"playing");}}
    onEnded={()=>sample("ended")}/>;
}
