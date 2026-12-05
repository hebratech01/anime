import {LocalPortalChrome} from "@/app/components/portal-chrome";
import WorkspaceSwitch from "./workspace-switch";
import Link from "@/app/components/workspace-link";
import {PlayCircle,CalendarDays,UserRound} from "lucide-react";
import { signOut } from "@/app/actions/auth";
import SubmitButton from "@/app/components/feedback/submit-button";

export default function SubscriberNav({current}:{current:"watch"|"plan"}) {
  return <LocalPortalChrome><nav className="anime-customer-nav" aria-label="Subscriber navigation">
    <Link href="/portal" aria-current={current==="watch"?"page":undefined}><PlayCircle size={20} aria-hidden="true"/><span>Watch</span></Link>
    <Link href="/portal/plan" aria-current={current==="plan"?"page":undefined}><CalendarDays size={20} aria-hidden="true"/><span>My plan</span></Link>
    
    <details><summary><UserRound size={20} aria-hidden="true"/><span>Account</span></summary><div className="viewer-account-menu"><WorkspaceSwitch from="customer"/><form action={signOut}><SubmitButton pendingLabel="Signing out…">Sign out</SubmitButton></form></div></details>
  </nav></LocalPortalChrome>;
}
