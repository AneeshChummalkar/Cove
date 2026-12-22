import type { Metadata } from "next";
import AccountDashboard from "./AccountDashboard";
export const metadata:Metadata={title:"Account"};
export default function AccountPage(){return <AccountDashboard/>}
