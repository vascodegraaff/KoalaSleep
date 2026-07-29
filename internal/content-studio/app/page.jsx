"use client";

import { useEffect, useState } from "react";

const TOOLS = [
  {
    href: "/growth",
    title: "Growth Studio",
    description: "Competitor App Store momentum, Meta ad evidence, and short-form references turned into Koala-ready briefs.",
    meta: "research"
  },
  {
    href: "/media",
    title: "Media Library",
    description: "Every competitor creative in one grid — Meta ads, Instagram, and TikTok posts with per-channel metrics.",
    meta: "research"
  },
  {
    href: "/blitz",
    title: "Blitz Mode",
    description: "Tinder-style swipe deck that remixes competitor references into Koala content ideas.",
    meta: "ideation"
  },
  {
    href: "/ads",
    title: "Ad Studio",
    description: "Chat with the Studio Agent to shape personas and scripts, then render UGC ads with your recurring AI cast.",
    meta: "production"
  },
  {
    href: "/library",
    title: "Asset Library",
    description: "Your own app screens, b-roll, personas, and finished renders — grab references for any creative.",
    meta: "production"
  },
  {
    href: "/prompts",
    title: "Prompt Library",
    description: "The saved Superscale expert prompts and skills, searchable by type, category, and creator.",
    meta: "templates"
  },
  {
    href: "/video-inbox",
    title: "Video Inbox",
    description: "Drop video links from your phone and keep them in a permanent swipe file for later content ideas.",
    meta: "capture"
  },
  {
    href: "/flows",
    title: "App Flow Library",
    description: "Study complete competitor and Koala screen maps, navigation paths, onboarding sequences, and UI states.",
    meta: "research"
  },
  {
    href: "/ideas",
    title: "Ideas Board",
    description: "The persistent swipe file: saved references and accepted Blitz cards, dragged lane by lane toward filming.",
    meta: "planning"
  },
  {
    href: "/brand",
    title: "Brand",
    description: "The context spine — identity, angles, tone, and segments that ground every generation in Koala's voice.",
    meta: "context"
  }
];

export default function StudioHome() {
  const [stats, setStats] = useState(null);
  const [recentRenders, setRecentRenders] = useState([]);

  useEffect(() => {
    Promise.allSettled([
      fetch("/api/personas").then(r => r.json()),
      fetch("/api/briefs").then(r => r.json()),
      fetch("/api/renders").then(r => r.json()),
      fetch("/api/competitors").then(r => r.json())
    ]).then(([p, b, r, c]) => {
      const personas = p.status === "fulfilled" ? p.value.personas || [] : [];
      const briefs = b.status === "fulfilled" ? b.value.briefs || [] : [];
      const renders = r.status === "fulfilled" ? r.value.renders || [] : [];
      const competitors = c.status === "fulfilled" ? c.value.competitors || c.value.data || [] : [];
      setStats({
        personas: personas.length,
        briefs: briefs.length,
        renders: renders.length,
        competitors: Array.isArray(competitors) ? competitors.length : 0,
        spend: renders.reduce((sum, render) => sum + (Number(render.costUsd) || 0), 0)
      });
      setRecentRenders(renders.filter(render => render?.file?.url).slice(0, 4));
    });
  }, []);

  return (
    <main className="homeShell">
      <header className="homeHead">
        <h1>
          Everything for growth, <em>in one place</em>
        </h1>
        <p className="homeSub">
          Research what works, plan the content, and produce the ads from any device — backed by Cloudflare.
        </p>
      </header>

      <section className="homeStats" aria-label="Studio at a glance">
        {[
          ["Competitors tracked", stats ? stats.competitors : "–"],
          ["Personas", stats ? stats.personas : "–"],
          ["Briefs", stats ? stats.briefs : "–"],
          ["Ads rendered", stats ? stats.renders : "–"],
          ["Render spend", stats ? `$${stats.spend.toFixed(2)}` : "–"]
        ].map(([label, value]) => (
          <div key={label} className="homeStat">
            <strong>{value}</strong>
            <span>{label}</span>
          </div>
        ))}
      </section>

      <section className="homeGrid" aria-label="Tools">
        {TOOLS.map((tool, index) => (
          <a key={tool.href} className="homeCard" href={tool.href} style={{ animationDelay: `${index * 45}ms` }}>
            <span className="homeCardMeta">{tool.meta}</span>
            <h2>{tool.title}</h2>
            <p>{tool.description}</p>
            <span className="homeCardGo" aria-hidden="true">
              Open →
            </span>
          </a>
        ))}
      </section>

      {recentRenders.length > 0 ? (
        <section className="homeRecent" aria-label="Latest renders">
          <div className="homeRecentHead">
            <h2>Latest renders</h2>
            <a href="/ads">All renders →</a>
          </div>
          <div className="homeRenderRow">
            {recentRenders.map(render => (
              <a key={render.id} className="homeRender" href="/ads">
                <video src={render.file.url} muted playsInline preload="metadata" />
                <span>
                  {render.briefTitle} · {render.durationSeconds}s
                </span>
              </a>
            ))}
          </div>
        </section>
      ) : null}

      <style>{homeCss}</style>
    </main>
  );
}

