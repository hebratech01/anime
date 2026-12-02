import Link from "next/link";
import { requireAdmin } from "@/lib/auth/authorization";

const sections = [
  ["Catalog","Schedule approved episodes, check streaming windows and withdraw releases.","/admin/catalog"],
  ["Accounts","Find subscribers and production partners, manage access, and recover accounts.","/admin/accounts"],
  ["Suppliers","Review applications, open conversations, and manage supply submissions.","/admin/relations"],
  ["Reports","Explore episode viewing and prepaid subscription activity.","/admin/reports"],
] as const;

export default async function AdminHome() {
  await requireAdmin();
  return <main className="an-console"><header className="an-console-intro an-home-intro">
    <div><h1>Control room</h1><p>Anime department administration</p></div>
  </header>
  <div className="an-task-grid">{sections.map(([title,description,href]) =>
    <Link href={href} key={href}><h2>{title}<span aria-hidden="true">↗</span></h2><p>{description}</p></Link>
  )}</div></main>;
}
