"use client";
import Link from "next/link";
import { useEffect, useRef, useState, useSyncExternalStore } from "react";

type IconName =
  | "arrow"
  | "plus"
  | "check"
  | "chevron"
  | "folder"
  | "globe"
  | "spark"
  | "shield"
  | "terminal"
  | "settings"
  | "mic"
  | "send"
  | "close"
  | "menu"
  | "download"
  | "apple"
  | "sun"
  | "search"
  | "clock"
  | "play"
  | "external"
  | "file"
  | "home";
export function Icon({ name, size = 20 }: { name: IconName; size?: number }) {
  const paths: Record<string, React.ReactNode> = {
    arrow: (
      <>
        <path d="M5 12h14M13 6l6 6-6 6" />
      </>
    ),
    plus: <path d="M12 5v14M5 12h14" />,
    check: <path d="m5 12 4 4 10-10" />,
    chevron: <path d="m8 10 4 4 4-4" />,
    folder: <path d="M3 7a2 2 0 0 1 2-2h5l2 2h7a2 2 0 0 1 2 2v10H3z" />,
    globe: (
      <>
        <circle cx="12" cy="12" r="9" />
        <ellipse cx="12" cy="12" rx="4" ry="9" />
        <path d="M3 12h18" />
      </>
    ),
    spark: (
      <path d="m12 3 2.4 6.6L21 12l-6.6 2.4L12 21l-2.4-6.6L3 12l6.6-2.4z" />
    ),
    shield: (
      <>
        <path d="m12 3 8 3v6c0 5-8 9-8 9s-8-4-8-9V6z" />
        <path d="m8 12 3 3 5-6" />
      </>
    ),
    terminal: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="3" />
        <path d="m7 8 4 4-4 4M13 16h4" />
      </>
    ),
    settings: (
      <>
        <circle cx="12" cy="12" r="3" />
        <path d="m10 3-1 3-3 1-3-1-1 3 2 3-1 3 1 3 3-1 3 2 3-1 3 1 2-3-1-3 1-3-2-2-3 1-3-3z" />
      </>
    ),
    mic: (
      <>
        <rect x="9" y="3" width="6" height="12" rx="3" />
        <path d="M5 10v2a7 7 0 0 0 14 0v-2M12 19v3M8 22h8" />
      </>
    ),
    send: (
      <>
        <path d="M12 19V5m-6 6 6-6 6 6" />
      </>
    ),
    close: <path d="m6 6 12 12M6 18 18 6" />,
    menu: <path d="M4 7h16M4 12h16M4 17h16" />,
    download: (
      <>
        <path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4" />
      </>
    ),
    apple: (
      <path d="M16 3c-1 0-3 1-3 3 2 0 3-1 3-3ZM12 8C8 5 4 9 5 14c1 5 3 7 5 7l2-1 2 1c2 0 4-3 5-6-3-1-4-4-1-7-2-2-4-1-6 0Z" />
    ),
    sun: (
      <>
        <circle cx="12" cy="12" r="4" />
        <path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1 1M18 18l1 1M5 19l1-1M18 6l1-1" />
      </>
    ),
    search: (
      <>
        <circle cx="10" cy="10" r="6" />
        <path d="m15 15 5 5" />
      </>
    ),
    clock: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v5l3 2" />
      </>
    ),
    play: <path d="m9 5 10 7-10 7z" />,
    external: (
      <>
        <path d="M14 4h6v6M20 4 10 14M10 4H4v16h16v-6" />
      </>
    ),
    file: (
      <>
        <path d="M5 3h9l5 5v13H5zM14 3v6h5M8 13h8M8 17h6" />
      </>
    ),
    home: (
      <>
        <path d="m3 11 9-8 9 8M5 10v11h14V10M9 21v-7h6v7" />
      </>
    ),
  };
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {paths[name]}
    </svg>
  );
}
export function Mark({ className = "" }: { className?: string }) {
  return (
    <svg
      className={className}
      viewBox="0 0 64 64"
      fill="none"
      aria-hidden="true"
    >
      <path
        d="M45.2 21.9C41.8 17.7 36.8 15.2 31.7 15.2C21.9 15.2 14 23.1 14 32.9C14 42.7 21.9 50.6 31.7 50.6C37.5 50.6 42.8 47.8 46.1 43.2L39.6 38.6C37.8 41.1 34.9 42.6 31.7 42.6C26.3 42.6 22 38.3 22 32.9C22 27.5 26.3 23.2 31.7 23.2C34.5 23.2 37.1 24.4 39 26.6L45.2 21.9Z"
        fill="currentColor"
      />
      <path
        d="M34.5 28.5H51V36.2H34.5C32.4 36.2 30.7 34.5 30.7 32.4C30.7 30.2 32.4 28.5 34.5 28.5Z"
        fill="var(--accent,#E47B58)"
      />
    </svg>
  );
}
export function SiteNav() {
  const [open, setOpen] = useState(false);
  const [product, setProduct] = useState(false);
  return (
    <header className="site-nav">
      <Link className="wordmark" href="/" aria-label="Cove home">
        <Mark />
        cove<span className="preview-badge">PREVIEW</span>
      </Link>
      <nav
        className={open ? "nav-links is-open" : "nav-links"}
        aria-label="Main navigation"
      >
        <div className="nav-product">
          <button aria-expanded={product} onClick={() => setProduct(!product)}>
            Product <Icon name="chevron" size={14} />
          </button>
          {product && (
            <div className="nav-popover">
              <Link
                href="/features"
                onClick={() => {
                  setProduct(false);
                  setOpen(false);
                }}
              >
                <Icon name="spark" />
                Explore Cove<span>What it can do</span>
              </Link>
              <Link
                href="/download"
                onClick={() => {
                  setProduct(false);
                  setOpen(false);
                }}
              >
                <Icon name="terminal" />
                Interactive preview<span>Get a feel for the experience</span>
              </Link>
            </div>
          )}
        </div>
        <Link href="/security" onClick={() => setOpen(false)}>
          Privacy
        </Link>
        <Link href="/features" onClick={() => setOpen(false)}>
          Roadmap
        </Link>
        <Link href="/docs" onClick={() => setOpen(false)}>
          Docs
        </Link>
      </nav>
      <div className="nav-actions">
        <a
          href="https://github.com/AneeshChummalkar/Cove"
          target="_blank"
          rel="noreferrer"
          className="nav-source"
        >
          GitHub <Icon name="external" size={13} />
        </a>
        <Link className="button small dark" href="/download">
          Explore Cove <Icon name="arrow" size={16} />
        </Link>
        <button
          className="mobile-menu icon-button"
          onClick={() => setOpen(!open)}
          aria-label={open ? "Close navigation" : "Open navigation"}
          aria-expanded={open}
        >
          <Icon name={open ? "close" : "menu"} />
        </button>
      </div>
    </header>
  );
}
export function SiteFooter() {
  return (
    <footer className="site-footer">
      <div className="footer-top">
        <div>
          <Link className="wordmark" href="/">
            <Mark />
            cove
          </Link>
          <p>Your own kind of intelligence.</p>
        </div>
        <div className="footer-links">
          <div>
            <span>Product</span>
            <Link href="/features">Explore Cove</Link>
            <Link href="/download">Interactive preview</Link>
            <Link href="/download">Availability</Link>
          </div>
          <div>
            <span>Resources</span>
            <Link href="/docs">Documentation</Link>
            <Link href="/features">Roadmap</Link>
            <a
              href="https://github.com/AneeshChummalkar/Cove"
              target="_blank"
              rel="noreferrer"
            >
              Source on GitHub ↗
            </a>
          </div>
          <div>
            <span>Trust</span>
            <Link href="/security">Privacy & control</Link>
            <Link href="/pricing">Plans</Link>
            <Link href="/docs#support">Support</Link>
          </div>
        </div>
      </div>
      <div className="footer-bottom">
        <span>© {new Date().getFullYear()} Cove. By Aneesh Chummalkar.</span>
        <span>Built for a more personal kind of computing.</span>
        <a href="#main">Back to top ↑</a>
      </div>
    </footer>
  );
}

