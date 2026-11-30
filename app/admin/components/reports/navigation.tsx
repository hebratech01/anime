"use client";
import Link, {useLinkStatus} from "next/link";
import {useRouter,useSearchParams} from "next/navigation";
import {createContext,useContext,useEffect,useId,useRef,useState,useTransition,type ReactNode} from "react";

const ReportPending=createContext({pending:false,navigate:(_url:string)=>{}});
export function ReportSession({children}:{children:ReactNode}) {
  const router=useRouter();
  const [pending,start]=useTransition();
  return <ReportPending.Provider value={{pending,navigate:url=>start(()=>router.replace(url,{scroll:false}))}}>{children}</ReportPending.Provider>;
}
export function ResultStatus() {
  const {pending}=useContext(ReportPending);
  return <p aria-live="polite" role="status" className="report-updating">{pending?"Updating results. Previous results are shown.":""}</p>;
}
function LinkProgress() {
  const {pending}=useLinkStatus();
  return pending?<span role="status"> · Updating results…</span>:null;
}
export function ReportLink({href,children,active}:{href:string;children:ReactNode;active?:boolean}) {
  return <Link href={href} scroll={false} aria-current={active?"true":undefined}>{children}<LinkProgress/></Link>;
}
export function ReportForm({action,children}:{action:string;children:ReactNode}) {
  const {navigate,pending}=useContext(ReportPending);
  const [error,setError]=useState("");
  const formRef=useRef<HTMLFormElement>(null);
  const timer=useRef<ReturnType<typeof setTimeout>|null>(null);
  const back=useRef(false);
  const message=useId();
  const search=useSearchParams().toString();
  useEffect(()=>{
    const restore=()=>{back.current=true;};
    window.addEventListener("popstate",restore);
    return ()=>{window.removeEventListener("popstate",restore);if(timer.current)clearTimeout(timer.current);};
  },[]);
  useEffect(()=>{
    if(back.current){formRef.current?.reset();setError("");back.current=false;}
  },[search]);
  function submit(form:HTMLFormElement) {
    if(timer.current)clearTimeout(timer.current);
    const values=new URLSearchParams();
    for(const [key,value] of new FormData(form))if(typeof value==="string"&&value)values.set(key,value);
    const reversed=values.has("from")&&values.has("to")&&values.get("from")!>values.get("to")!;
    if(!form.checkValidity()||reversed) {
      setError(reversed?"Choose an end date on or after the start date.":"Enter a valid value within the displayed range.");
      return;
    }
    setError("");
    if(values.toString()!==search)navigate(action+"?"+values.toString());
  }
  return <form ref={formRef} className="film-filters" action={action} method="get" aria-busy={pending} aria-describedby={error?message:undefined}
    onSubmit={e=>{e.preventDefault();submit(e.currentTarget);}}
    onChange={e=>{const form=e.currentTarget, input=e.target;if(timer.current)clearTimeout(timer.current);
      if(input instanceof HTMLSelectElement)submit(form);else timer.current=setTimeout(()=>submit(form),300);
    }}>{children}{error&&<p role="alert" id={message}>{error}</p>}<noscript><button>Update report</button></noscript></form>;
}
