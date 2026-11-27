"use client";

export default function Player({ authorization }: { authorization: string }) {
  const source = "/watch/stream/" + authorization;
  return <video src={source} controls preload="metadata" style={{maxWidth:"100%"}} onPlaying={() => { void fetch(source,{method:"POST"}).catch(() => {}); }}/>;
}