const demoData = [
  {
    id: "files",
    icon: "folder" as IconName,
    label: "Organize files",
    prompt: "Create a folder called Weekend Projects.",
    title: "A little less busywork.",
    subtitle: "A simple request. A clear result.",
    steps: ["Understand the request", "Check the action", "Create the folder"],
    result: "Weekend Projects",
    resultSub: "Folder created in Desktop",
    note: "File operations are implemented in the native app. This is an illustrative interaction.",
  },
  {
    id: "math",
    icon: "terminal" as IconName,
    label: "Do the math",
    prompt: "What is 248 × 16?",
    title: "Leave the small things to Cove.",
    subtitle: "Straight to the answer.",
    steps: [
      "Recognize a calculation",
      "Evaluate the expression",
      "Return the result",
    ],
    result: "3,968",
    resultSub: "248 × 16 = 3,968",
    note: "Cove has a deterministic calculator. This preview illustrates its response.",
  },
  {
    id: "web",
    icon: "globe" as IconName,
    label: "Open a website",
    prompt: "Open Wikipedia.",
    title: "Your next step, one request away.",
    subtitle: "From words to a supported action.",
    steps: [
      "Find the destination",
      "Validate the website",
      "Open in your browser",
    ],
    result: "Wikipedia",
    resultSub: "Ready in your default browser",
    note: "The native app can resolve and open websites. This demo does not open an external tab.",
  },
];
export function Demo({ compact = false }: { compact?: boolean }) {
  const [active, setActive] = useState(0);
  const [stage, setStage] = useState(3);
  const [playing, setPlaying] = useState(false);
  const timers = useRef<ReturnType<typeof setTimeout>[]>([]);
  const d = demoData[active];
  useEffect(() => () => timers.current.forEach(clearTimeout), []);
  function run(index = active) {
    timers.current.forEach(clearTimeout);
    setActive(index);
    setPlaying(true);
    setStage(0);
    timers.current = [
      setTimeout(() => setStage(1), 650),
      setTimeout(() => setStage(2), 1300),
      setTimeout(() => {
        setStage(3);
        setPlaying(false);
      }, 1950),
    ];
  }
  return (
    <div className={compact ? "demo-shell compact" : "demo-shell"}>
      <div className="demo-titlebar">
        <div className="traffic-lights">
          <i />
          <i />
          <i />
        </div>
        <span>Cove</span>
        <span className="demo-type">INTERACTIVE DESIGN PREVIEW</span>
      </div>
      <div className="demo-mobile-tabs" aria-label="Example requests">{demoData.map((item,i)=><button key={item.id} aria-pressed={active===i} className={active===i?'active':''} onClick={()=>run(i)}><Icon name={item.icon} size={13}/>{item.label}</button>)}</div><div className="demo-body">
        <aside className="demo-sidebar">
          <div className="mini-brand">
            <Mark />
            Your workspace
          </div>
          <div className="side-item selected">
            <Icon name="spark" size={17} />
            Ask Cove
          </div>
          <div className="side-item">
            <Icon name="clock" size={17} />
            Recent tasks
          </div>
          <span className="side-label">TRY A REQUEST</span>
          {demoData.map((item, i) => (
            <button
              key={item.id}
              className={active === i ? "demo-task active" : "demo-task"}
              onClick={() => run(i)}
            >
              <Icon name={item.icon} size={16} />
              {item.label}
            </button>
          ))}
          <div className="demo-sidebar-bottom">
            <span className="status-dot" /> Local-first design{" "}
            <span className="avatar">A</span>
          </div>
        </aside>
        <div className="demo-workspace">
          <div className="demo-topline">
            <span>New task</span>
            <span>
              <Icon name="shield" size={14} />
              You’re in control
            </span>
          </div>
          <div className="demo-center">
            <div className="cove-icon">
              <Mark />
            </div>
            <h3>{d.title}</h3>
            <p>{d.subtitle}</p>
            <div className="demo-request">
              {d.prompt}
              <button
                className="send-button"
                onClick={() => run()}
                aria-label="Run example"
                disabled={playing}
              >
                <Icon name="send" size={18} />
              </button>
            </div>
            <div className="execution">
              <div className="execution-label">
                <span
                  className={playing ? "status-dot working" : "status-dot"}
                />
                {playing ? "Working on your request" : "Example complete"}
                <span>{stage === 3 ? "3 / 3" : `${stage} / 3`}</span>
              </div>
              <div className="execution-steps">
                {d.steps.map((s, i) => (
                  <div className={stage > i ? "step done" : "step"} key={s}>
                    <span>
                      {stage > i ? <Icon name="check" size={12} /> : i + 1}
                    </span>
                    {s}
                  </div>
                ))}
              </div>
              {stage === 3 && (
                <div className="demo-result">
                  <div className="result-icon">
                    <Icon name={d.icon} size={22} />
                  </div>
                  <div>
                    <strong>{d.result}</strong>
                    <span>{d.resultSub}</span>
                  </div>
                  <Icon name="check" size={16} />
                </div>
              )}
            </div>
          </div>
          <div className="demo-footnote">
            <Icon name="shield" size={12} />
            Illustrative preview · No files or system settings are changed
          </div>
        </div>
      </div>
    </div>
  );
}

