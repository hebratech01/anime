import SwitchAccountLink from "@/app/components/switch-account-link";
import SectionLinks, { AnalyticsTabs, SupplierTabs } from "@/app/admin/components/section-links";
import { requireAdmin } from "@/lib/auth/authorization";
import { signOut } from "@/app/actions/auth";
export default async function AnimeLayout({children}:{children:React.ReactNode}) {
 const user=await requireAdmin();
 const username=user.email?.split("@")[0]??"Staff";
 return <div className="an-app"><a className="workspace-skip" href="#workspace-main">Skip to workspace</a>
   <header className="an-app-top"><strong>LOXADA <span>/ ANIME</span></strong>
     <div className="an-user"><div><b title={user.email}>{username}</b><small>Department Admin</small></div><SwitchAccountLink/><form action={signOut}><button type="submit">Log out</button></form></div>
   </header>
   <nav className="an-app-nav an-studio-nav" aria-label="Anime navigation"><SectionLinks homeLabel="Control room"/></nav>
   <section className="an-app-children" id="workspace-main" tabIndex={-1}><SupplierTabs/><AnalyticsTabs/>{children}</section>
 </div>;
}
