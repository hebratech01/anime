"use client";
export default function ReportError({retry,reset}:{retry?:()=>void;reset?:()=>void}) {
  return <section className="film-report-error" role="alert"><h2>Report unavailable</h2><p>The department data could not be loaded.</p><button onClick={()=>{const recover=retry??reset;if(recover) recover(); else window.location.reload();}}>Try again</button></section>;
}