export function HomePage() {
  return (
    <>
      <section className="hero">
        <div className="hero-copy">
          <span className="eyebrow">
            <span className="status-dot" /> A personal AI, taking shape
          </span>
          <h1>
            Your computer.
            <br />A little more <span className="serif-word">you.</span>
          </h1>
          <p>
            Meet Cove. A quieter way to ask, create, and get things done.
            <br className="desktop-break" /> An assistant built around your
            world.
          </p>
          <div className="hero-actions">
            <Link href="/download" className="button dark">
              Meet your Cove <Icon name="arrow" size={18} />
            </Link>
            <a href="#experience" className="text-link">
              See how it feels <Icon name="chevron" size={16} />
            </a>
          </div>
          <span className="hero-meta">
            Native Mac foundation <span>·</span> Local AI options <span>·</span>{" "}
            Built with you in control
          </span>
        </div>
        <div className="hero-stage" id="experience">
          <div className="stage-caption">
            <span>
              <span className="status-dot" /> An everyday request, thoughtfully
              handled.
            </span>
            <span>01 — THE EXPERIENCE</span>
          </div>
          <Demo />
        </div>
      </section>
      <div className="principles-strip">
        <span>Thoughtfully local.</span>
        <span>Quietly capable.</span>
        <span>Distinctly yours.</span>
      </div>
      <section className="section companion-section">
        <div className="section-heading split-heading">
          <div>
            <span className="eyebrow">A MORE PERSONAL COMPUTER</span>
            <h2>
              Less managing.
              <br />
              More <em>making.</em>
            </h2>
          </div>
          <div>
            <p>
              Some things should be as simple as asking. Cove brings
              conversation and supported Mac actions together in one calm place.
            </p>
            <Link className="text-link" href="/features">
              Explore the foundation <Icon name="arrow" size={17} />
            </Link>
          </div>
        </div>
        <div className="feature-columns">
          <article>
            <div className="feature-line-icon">
              <Icon name="terminal" size={27} />
            </div>
            <h3>Ask. Then move on.</h3>
            <p>
              Calculate an answer, open an app, or resolve a website. Small
              requests, without the extra steps.
            </p>
            <span className="feature-status">In the native codebase</span>
          </article>
          <article>
            <div className="feature-line-icon">
              <Icon name="folder" size={27} />
            </div>
            <h3>A hand with the everyday.</h3>
            <p>
              Create, rename, copy, and organize files through supported
              actions. Review sensitive changes before they happen.
            </p>
            <span className="feature-status">In the native codebase</span>
          </article>
          <article>
            <div className="feature-line-icon">
              <Icon name="shield" size={27} />
            </div>
            <h3>Your choices come first.</h3>
            <p>
              Local model options, optional providers, and confirmations. A
              foundation for useful assistance with clear boundaries.
            </p>
            <span className="feature-status">Evolving foundation</span>
          </article>
        </div>
      </section>
      <Personalization />
      <section className="section privacy-section">
        <div className="privacy-visual">
          <div className="privacy-orbits">
            <div className="orbit o1" />
            <div className="orbit o2" />
            <div className="orbit o3" />
            <div className="privacy-core">
              <Mark />
            </div>
            <span className="orbit-label label-device">
              <Icon name="terminal" size={15} />
              Your device
            </span>
            <span className="orbit-label label-choice">
              <Icon name="check" size={15} />
              Your choice
            </span>
            <span className="orbit-label label-control">
              <Icon name="shield" size={15} />
              Your control
            </span>
          </div>
          <span className="visual-caption">
            A local-first direction. Transparent by design.
          </span>
        </div>
        <div className="privacy-copy">
          <span className="eyebrow">INTELLIGENCE, WITH BOUNDARIES</span>
          <h2>
            Closer to you.
            <br />
            Clearer about your data.
          </h2>
          <p>
            Where intelligence runs should be your choice. Cove includes an
            on-device Apple model path and an Ollama connection, alongside
            optional cloud providers.
          </p>
          <p className="small-copy">
            Online tools still need the internet. Privacy controls and a
            consistent local-only policy are part of the next development
            milestone.
          </p>
          <Link href="/security" className="button outline">
            Explore privacy & control <Icon name="arrow" size={17} />
          </Link>
        </div>
      </section>
      <section className="section roadmap-teaser">
        <div className="section-heading">
          <span className="eyebrow">THE NEXT CHAPTER</span>
          <h2>Growing into your everyday.</h2>
          <p>A focused foundation today. A more personal companion ahead.</p>
        </div>
        <div className="roadmap-list">
          <Link href="/features">
            <span className="roadmap-index">01</span>
            <div>
              <h3>A voice that feels natural</h3>
              <p>
                Push-to-talk, spoken responses, and the freedom to interrupt.
              </p>
            </div>
            <span className="planned-label">PLANNED</span>
            <Icon name="arrow" />
          </Link>
          <Link href="/features">
            <span className="roadmap-index">02</span>
            <div>
              <h3>Context worth keeping</h3>
              <p>
                Memory you can inspect, correct, and clear. Projects kept
                separate.
              </p>
            </div>
            <span className="planned-label">PLANNED</span>
            <Icon name="arrow" />
          </Link>
          <Link href="/features">
            <span className="roadmap-index">03</span>
            <div>
              <h3>From a request to a workflow</h3>
              <p>
                Multi-step tasks with progress, checkpoints, and verified
                results.
              </p>
            </div>
            <span className="planned-label">IN DEVELOPMENT</span>
            <Icon name="arrow" />
          </Link>
        </div>
      </section>
      <FAQ />
      <section className="closing">
        <div className="closing-mark">
          <Mark />
        </div>
        <h2>
          A little more space
          <br />
          for what matters.
        </h2>
        <p>Get a feel for the future of Cove.</p>
        <Link href="/download" className="button dark">
          Explore the preview <Icon name="arrow" size={18} />
        </Link>
        <span className="closing-note">
          Design preview. The desktop release is still in development.
        </span>
      </section>
    </>
  );
}

