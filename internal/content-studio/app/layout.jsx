import "./globals.css";
import StudioAgentPanel from "./studio-agent-panel";
import StudioNav from "./studio-nav";

export const metadata = {
  title: "Koala Studio",
  description: "Internal growth workspace: research, briefs, and AI UGC ad production."
};

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="anonymous" />
        <link
          rel="stylesheet"
          href="https://fonts.googleapis.com/css2?family=Instrument+Sans:ital,wght@0,400..700;1,400..700&family=Instrument+Serif:ital@0;1&family=Geist+Mono:wght@400;500;600&display=swap"
        />
      </head>
      <body>
        <StudioNav />
        <StudioAgentPanel />
        {children}
      </body>
    </html>
  );
}
