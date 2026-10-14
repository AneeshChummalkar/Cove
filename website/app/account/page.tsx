import Link from "next/link";
import { PageHero } from "../components/CoveExperience";
export default function Page() {
  return (
    <>
      <PageHero
        eyebrow="A PREVIEW WITHOUT AN ACCOUNT"
        title="Come as you are."
        description="Explore Cove without signing in. Account services are a future milestone; this preview runs in your browser."
      />
      <div className="section centered-action">
        <Link href="/preview" className="button dark">
          Explore the preview →
        </Link>
      </div>
    </>
  );
}
