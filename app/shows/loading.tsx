import Link from "next/link";

export default function LoadingShows() {
  return <main className="sr-shell sp-panel" data-dept="anime">
    <header className="sr-top"><h1>Anime catalog</h1><Link className="sr-link" href="/login">Sign in to watch</Link></header>
    <section className="sr-card" aria-label="Published offers">
      <div className="sr-filter">
        <label>Search<input type="search" disabled /></label>
        <button type="button" disabled>Search</button>
      </div>
      <p className="sr-only" role="status">Loading anime catalog…</p>
      <ul className="sr-list" aria-hidden="true">
        {Array.from({length: 3}, (_, index) => <li className="sr-list-item" key={index}>
          <div className="w-full max-w-sm motion-safe:animate-pulse">
            <span className="block h-[1em] w-[72%] rounded bg-[var(--sr-soft)]" />
            <span className="mt-[5px] block h-3 w-[46%] rounded bg-[var(--sr-soft)]" />
          </div>
        </li>)}
      </ul>
    </section>
  </main>;
}
