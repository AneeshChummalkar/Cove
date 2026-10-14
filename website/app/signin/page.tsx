import Link from "next/link";
import { CoveSignIn } from "../components/CoveSignIn";
import { CoveHeadline } from "../components/CoveHeadline";
export default function Page(){return <div className="signin-centered section-wrap"><div className="signin-ambient" aria-hidden="true"/><CoveHeadline surface="signin"/><p className="signin-subtitle">Your personal companion for everyday life.</p><div className="signin-options"><CoveSignIn/></div><Link href="/download/" className="signin-desktop-link">Get Cove for your computer ↗</Link></div>}
