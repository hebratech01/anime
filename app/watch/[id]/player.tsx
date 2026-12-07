"use client";

import {useCallback,useEffect,useRef,useState} from "react";

type State="playing"|"paused"|"ended";

export default function Player({authorization,resume}:{authorization:string;resume:number}) {
  const [rate,setRate]=useState(1);
  const [notice,setNotice]=useState("");
  const [saved,setSaved]=useState(false);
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
    }).then(r=>{if(!r.ok)throw Error();setSaved(true);setNotice("");}).catch(()=>{setSaved(false);setNotice("Progress could not be confirmed. Playback may continue; try pausing to save again.");});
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
  function seek(delta:number){const v=video.current;if(v&&Number.isFinite(v.duration))v.currentTime=Math.min(v.duration,Math.max(0,v.currentTime+delta));}
  const stamp=(n:number)=>`${Math.floor(n/60)}:${String(Math.floor(n%60)).padStart(2,"0")}`;
  return <section aria-label="Episode player">{resume>0&&<p>Resume from {stamp(resume)} <button type="button" onClick={()=>{if(video.current)video.current.currentTime=0;}}>Start over</button></p>}<video ref={video} src={source} onLoadedMetadata={e=>{
    const v=e.currentTarget;if(resume>0&&resume<v.duration)v.currentTime=resume;
    v.playbackRate=rate;
  }} controls playsInline preload="metadata" style={{maxWidth:"100%"}}
    onPlaying={()=>sample("playing")}
    onPause={e=>sample(e.currentTarget.ended?"ended":"paused")}
    onSeeked={e=>{const v=e.currentTarget;if(started.current)sample(v.ended?"ended":v.paused?"paused":"playing");}}
    onEnded={()=>sample("ended")}
    onError={()=>setNotice("Video could not load. Reload this episode to request fresh playback access.")}/><div className="sr-actions"><button type="button" onClick={()=>seek(-10)}>−10 sec</button><button type="button" onClick={()=>seek(10)}>+10 sec</button><label>Speed <select value={rate} onChange={e=>{const n=Number(e.target.value);setRate(n);if(video.current)video.current.playbackRate=n;}}>{[0.75,1,1.25,1.5,2].map(n=><option key={n} value={n}>{n}×</option>)}</select></label></div>{notice?<p role="status">{notice}</p>:saved?<p role="status">Watch progress saved.</p>:null}</section>;
}
