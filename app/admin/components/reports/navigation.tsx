"use client";
import Link, { useLinkStatus } from "next/link";
import { useRouter } from "next/navigation";
import { useTransition, type ReactNode } from "react";

function LinkProgress() {
  const { pending } = useLinkStatus();
  return pending ? <span role="status"> · Loading…</span> : null;
}

export function ReportLink({ href, children, active }: { href:string; children:ReactNode; active?:boolean }) {
  return <Link href={href} scroll={false} aria-current={active ? "true" : undefined}>{children}<LinkProgress/></Link>;
}

export function ReportForm({ action, children }: {action:string; children:ReactNode}) {
  const router = useRouter();
  const [pending,start] = useTransition();
  return <form className="film-filters" action={action} method="get" aria-busy={pending} onSubmit={event=>{
    event.preventDefault();
    const search = new URLSearchParams();
    for (const [key,value] of new FormData(event.currentTarget)) if(typeof value==="string" && value) search.set(key,value);
    start(()=>router.push(action+"?"+search.toString(),{scroll:false}));
  }}>{children}<button disabled={pending}>{pending?"Updating…":"Apply filters"}</button><span className="film-live" role="status">{pending?"Updating report":""}</span></form>;
}
