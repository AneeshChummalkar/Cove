import type { Metadata } from "next";
import { NewNav, NewFooter, ThemePanel } from "./components/CoveRebuild";
import "./globals.css";
import "./rebuild.css";
export const metadata: Metadata = {
  title: {
    default: "Cove SI — Your own kind of intelligence",
    template: "%s · Cove",
  },
  description:
    "A quieter way to get things done. Explore Cove, a local-first desktop AI assistant for Mac.",
};
export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" data-theme="dark" suppressHydrationWarning>
      <body>
        <script dangerouslySetInnerHTML={{__html: "try{var m=localStorage.getItem('cove-site-theme')||'dark';document.documentElement.dataset.theme=m==='system'?(matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'):m}catch(e){}"}} />
        <a className="skip-link" href="#main">
          Skip to content
        </a>
        <NewNav />
        <main id="main">{children}</main>
        <NewFooter />
        <ThemePanel />
      </body>
    </html>
  );
}