const homeCss = `
.homeShell { width: min(1060px, calc(100% - 48px)); margin: 0 auto; padding: 52px 0 80px; }
.homeHead { max-width: 640px; display: grid; gap: 10px; margin-bottom: 30px; animation: fadeUp 300ms ease both; }
.homeHead h1 { font-size: clamp(30px, 4.2vw, 42px); line-height: 1.04; }
.homeSub { color: var(--muted); font-size: 15px; line-height: 1.55; }

.homeStats { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 10px; margin-bottom: 34px; }
.homeStat { border: 1px solid var(--line); border-radius: var(--radius); background: var(--surface); padding: 14px 15px; animation: fadeUp 300ms 60ms ease both; }
.homeStat strong { display: block; font-family: var(--font-mono); font-size: 22px; font-weight: 500; letter-spacing: -0.02em; }
.homeStat span { display: block; margin-top: 5px; color: var(--muted); font-size: 12px; }

.homeGrid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px; }
.homeCard { position: relative; display: grid; gap: 8px; align-content: start; min-height: 168px; padding: 18px 18px 16px; border: 1px solid var(--line); border-radius: 14px; background: var(--surface); text-decoration: none; color: inherit; transition: border-color 140ms ease, box-shadow 140ms ease, transform 140ms ease; animation: fadeUp 320ms ease both; }
.homeCard:hover { border-color: var(--ink); box-shadow: var(--shadow); transform: translateY(-2px); }
.homeCardMeta { width: fit-content; font-family: var(--font-mono); font-size: 10.5px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 3px 9px; }
.homeCard h2 { font-size: 18px; font-weight: 640; letter-spacing: -0.015em; }
.homeCard p { color: var(--muted); font-size: 13px; line-height: 1.5; }
.homeCardGo { margin-top: auto; padding-top: 8px; font-size: 12.5px; font-weight: 650; color: var(--accent); opacity: 0; transform: translateX(-4px); transition: opacity 140ms ease, transform 140ms ease; }
.homeCard:hover .homeCardGo { opacity: 1; transform: translateX(0); }

.homeRecent { margin-top: 38px; animation: fadeUp 340ms 120ms ease both; }
.homeRecentHead { display: flex; justify-content: space-between; align-items: baseline; margin-bottom: 12px; }
.homeRecentHead h2 { font-size: 17px; font-weight: 640; letter-spacing: -0.01em; }
.homeRecentHead a { color: var(--accent); font-size: 13px; font-weight: 600; text-decoration: none; }
.homeRenderRow { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 12px; }
.homeRender { display: grid; gap: 7px; text-decoration: none; color: var(--muted); font-size: 12px; }
.homeRender video { width: 100%; aspect-ratio: 9/16; object-fit: cover; border-radius: 12px; border: 1px solid var(--line); background: var(--surface-soft); transition: border-color 140ms ease, box-shadow 140ms ease; }
.homeRender:hover video { border-color: var(--ink); box-shadow: var(--shadow); }

@media (max-width: 940px) {
  .homeStats { grid-template-columns: repeat(2, 1fr); }
  .homeGrid { grid-template-columns: 1fr 1fr; }
  .homeRenderRow { grid-template-columns: repeat(2, 1fr); }
}
@media (max-width: 620px) {
  .homeGrid { grid-template-columns: 1fr; }
}
`;
