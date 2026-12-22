import type { Metadata } from "next";
import DeveloperConsole from "./DeveloperConsole";
export const metadata:Metadata={title:"API & Usage",description:"Manage Cove usage, cloud credits, spending limits and developer access."};
export default function DevelopersPage(){return <DeveloperConsole/>}
