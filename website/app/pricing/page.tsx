import { PricingCards } from "../components/PricingCards";

export default function PricingPage() {
  return (
    <div className="page"><div className="shell">
      <header className="page-header pricing-head">
          <p className="eyebrow">Pricing</p>
          <h1>Start free. Add capacity when you need it.</h1>
          <p className="lead">
            Everyday features belong in every plan. Paid plans add longer workflows, greater capacity, and optional cloud intelligence.
          </p>
      </header>
      <section className="content pricing-content">
        <PricingCards />
      </section>
    </div></div>
  );
}