function Personalization() {
  const [name, setName] = useState("Cove");
  const [input, setInput] = useState("Cove");
  const [tone, setTone] = useState("Calm");
  const [saved, setSaved] = useState(false);
  return (
    <section className="personalization">
      <div className="personalization-copy">
        <span className="eyebrow">YOUR OWN KIND OF INTELLIGENCE</span>
        <h2>
          Make it feel
          <br />
          like <em>yours.</em>
        </h2>
        <p>
          Some call it Cove. You might call it Nova.
          <br />
          Explore a companion with a name and style that feel right to you.
        </p>
        <span className="coming-note">
          A preview of planned personalization.
        </span>
      </div>
      <div className="personalization-card">
        <div className="personalization-card-top">
          <span>Meet your companion</span>
          <span className="tiny-label">DESIGN CONCEPT</span>
        </div>
        <div className="companion-symbol">
          <Mark />
        </div>
        <h3>Hi, I’m {name}.</h3>
        <p>A little help. A little more possibility.</p>
        <form
          onSubmit={(e) => {
            e.preventDefault();
            setName(input.trim() || "Cove");
            setSaved(true);
          }}
        >
          <label htmlFor="companion-name">
            What would you like to call me?
          </label>
          <div className="name-input">
            <input
              id="companion-name"
              maxLength={24}
              value={input}
              onChange={(e) => {
                setInput(e.target.value);
                setSaved(false);
              }}
              autoComplete="off"
            />
            <button aria-label="Preview companion name" type="submit">
              <Icon name="arrow" size={18} />
            </button>
          </div>
        </form>
        <div className="tone-options" aria-label="Companion style">
          {["Calm", "Curious", "Direct"].map((t) => (
            <button
              key={t}
              className={tone === t ? "active" : ""}
              aria-pressed={tone === t}
              onClick={() => {
                setTone(t);
                setSaved(false);
              }}
            >
              {t}
            </button>
          ))}
        </div>
        <div className="personalization-status" aria-live="polite">
          {saved
            ? `Hello, ${name}. ${tone} feels good.`
            : `${tone} style · Preview only`}
        </div>
      </div>
    </section>
  );
}
const faqs = [
  [
    "What is Cove?",
    "Cove is a desktop AI assistant in development, built around a native Mac interface, typed requests, supported actions, and optional AI providers. This website lets you explore the design and current direction.",
  ],
  [
    "Can I download it today?",
    "A packaged public desktop release is not available from this site yet. The source is on GitHub, and the availability page explains the current development status.",
  ],
  [
    "Does everything run locally?",
    "No. The Cove Local path uses Apple’s on-device system model; Ollama connects to a local model server. Optional cloud providers and online information tools can use external services. A consistent local-only policy is a planned reliability improvement.",
  ],
  [
    "Are voice, memory, and agents available?",
    "Voice and persistent memory are planned. The code has a foundation for ordered actions, but a durable autonomous agent system is not complete. The roadmap shows the next steps.",
  ],
  [
    "Is the preview connected to my computer?",
    "No. It is an interactive design demonstration. It does not access your files, record audio, change settings, or call an AI model.",
  ],
];
function FAQ() {
  return (
    <section className="section faq-section">
      <div>
        <span className="eyebrow">A FEW GOOD QUESTIONS</span>
        <h2>
          Curious?
          <br />
          Start here.
        </h2>
        <Link href="/docs" className="text-link">
          More in the docs <Icon name="arrow" size={17} />
        </Link>
      </div>
      <div className="faq-list">
        {faqs.map(([q, a], i) => (
          <details key={q} open={i === 0}>
            <summary>
              {q}
              <Icon name="plus" size={17} />
            </summary>
            <p>{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}
export function PageHero({
  eyebrow,
  title,
  description,
}: {
  eyebrow: string;
  title: string;
  description: string;
}) {
  return (
    <header className="page-hero">
      <span className="eyebrow">{eyebrow}</span>
      <h1>{title}</h1>
      <p>{description}</p>
    </header>
  );
}
export function FeaturesPage() {
  return (
    <>
      <PageHero
        eyebrow="THE COVE FOUNDATION"
        title="A little help goes a long way."
        description="A native Mac interface. Supported everyday actions. An assistant taking shape around the way you work."
      />
      <section className="section feature-page-demo">
        <Demo />
      </section>
      <section className="section detailed-features">
        {[
          {
            icon: "terminal" as IconName,
            title: "Start with a request",
            text: "Typed input routes supported requests into deterministic tasks or a conversation provider. Calculations use a dedicated evaluator.",
            status: "Implemented in source",
          },
          {
            icon: "folder" as IconName,
            title: "Work with local files",
            text: "Create, rename, move, copy, duplicate, compress, and trash supported items. Deletion and replacement flows include confirmation.",
            status: "Implemented in source",
          },
          {
            icon: "globe" as IconName,
            title: "Connect to your next step",
            text: "Resolve apps and websites, and retrieve supported weather, exchange-rate, time, and market information through specific providers.",
            status: "Implemented in source",
          },
          {
            icon: "spark" as IconName,
            title: "Choose the intelligence",
            text: "Apple on-device, Ollama, and optional cloud-provider adapters. Actual availability depends on your setup and hardware.",
            status: "Implemented in source",
          },
        ].map((x) => (
          <article key={x.title}>
            <Icon name={x.icon} size={30} />
            <h2>{x.title}</h2>
            <p>{x.text}</p>
            <span className="feature-status">{x.status}</span>
          </article>
        ))}
      </section>
      <section className="section release-callout">
        <Icon name="shield" size={24} />
        <div>
          <h3>Code is a foundation. Verification is the next step.</h3>
          <p>
            Native functionality still needs a reproducible build and hardware
            verification. These descriptions reflect the inspected repository,
            rather than a certified public release.
          </p>
        </div>
        <Link href="/features" className="text-link">
          See the roadmap <Icon name="arrow" size={17} />
        </Link>
      </section>
    </>
  );
}
export function SecurityPage() {
  return (
    <>
      <PageHero
        eyebrow="PRIVACY & CONTROL"
        title="Your world. Your boundaries."
        description="Useful intelligence starts with clear choices about your data, your tools, and where a request goes."
      />
      <section className="section security-layout">
        <div className="security-panel">
          <div className="security-header">
            <Icon name="shield" />
            Execution & inference
          </div>
          <div className="security-state">
            <span className="status-dot" />
            Cove Local<span>On-device model path</span>
          </div>
          <div className="security-state">
            <span className="status-dot orange" />
            Optional cloud AI<span>Provider-dependent</span>
          </div>
          <div className="security-state">
            <Icon name="globe" size={16} />
            Online information<span>External services</span>
          </div>
          <div className="security-divider" />
          <div className="security-check">
            <Icon name="check" size={16} />
            Confirmations for supported sensitive actions
          </div>
          <div className="security-check">
            <Icon name="check" size={16} />
            Credential storage uses macOS Keychain code
          </div>
          <div className="security-check">
            <Icon name="clock" size={16} />
            Unified permission controls are planned
          </div>
          <p>Architecture summary · not a connected permissions dashboard</p>
        </div>
        <div className="security-prose">
          <h2>Local inference, clearly explained.</h2>
          <p>
            Cove Local uses Apple’s system language model and blocks fallback to
            other model providers. It depends on supported Apple silicon, macOS
            26 or later, and an available system model.
          </p>
          <h3>Optional doesn’t mean invisible.</h3>
          <p>
            Ollama and cloud adapters have different routing behavior. Ollama
            may currently fall back to configured cloud providers when fallback
            is enabled. Making strict local-only behavior consistent is a
            priority.
          </p>
          <h3>Online tools are a separate choice.</h3>
          <p>
            Weather and other live-information tools contact external services.
            Running an on-device model does not make every task offline.
          </p>
        </div>
      </section>
      <section className="section trust-grid">
        <article>
          <span>01</span>
          <h3>Approval stays outside the model</h3>
          <p>
            Existing typed-action validation and confirmations provide a
            foundation. Broader scoped, revocable permissions are still being
            built.
          </p>
        </article>
        <article>
          <span>02</span>
          <h3>Memory should stay editable</h3>
          <p>
            Persistent memory is planned with inspection, correction, deletion,
            and project boundaries. The current conversation context is held in
            memory.
          </p>
        </article>
        <article>
          <span>03</span>
          <h3>Activity should be understandable</h3>
          <p>
            Durable activity history and verified task reports are planned. A
            successful-looking demo is not evidence that an action happened.
          </p>
        </article>
      </section>
      <section className="section privacy-site-note">
        <h3>This website preview</h3>
        <p>
          The interactive examples run in your browser. They do not access your
          computer, call AI models, or request microphone permissions. Your
          chosen preview name and appearance can be saved in this browser’s
          local storage; you can clear them in the preview settings. Hosting may
          process ordinary request data to serve the site.
        </p>
      </section>
    </>
  );
}
const phases = [
  [
    "00",
    "Recover & verify",
    "Repository inspection and website checks are complete. Native build and runtime verification remain the immediate gate.",
    "Current priority",
  ],
  [
    "01",
    "A dependable runtime",
    "Durable task state, scoped permissions, typed errors, and an inspectable execution trail.",
    "Foundation exists",
  ],
  [
    "02",
    "Local intelligence",
    "Consistent local-only routing, licensed model profiles, and real hardware benchmarks.",
    "Foundation exists",
  ],
  [
    "03",
    "Memory & context",
    "User-approved preferences, project retrieval, and controls to inspect, correct, or delete memory.",
    "Planned",
  ],
  [
    "04",
    "Useful computer workflows",
    "One end-to-end supported workflow with previews, verification, cancellation, and recovery.",
    "Foundation exists",
  ],
  [
    "05",
    "Agent orchestration",
    "Persisted plans, bounded retries, pause and resume, and evidence-backed task reports.",
    "Planned",
  ],
  [
    "06",
    "Voice",
    "Push-to-talk, local speech where practical, spoken outcomes, and interruption.",
    "Planned",
  ],
  [
    "07",
    "Selected integrations",
    "Expand online research and add one reliable calendar, email, or home integration at a time.",
    "Planned",
  ],
  [
    "08",
    "Refined experience",
    "A coherent interface with accessible controls and states that reflect the real runtime.",
    "In progress",
  ],
  [
    "09",
    "Website & installation",
    "A truthful website, verified installers, onboarding, documentation, and support.",
    "In progress",
  ],
  [
    "10",
    "Controlled beta",
    "Hardware coverage, security boundaries, recovery tests, and real user feedback.",
    "Planned",
  ],
  [
    "11",
    "Sustainable plans",
    "Validate demand, measure costs, and introduce paid capabilities that deliver clear value.",
    "Planned",
  ],
];
export function RoadmapPage() {
  return (
    <>
      <PageHero
        eyebrow="BUILT ONE VERIFIED STEP AT A TIME"
        title="The road to a more personal SI."
        description="A working foundation deserves a thoughtful next chapter. Here is what exists, what comes next, and what still needs to be proven."
      />
      <section className="section roadmap-intro">
        <span className="status-dot" />
        <p>
          The native codebase is at its August 2026 freeze. The website is
          evolving while desktop development remains paused for academics. Dates
          for future releases are not committed.
        </p>
        <a
          href="https://github.com/AneeshChummalkar/Cove"
          className="text-link"
          target="_blank"
          rel="noreferrer"
        >
          View the source <Icon name="external" size={16} />
        </a>
      </section>
      <section className="section phase-list">
        {phases.map(([n, title, text, status]) => (
          <article key={n}>
            <span className="phase-number">{n}</span>
            <div>
              <h2>{title}</h2>
              <p>{text}</p>
            </div>
            <span
              className={
                status === "Current priority"
                  ? "phase-status current"
                  : "phase-status"
              }
            >
              {status}
            </span>
          </article>
        ))}
      </section>
    </>
  );
}
export function DownloadPage() {
  return (
    <>
      <PageHero
        eyebrow="DESKTOP AVAILABILITY"
        title="Taking shape on your Mac."
        description="Explore the experience today. A packaged public desktop release will follow a verified native baseline."
      />
      <section className="section availability-grid">
        <article>
          <Icon name="apple" size={38} />
          <h2>macOS</h2>
          <span className="feature-status">Developer source available</span>
          <p>
            The native Swift app targets macOS 13+. Cove Local additionally
            needs supported Apple silicon, macOS 26+, and an available Apple
            system model.
          </p>
          <a
            className="button dark"
            href="https://github.com/AneeshChummalkar/Cove/tree/main/native-notch-overlay"
            target="_blank"
            rel="noreferrer"
          >
            Explore the source <Icon name="external" size={16} />
          </a>
          <small>
            A matching compiler and SDK are required. Not a one-click installer.
          </small>
        </article>
        <article>
          <Icon name="terminal" size={38} />
          <h2>Windows</h2>
          <span className="feature-status muted">Future direction</span>
          <p>
            Windows presence concepts exist in the repository. A production
            Windows runtime and downloadable installer are not available.
          </p>
          <Link className="button outline" href="/features">
            Follow the roadmap <Icon name="arrow" size={16} />
          </Link>
          <small>
            Platform availability will be updated after verification.
          </small>
        </article>
      </section>
      <section className="section availability-preview">
        <div>
          <span className="eyebrow">NO INSTALL NEEDED</span>
          <h2>Get a feel for Cove.</h2>
          <p>
            Try a few supported-action examples and personalize a design concept
            in your browser.
          </p>
          <Link className="button dark" href="/download">
            Open the interactive preview <Icon name="arrow" size={17} />
          </Link>
        </div>
        <div className="large-mark">
          <Mark />
        </div>
      </section>
    </>
  );
}
export function PricingPage() {
  return (
    <>
      <PageHero
        eyebrow="A SUSTAINABLE DIRECTION"
        title="Value first. Plans second."
        description="Free, Pro, and Premium are proposed directions. Pricing and paid entitlements will be shaped by real use and real costs."
      />
      <section className="section plans">
        {[
          {
            name: "Free",
            tag: "The everyday foundation",
            items: [
              "Local model support",
              "Core supported tasks",
              "Essential privacy controls",
            ],
            note: "Proposed direction",
          },
          {
            name: "Pro",
            tag: "More room for meaningful work",
            items: [
              "Advanced workflows",
              "Project context & memory",
              "Expanded integrations",
            ],
            note: "Proposed direction",
          },
          {
            name: "Premium",
            tag: "A wider range of possibilities",
            items: [
              "Long-running workflows",
              "Advanced orchestration",
              "Specialized capabilities",
            ],
            note: "Proposed direction",
          },
        ].map((x) => (
          <article key={x.name}>
            <span className="tiny-label">{x.note}</span>
            <h2>{x.name}</h2>
            <p>{x.tag}</p>
            <div className="price-placeholder">To be defined</div>
            <ul>
              {x.items.map((i) => (
                <li key={i}>
                  <Icon name="check" size={15} />
                  {i}
                </li>
              ))}
            </ul>
            <Link className="button outline" href="/features">
              Explore the direction <Icon name="arrow" size={16} />
            </Link>
          </article>
        ))}
      </section>
      <section className="section release-callout">
        <Icon name="shield" size={25} />
        <div>
          <h3>No checkout. No commitment.</h3>
          <p>
            There are no subscriptions for sale on this preview. Local usage
            consumes your hardware resources; external model and service use may
            introduce separate costs.
          </p>
        </div>
      </section>
    </>
  );
}
export function DocsPage() {
  return (
    <>
      <PageHero
        eyebrow="THE FIELD GUIDE"
        title="A clear place to begin."
        description="Understand the project, explore the source, and know what the current preview can do."
      />
      <section className="section docs-layout">
        <aside>
          <a href="#overview">Overview</a>
          <a href="#source">Run from source</a>
          <a href="#models">Model options</a>
          <a href="#preview-doc">Website preview</a>
          <a href="#support">Support</a>
        </aside>
        <div className="docs-prose">
          <section id="overview">
            <span className="tiny-label">01 / OVERVIEW</span>
            <h2>What you are exploring</h2>
            <p>
              Cove is a native Mac assistant in development. Its current code
              includes a notch interface, typed requests, supported file and app
              actions, a deterministic calculator, provider adapters, and
              specific live-information tools.
            </p>
            <p>
              Voice, persistent memory, general browser automation, and durable
              autonomous agents are not yet complete. The interactive website is
              a design demonstration.
            </p>
          </section>
          <section id="source">
            <span className="tiny-label">02 / DEVELOPER SETUP</span>
            <h2>Inspect before you run</h2>
            <p>
              The source is available on GitHub. The current freeze is commit{" "}
              <code>015b254</code>. To inspect the native package:
            </p>
            <pre>
              <code>
                git clone https://github.com/AneeshChummalkar/Cove.git
                <br />
                cd Cove/native-notch-overlay
                <br />
                swift test
              </code>
            </pre>
            <p>
              Use a matching supported macOS compiler and SDK. The audit
              environment could not establish a native test baseline because of
              toolchain and sandbox constraints. Review permissions and source
              before launching actions on your machine.
            </p>
            <a
              className="text-link"
              href="https://github.com/AneeshChummalkar/Cove/tree/main/native-notch-overlay"
              target="_blank"
              rel="noreferrer"
            >
              Native source on GitHub <Icon name="external" size={16} />
            </a>
          </section>
          <section id="models">
            <span className="tiny-label">03 / INTELLIGENCE</span>
            <h2>Choose where inference happens</h2>
            <p>
              Cove Local uses Apple’s on-device system model on eligible Macs.
              Ollama connects to a local server. OpenAI, Claude, and Gemini
              adapter code provides optional external model paths. Live
              availability of the configured models still needs verification.
            </p>
            <p>
              The Cove Local path blocks provider fallback. Ollama may currently
              fall back to configured cloud providers. Review the privacy page
              before choosing a configuration.
            </p>
            <Link className="text-link" href="/security">
              Privacy details <Icon name="arrow" size={16} />
            </Link>
          </section>
          <section id="preview-doc">
            <span className="tiny-label">04 / THIS SITE</span>
            <h2>Explore without changing your computer</h2>
            <p>
              The examples are deliberately limited to preview interactions. No
              files are read, no microphone is recorded, and no model is called.
              Custom names and appearance choices are stored only in this
              browser. Clear them from Preview settings.
            </p>
          </section>
          <section id="support">
            <span className="tiny-label">05 / SUPPORT</span>
            <h2>Keep the conversation useful</h2>
            <p>
              For development questions or issues, use the public repository.
              Include the relevant version, platform, and reproducible steps.
              Avoid posting credentials, private documents, or personal
              information.
            </p>
            <a
              className="button dark"
              href="https://github.com/AneeshChummalkar/Cove/issues"
              target="_blank"
              rel="noreferrer"
            >
              View project issues <Icon name="external" size={16} />
            </a>
          </section>
        </div>
      </section>
    </>
  );
}

const previewExamples = [
  {
    label: "Create a folder",
    prompt: "Create a folder called Weekend Projects.",
    type: "files",
  },
  { label: "Do a calculation", prompt: "What is 248 × 16?", type: "math" },
  { label: "Open a website", prompt: "Open Wikipedia.", type: "web" },
];
type PreviewMessage = {
  role: "user" | "assistant";
  text: string;
  kind?: string;
};
function subscribePreferences(callback: () => void) {
  window.addEventListener("storage", callback);
  window.addEventListener("cove-preview-settings", callback);
  window.addEventListener("cove-theme", callback);
  return () => {
    window.removeEventListener("storage", callback);
    window.removeEventListener("cove-preview-settings", callback);
    window.removeEventListener("cove-theme", callback);
  };
}
function readPreference(key: string, fallback: string) {
  try {
    return localStorage.getItem(key) || fallback;
  } catch {
    return fallback;
  }
}
function writePreference(key: string, value: string) {
  try {
    localStorage.setItem(key, value);
  } catch {}
  window.dispatchEvent(new Event("cove-preview-settings"));
  window.dispatchEvent(new Event("cove-theme"));
}
export function PreviewPage() {
  const name = useSyncExternalStore(
    subscribePreferences,
    () => readPreference("cove-preview-name", "Cove"),
    () => "Cove",
  );
  const setName = (n: string) => writePreference("cove-preview-name", n);
  const [nameDraft, setNameDraft] = useState<string | null>(null);
  const appearance = useSyncExternalStore(
    subscribePreferences,
    () => readPreference("cove-site-theme", "dark"),
    () => "dark",
  );
  const setAppearance = (a: string) =>
    writePreference("cove-site-theme", a);
  const [view, setView] = useState("ask");
  const [input, setInput] = useState("");
  const [messages, setMessages] = useState<PreviewMessage[]>([]);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState("");
  const [notice, setNotice] = useState("");
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const end = useRef<HTMLDivElement>(null);
  useEffect(
    () => () => {
      if (timer.current) clearTimeout(timer.current);
    },
    [],
  );
  useEffect(() => {
    end.current?.scrollIntoView({ behavior: "smooth", block: "nearest" });
  }, [messages, busy]);
  function run(prompt: string) {
    if (!prompt.trim() || busy) return;
    setView("ask");
    setMessages((m) => [...m, { role: "user", text: prompt.trim() }]);
    setInput("");
    setBusy(true);
    setStatus("Understanding the example");
    timer.current = setTimeout(() => {
      setStatus("Preparing the response");
      timer.current = setTimeout(() => {
        let text =
          "This is a design preview. Try “Create a folder called Weekend Projects”, “What is 248 × 16?”, or “Open Wikipedia” to explore a supported-action example.";
        let kind = "info";
        if (/248\s*[×x*]\s*16/.test(prompt)) {
          text = "3,968";
          kind = "math";
        } else if (/folder/i.test(prompt)) {
          const match = prompt.match(/(?:called|named)\s+(.+?)[.!]?$/i);
          text = match
            ? `${match[1].replace(/[.!]$/, "")} — folder creation preview`
            : "Weekend Projects — folder creation preview";
          kind = "files";
        } else if (/wikipedia|open.*website/i.test(prompt)) {
          text = "Wikipedia — website opening preview";
          kind = "web";
        }
        setMessages((m) => [...m, { role: "assistant", text, kind }]);
        setBusy(false);
        setStatus("");
      }, 650);
    }, 650);
  }
  function cancel() {
    if (timer.current) clearTimeout(timer.current);
    setBusy(false);
    setStatus("");
    setMessages((m) => [
      ...m,
      {
        role: "assistant",
        text: "Preview cancelled. No action was taken.",
        kind: "info",
      },
    ]);
  }
  function saveName(e: React.FormEvent) {
    e.preventDefault();
    const n = (nameDraft ?? name).trim() || "Cove";
    setName(n);
    setNameDraft(n);
    try {
      localStorage.setItem("cove-preview-name", n);
    } catch {}
    setNotice(`Saved in this browser. Say hello to ${n}.`);
  }
  return (
    <section
      className={`preview-app ${appearance === "dark" ? "dark-preview" : ""}`}
    >
      <aside className="preview-sidebar">
        <div className="preview-sidebar-head">
          <Mark />
          <span>Your workspace</span>
          <span className="tiny-label">PREVIEW</span>
        </div>
        <button
          className="new-task"
          onClick={() => {
            if (busy) cancel();
            setMessages([]);
            setView("ask");
          }}
        >
          <Icon name="plus" size={18} />
          New request
        </button>
        <nav aria-label="Preview navigation">
          {[
            { id: "ask", icon: "spark" as IconName, label: "Ask Cove" },
            { id: "activity", icon: "clock" as IconName, label: "Activity" },
            {
              id: "settings",
              icon: "settings" as IconName,
              label: "Personalize",
            },
          ].map((x) => (
            <button
              key={x.id}
              className={view === x.id ? "active" : ""}
              onClick={() => {
                setView(x.id);
                setNotice("");
              }}
            >
              <Icon name={x.icon} size={17} />
              {x.label}
            </button>
          ))}
        </nav>
        <div className="preview-sidebar-section">
          <span className="side-label">EXPLORE</span>
          <Link href="/features">
            <Icon name="terminal" size={17} />
            The foundation
          </Link>
          <Link href="/features">
            <Icon name="arrow" size={17} />
            What’s next
          </Link>
          <Link href="/docs">
            <Icon name="file" size={17} />
            Documentation
          </Link>
        </div>
        <div className="preview-sidebar-bottom">
          <span className="avatar">A</span>
          <div>
            <strong>Your preview</strong>
            <span>Browser-only experience</span>
          </div>
          <Icon name="chevron" size={14} />
        </div>
      </aside>
      <div className="preview-main">
        <header className="preview-topbar">
          <span>
            {view === "settings"
              ? "Personalize your Cove"
              : view === "activity"
                ? "Preview activity"
                : name}
            <Icon name="chevron" size={14} />
          </span>
          <span className="preview-mode">
            <span className="status-dot" />
            Design preview
          </span>
          <Link href="/docs#preview-doc" aria-label="About this preview">
            <Icon name="shield" size={17} />
          </Link>
        </header>
        {view === "ask" ? (
          <div className="preview-chat">
            <div
              className={
                messages.length
                  ? "preview-chat-content with-messages"
                  : "preview-chat-content"
              }
            >
              {messages.length === 0 ? (
                <div className="preview-welcome">
                  <div className="cove-icon">
                    <Mark />
                  </div>
                  <span className="eyebrow">A LITTLE MORE POSSIBILITY</span>
                  <h1>Good to see you.</h1>
                  <p>What would you like to do with {name}?</p>
                  <div className="preview-suggestions">
                    {previewExamples.map((x, i) => (
                      <button key={x.type} onClick={() => run(x.prompt)}>
                        <Icon name={demoData[i].icon} size={22} />
                        <strong>{x.label}</strong>
                        <span>{x.prompt}</span>
                        <Icon name="arrow" size={15} />
                      </button>
                    ))}
                  </div>
                </div>
              ) : (
                <div className="messages">
                  {messages.map((m, i) => (
                    <div key={i} className={`message ${m.role}`}>
                      <div className="message-avatar">
                        {m.role === "assistant" ? <Mark /> : "A"}
                      </div>
                      <div>
                        <span className="message-author">
                          {m.role === "assistant" ? name : "You"}
                        </span>
                        {m.kind && m.kind !== "info" ? (
                          <div className="preview-response">
                            <span className="response-eyebrow">
                              <Icon name="check" size={13} />
                              Example complete
                            </span>
                            <strong>{m.text}</strong>
                            <small>
                              {m.kind === "math"
                                ? "248 × 16 = 3,968"
                                : "Illustrative result — no action taken on your device."}
                            </small>
                          </div>
                        ) : (
                          <p>{m.text}</p>
                        )}
                      </div>
                    </div>
                  ))}
                  {busy && (
                    <div className="message assistant">
                      <div className="message-avatar">
                        <Mark />
                      </div>
                      <div>
                        <span className="message-author">{name}</span>
                        <p className="busy-text">
                          <span className="status-dot working" />
                          {status}
                        </p>
                      </div>
                    </div>
                  )}
                  <div ref={end} />
                </div>
              )}
            </div>
            <div className="composer-wrap">
              <form
                className="preview-composer"
                onSubmit={(e) => {
                  e.preventDefault();
                  run(input);
                }}
              >
                <label className="sr-only" htmlFor="preview-prompt">
                  Ask your preview assistant
                </label>
                <textarea
                  id="preview-prompt"
                  rows={2}
                  placeholder={`Ask ${name} something...`}
                  value={input}
                  onChange={(e) => setInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === "Enter" && !e.shiftKey) {
                      e.preventDefault();
                      run(input);
                    }
                  }}
                  disabled={busy}
                />
                <div className="composer-tools">
                  <span>
                    <Icon name="spark" size={15} />
                    Example mode
                  </span>
                  <div>
                    <button
                      type="button"
                      className="icon-button"
                      aria-label="Voice availability"
                      onClick={() =>
                        setNotice(
                          "Voice is planned. This preview does not record audio.",
                        )
                      }
                    >
                      <Icon name="mic" size={18} />
                    </button>
                    {busy ? (
                      <button
                        type="button"
                        className="send-button"
                        onClick={cancel}
                        aria-label="Cancel preview"
                      >
                        <Icon name="close" size={17} />
                      </button>
                    ) : (
                      <button
                        className="send-button"
                        disabled={!input.trim()}
                        aria-label="Send preview request"
                      >
                        <Icon name="send" size={17} />
                      </button>
                    )}
                  </div>
                </div>
              </form>
              <p className="preview-disclaimer">
                Interactive design preview. No AI calls or computer access.
              </p>
              {notice && (
                <p className="preview-notice" role="status">
                  {notice}
                </p>
              )}
            </div>
          </div>
        ) : view === "settings" ? (
          <div className="preview-settings">
            <span className="eyebrow">PERSONALIZATION CONCEPT</span>
            <h1>Your assistant, your way.</h1>
            <p>
              Make this preview feel like yours. Changes stay in this browser.
            </p>
            <form className="settings-card" onSubmit={saveName}>
              <div>
                <h2>Assistant name</h2>
                <p>A name for your everyday companion.</p>
              </div>
              <label htmlFor="settings-name" className="sr-only">
                Assistant name
              </label>
              <input
                id="settings-name"
                value={nameDraft ?? name}
                maxLength={24}
                onChange={(e) => setNameDraft(e.target.value)}
                required
              />
              <button className="button dark" type="submit">
                Save name <Icon name="check" size={16} />
              </button>
            </form>
            <div className="settings-card">
              <div>
                <h2>Appearance</h2>
                <p>A different mood for your workspace.</p>
              </div>
              <div className="appearance-options">
                {["dark", "light", "system"].map((a) => (
                  <button
                    key={a}
                    aria-pressed={appearance === a}
                    className={appearance === a ? "active" : ""}
                    onClick={() => {
                      setAppearance(a);
                      try {
                        localStorage.setItem("cove-site-theme", a);
                      } catch {}
                    }}
                  >
                    <Icon name={a === "light" ? "sun" : "spark"} size={17} />
                    {a === "light" ? "Light" : a === "dark" ? "Dark" : "System"}
                  </button>
                ))}
              </div>
            </div>
            <div className="settings-card">
              <div>
                <h2>Reset this preview</h2>
                <p>Clear the saved name, appearance, and current examples.</p>
              </div>
              <button
                className="text-link"
                onClick={() => {
                  try {
                    localStorage.removeItem("cove-preview-name");
                    localStorage.removeItem("cove-site-theme");
                  } catch {}
                  if (timer.current) clearTimeout(timer.current);
                  setBusy(false);
                  window.dispatchEvent(new Event("cove-preview-settings"));
  window.dispatchEvent(new Event("cove-theme"));
                  setNameDraft(null);
                  setMessages([]);
                  setNotice("Preview preferences cleared.");
                }}
              >
                Reset <Icon name="arrow" size={16} />
              </button>
            </div>
            <p className="preview-notice" role="status">
              {notice}
            </p>
          </div>
        ) : (
          <div className="preview-settings">
            <span className="eyebrow">THIS SESSION ONLY</span>
            <h1>A clear view of the work.</h1>
            <p>
              Example requests from this preview session. This is not the
              desktop app’s activity log.
            </p>
            <div className="preview-activity-list">
              {messages.filter((m) => m.role === "user").length ? (
                messages
                  .filter((m) => m.role === "user")
                  .map((m, i) => (
                    <div key={i}>
                      <Icon name="clock" size={18} />
                      <div>
                        <strong>{m.text}</strong>
                        <span>Preview request · no computer action</span>
                      </div>
                    </div>
                  ))
              ) : (
                <div className="empty-activity">
                  <Icon name="clock" size={35} />
                  <h2>A fresh start.</h2>
                  <p>Try an example to see it here.</p>
                  <button
                    className="button outline"
                    onClick={() => setView("ask")}
                  >
                    Explore a request <Icon name="arrow" size={16} />
                  </button>
                </div>
              )}
            </div>
          </div>
        )}
      </div>
    </section>
  );
}
