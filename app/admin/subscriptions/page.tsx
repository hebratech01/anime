import { requireAdmin } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";

type Period = { period_start: string; new_accounts: number; terminated_accounts: number; closing_accounts: number | null };
const measures = { new_accounts: "First paid subscriptions", terminated_accounts: "Accounts terminated early", closing_accounts: "Active at period end" } as const;
type Measure = keyof typeof measures;

export default async function Subscriptions({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  await requireAdmin();
  const query = await searchParams;
  const now = Number(new Intl.DateTimeFormat("en", { timeZone: "Asia/Manila", year: "numeric" }).format(new Date()));
  const year = Number(query.year) >= 2000 && Number(query.year) <= now && Number.isInteger(Number(query.year)) ? Number(query.year) : now;
  const level = ["year", "quarter", "month"].includes(query.level ?? "") ? query.level! : "month";
  const metric = Object.hasOwn(measures, query.measure ?? "") ? query.measure as Measure : undefined;
  const keys = metric ? [metric] : Object.keys(measures) as Measure[];
  const pivot = query.layout === "columns";
  const response = await createAdminClient()?.rpc("anime_subscription_activity", { p_year: year, p_level: level });
  const rows: Period[] = response?.data ?? [];
  const label = (p: Period) => level === "year" ? year : level === "quarter" ? "Q" + Math.ceil(Number(p.period_start.slice(5,7))/3) : p.period_start.slice(0,7);
  return <main className="an-console"><h1>Subscription activity</h1>
    <p>Explore recorded ₱200 prepaid access periods by Manila calendar date.</p>
    <form className="sr-filter">
      <label>Year<input type="number" name="year" min="2000" max={now} defaultValue={year}/></label>
      <label>Group by<select name="level" defaultValue={level}><option value="year">Year</option><option value="quarter">Quarter</option><option value="month">Month</option></select></label>
      <label>Measure<select name="measure" defaultValue={metric ?? ""}><option value="">All measures</option>{Object.entries(measures).map(([key,name]) => <option key={key} value={key}>{name}</option>)}</select></label>
      <label>Periods in<select name="layout" defaultValue={pivot ? "columns" : "rows"}><option value="rows">Rows</option><option value="columns">Columns</option></select></label>
      <button type="submit">Update report</button>
    </form>
    {!response || response.error ? <p role="status">Subscription activity is unavailable.</p> : !rows.length ? <p role="status">No verified paid periods have been recorded.</p> :
    <div style={{overflowX:"auto"}}><table><caption>Recorded subscription activity · {year}</caption>
      <thead><tr><th scope="col">{pivot ? "Measure" : "Period"}</th>{pivot ? rows.map(p => <th scope="col" key={p.period_start}>{label(p)}</th>) : keys.map(k => <th scope="col" key={k}>{measures[k]}</th>)}</tr></thead>
      <tbody>{pivot ? keys.map(k => <tr key={k}><th scope="row">{measures[k]}</th>{rows.map(p => <td key={p.period_start}>{p[k] ?? "Period open"}</td>)}</tr>) : rows.map(p => <tr key={p.period_start}><th scope="row">{label(p)}</th>{keys.map(k => <td key={k}>{p[k] ?? "Period open"}</td>)}</tr>)}</tbody>
    </table></div>}
    <p>Each account counts once at its first verified start. Early terminations count distinct accounts within the selected period. Closing balances use the instant before the next period begins.</p>
  </main>;
}
