import type { ReactNode } from "react";

export default function AuthCard({ children }: { children: ReactNode }) {
  return <main className="an-entry">
    <header className="an-entry-head"><b>LOXADA <span>/ ANIME</span></b></header>
    <div className="an-entry-stage">
      <div className="an-entry-art" aria-hidden="true" />
      <section className="an-entry-panel">{children}</section>
    </div>
  </main>;
}
