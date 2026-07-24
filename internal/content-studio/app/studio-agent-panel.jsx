"use client";

import { useEffect, useState } from "react";
import { usePathname } from "next/navigation";
import AgentPanel from "./ads/agent-panel";

const STORAGE_KEY = "koala.studioAgent.open";

const GLOBAL_SUGGESTIONS = [
  "Which competitor ads have run longest?",
  "What are our content angles?",
  "Save the top 3 TikToks as ideas",
  "Draft a brief from the best BetterSleep ad"
];

export default function StudioAgentPanel() {
  const pathname = usePathname();
  const [open, setOpenState] = useState(false);

  useEffect(() => {
    try {
      setOpenState(window.localStorage.getItem(STORAGE_KEY) === "true");
    } catch {
      setOpenState(false);
    }
  }, []);

  function setOpen(nextOpen) {
    setOpenState(nextOpen);
    try {
      window.localStorage.setItem(STORAGE_KEY, nextOpen ? "true" : "false");
    } catch {
      // Keep the drawer usable even when localStorage is unavailable.
    }
  }

  if (pathname?.startsWith("/ads")) return null;

  return (
    <div className={`studioAgentShell${open ? " isOpen" : ""}`}>
      <button
        type="button"
        className="studioAgentToggle"
        aria-expanded={open}
        aria-controls="studio-agent-drawer"
        onClick={() => setOpen(!open)}
      >
        {open ? "Close Agent" : "Studio Agent"}
      </button>
      <div
        id="studio-agent-drawer"
        className="studioAgentDrawer"
        aria-hidden={!open}
        inert={open ? undefined : true}
      >
        <AgentPanel
          surface="global"
          title="Studio Agent"
          description="Ask across competitors, media, brand context, ideas, and ad production."
          intro="Ask the studio:"
          placeholder="Ask about competitors, media, ideas, briefs, or renders…"
          suggestions={GLOBAL_SUGGESTIONS}
        />
      </div>
      <style>{studioAgentCss}</style>
    </div>
  );
}

const studioAgentCss = `
.studioAgentShell { position: relative; z-index: 75; }
.studioAgentToggle { position: fixed; right: 18px; bottom: 18px; z-index: 82; min-height: 40px; border: 1px solid rgba(242,242,239,.22); border-radius: 999px; background: var(--ink); color: #f2f2ef; padding: 0 15px; font-size: 13px; font-weight: 760; box-shadow: 0 12px 28px rgba(19,20,23,.2); transition: transform 140ms ease, background 140ms ease; }
.studioAgentToggle:hover { background: #25272d; }
.studioAgentToggle:active { transform: scale(.985); }
.studioAgentDrawer { position: fixed; top: var(--nav-h); right: 0; z-index: 81; width: min(392px, calc(100vw - 18px)); height: calc(100dvh - var(--nav-h)); transform: translateX(calc(100% + 14px)); transition: transform 180ms ease; box-shadow: -18px 0 36px rgba(19,20,23,.18); }
.studioAgentShell.isOpen .studioAgentDrawer { transform: translateX(0); }
.studioAgentDrawer .agentDock { position: static; top: auto; height: 100%; max-height: none; border-top: 0; border-left: 1px solid rgba(19,20,23,.18); }
.studioAgentShell.isOpen .studioAgentToggle { right: min(410px, calc(100vw - 72px)); }

@media (max-width: 720px) {
  .studioAgentDrawer { width: 100vw; }
  .studioAgentShell.isOpen .studioAgentToggle { right: 14px; bottom: 14px; }
  .studioAgentToggle { right: 14px; bottom: 14px; }
}
`;
