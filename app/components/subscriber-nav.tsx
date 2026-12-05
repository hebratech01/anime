import WorkspaceSwitch from "./workspace-switch";
import Link from "next/link";
import { signOut } from "@/app/actions/auth";
import SubmitButton from "@/app/components/feedback/submit-button";

export default function SubscriberNav({current}:{current:"watch"|"plan"}) {
  return <nav className="anime-customer-nav" aria-label="Subscriber navigation">
    <Link href="/portal" aria-current={current==="watch"?"page":undefined}>Watch</Link>
    <Link href="/portal/plan" aria-current={current==="plan"?"page":undefined}>My plan</Link>
    
    <details><summary>Account</summary><WorkspaceSwitch from="customer"/><form action={signOut}><SubmitButton pendingLabel="Signing out…">Sign out</SubmitButton></form></details>
  </nav>;
}
