import type { Metadata } from "next";
import Link from "next/link";
import { ThemeToggle } from "./components/ThemeToggle";
import "./globals.css";

export const metadata: Metadata = {
  title: { default: "Cove — AI that works where you work", template: "%s — Cove" },
  description: "A local-first desktop AI for everyday work, with clear permissions and optional cloud intelligence.",
};

const navItems = [
  { href: "/features", label: "Features" },
  { href: "/pricing", label: "Pricing" },
  { href: "/security", label: "Privacy & Security" },
  { href: "/developers", label: "API & Usage" },
];

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en">
      <body>
        <header className="site-header">
          <Link href="/" className="brand" aria-label="Cove home">
            Cove
          </Link>
          <nav className="nav" aria-label="Primary navigation">
            {navItems.map((item) => (
              <Link href={item.href} key={item.href}>
                {item.label}
              </Link>
            ))}
            <ThemeToggle />
            <Link href="/download" className="nav-download">
              Join early access
            </Link>
            <Link href="/signin" className="nav-sign-in">
              Account
            </Link>
          </nav>
        </header>
        <main>{children}</main>
        <footer className="footer"><div className="shell footer-grid"><div><Link href="/" className="brand">Cove</Link><p>Private intelligence for the place your work already happens.</p></div><div className="footer-links"><Link href="/features">Features</Link><Link href="/pricing">Pricing</Link><Link href="/security">Privacy & Security</Link><Link href="/developers">API & Usage</Link><Link href="/account">Account</Link></div></div></footer>
      </body>
    </html>
  );
}
