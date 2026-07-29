"use client";

import { usePathname } from "next/navigation";

const LINKS = [
  { href: "/", label: "Overview" },
  { href: "/growth", label: "Competitors" },
  { href: "/media", label: "Media" },
  { href: "/blitz", label: "Blitz" },
  { href: "/video-inbox", label: "Video Inbox" },
  { href: "/flows", label: "App Flows" },
  { href: "/ideas", label: "Ideas" },
  { href: "/ads", label: "Ads" },
  { href: "/library", label: "Library" },
  { href: "/prompts", label: "Prompts" },
  { href: "/brand", label: "Brand" }
];

export default function StudioNav() {
  const pathname = usePathname() || "/";

  return (
    <nav className="studioNav" aria-label="Koala Studio">
      <a className="studioBrand" href="/">
        <span className="studioMark" aria-hidden="true">K</span>
        Koala Studio
      </a>
      <div className="studioLinks">
        {LINKS.map(link => {
          const active =
            link.href === "/" ? pathname === "/" : pathname.startsWith(link.href.replace(/\/$/, ""));
          return (
            <a key={link.href} href={link.href} className={`studioLink${active ? " active" : ""}`}>
              {link.label}
            </a>
          );
        })}
      </div>
    </nav>
  );
}
