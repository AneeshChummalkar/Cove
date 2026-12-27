# Cove post-freeze roadmap

> **Historical proposal — superseded 27 December 2026.** This document is retained as historical R0–R7 research/planning context. Its May 2027 freeze, legacy appearance lock and tentative schedule are not active instructions. The sourced COVE 1.0 Task 02 plan, January 24, 2027 target and current decisions are in ../DECISIONS.md; ../ROADMAP.md is the single active roadmap, and ../TASK_QUEUE.md controls task approval. No work is authorized by this archived proposal.

Recorded 7 September 2026. Planning only; implementation has not begun under this roadmap. Expansion remains frozen until May 2027. This roadmap uses new R0–R7 labels to avoid confusing older phase numbers with completed work.

## Founder direction and feasibility

Build an independent, local-first desktop assistant with Cove's existing macOS notch, optional explicitly selected cloud intelligence, a complete website, and Free / $15 Pro / $25 Premium subscriptions. Aim to cover the publicly documented Astra capability families available at the September 2026 baseline, then improve the experience for Cove's chosen users. Major everyday capabilities should be free; paid tiers fund advanced workflows, greater capacity and support. Core safety and privacy controls belong in every tier.

This is a product ambition, not proof of frontier-model parity, a guaranteed date, or a claim to own OpenAI technology. Public descriptions cannot transfer proprietary model weights or intelligence. Local equivalents of hosted services need independent implementations. Some capabilities may remain cloud-only or unavailable on lower-end devices; disclose that instead of presenting hybrid operation as fully offline.

The founder wants the full public release after the agreed capability checklist is implemented and verified. Private testing can precede that release. Freeze a finite checklist after the May 2027 review; later competitor additions go into subsequent versions unless Aneesh changes scope. If a required item proves infeasible, record the gap and ask for a scope decision rather than quietly claiming completion.

## Phases and exit gates

Dates below are tentative sequencing windows, not delivery forecasts. They assume sustained engineering capacity, supported test hardware and a funding budget. A solo, part-time build can take substantially longer. Update estimates after R0 and each exit gate; do not compress verification to meet a date.

| Phase / tentative window | Work | Exit evidence |
| --- | --- | --- |
| R0 — May–June 2027 | Reaudit working code; recheck public Astra baseline and licenses; interview target users; select representative workflows; specify supported Mac hardware, privacy boundary and threat model. Preserve notch. | Signed-off finite capability checklist; reproducible baseline tasks; supported-device matrix; cost and staffing estimate. |
| R1 — July–September 2027 | Modular local/cloud inference; eligible Apple model support; licensed downloadable open-weight model path; streaming, image understanding where supported, typed tool calls; hardware-aware model selection. Begin website design, onboarding and usage-dashboard prototypes. | Local mode works with network denied; cloud requires explicit choice; model download/integrity/failure recovery tested; capability limits visible. |
| R2 — October–December 2027 | Reliable app/file/system tools; browser and screen observation/action loop; web research with sources; local file indexing/search; tool discovery and connector permissions; action previews, interruption, audit history and scoped execution. | End-to-end tasks verified on real devices, including denied permissions, misleading webpage instructions, failure recovery and cancelled actions. Small private pilot only if gates pass. |
| R3 — January–April 2028 | Coding and app-building workflows with isolated execution, patching, builds and tests; document/PDF/spreadsheet/slide creation with output inspection; Blender-specific workflows; image-generation integration with explicit local/cloud availability. | Outputs open in target apps and pass task-specific checks; no success reported solely from a model's assertion; dependencies and licenses recorded. |
| R4 — May–August 2028 | Editable local memory and project state; retrieval and context summarization; cache management; background jobs; async tools; live corrections; durable resume; resource-bounded multi-agent and programmatic tool coordination. | Crash/sleep/resume and cancellation tests pass; memory sources/deletion work; every agent inherits permission limits; no claim that jobs run while the device is off. Target 30–60 consenting private testers if recruitment succeeds. |
| R5 — September–December 2028 | Local speech recognition/synthesis, voice interruption and screen-assisted interaction; reviewed demonstration-to-workflow recording; personalization; Windows runtime and device testing. Refine notch and platform-specific accessibility. | Voice and Windows workflows measured on supported hardware; recording is opt-in; user can inspect a learned workflow before execution. Exact Windows surface requires founder review. |
| R6 — January–April 2029 | Release-quality website, demos, downloads, accounts, subscription billing, recovery and help; usage metering; model-refinement release cycle; signed/notarized packages where applicable, safe updates and rollback; accessibility/performance polish. | Billing test cases and spending caps pass; cloud cost model supports tiers; install/update/uninstall and account/data deletion verified; refined models beat baseline without unacceptable regressions. |
| R7 — May–August 2029 or later | Full checklist audit, security review, reliability fixes, comparative workflow evaluations, support readiness and staged public release. | Every launch-required item has test evidence or a founder-approved scope change; critical security issues resolved; honest availability matrix published. No public full-parity claim while required gaps remain. |

Start private testing, website work, evaluation and privacy engineering early; the phase that owns a completion gate is not the only phase allowed to work on it. The full scope points toward a conditional 2029-or-later release candidate. This is not evidence that every feature can be delivered in two years. A smaller public 2027–2028 release would require Aneesh to change the all-features release condition.

## Capability coverage register

This covers the major public model/API/tool families from the researched reference, not every API parameter, every OpenAI product, or private internals. Each family must become concrete tests in R0. “Equivalent” means an independently built user-facing outcome, not identical infrastructure or performance.

| Public capability family / Cove extension | Phase owner | Implementation boundary |
| --- | --- | --- |
| Conversation, streaming, instruction following, reasoning and structured outputs | R1 | Model-dependent quality; schemas and validation supplied by Cove. |
| Text/image inputs and screen understanding | R1–R2 | Select a compatible local vision model or explicitly opt-in cloud; no implied voice modality. |
| Adjustable reasoning, deeper-work and speed modes | R1, R4 | Expose controls the selected model actually supports; local presets are not Astra's proprietary pro/fast services. |
| Function calls, reusable skills, dynamic tool discovery | R2 | Typed registry, versioned skills, scoped permissions and integrity checks. |
| Computer/browser use and live research | R2 | Cove executes actions and verifies results; online research is an external data request even with local inference. |
| File search and retrieval | R2 | User-selected indexing scopes, exclusions, deletion and source links. |
| Coding, shell, patches, execution and data analysis | R3 | Isolated project access, dependency controls, explicit escalation and tests. |
| Documents and image generation | R3 | Separate parsers/renderers/generators; local availability depends on hardware and licensed models. |
| MCP, connectors and external services | R2–R3 | Per-service authentication and tool permissions; third-party services cannot be called offline. |
| Long context, compaction, persisted task state and caching | R4 | Own local state/retrieval; do not promise Astra's context size, opaque state format or accuracy. |
| Async tools, background inference/workflows and durable jobs | R4 | Application scheduler, result identity, retries, dependencies, cancellation and sleep recovery. |
| Mid-task steering | R4 | Apply corrections safely; stop and undo are separate operations. |
| Programmatic tools and multi-agent collaboration | R4 | Local orchestration with memory, compute, cost and permission budgets. |
| Batch work | R4 | Queued local jobs or separately selected cloud batch service; pricing is provider-specific. |
| Safety monitoring | R0–R7 | Independent action policy, injection tests, confirmations and audit; does not reproduce provider-internal monitoring. |
| Personal memory, demonstration learning, voice, notch and Windows | R4–R5 | Cove product extensions; not proof that Astra or its surrounding applications lack these. |
| Website, commercial tiers, account and credit experience | R1–R6 | Cove-owned product systems; independent design and implementation. |

## Local model improvement track

1. In R0–R1, compare commercially suitable open-weight candidates against Apple's available system model on actual target devices. Check weight redistribution, commercial use, derivative/adaptor distribution, attribution and dataset terms. Open-weight does not automatically mean unrestricted open source. Select specific models in 2027 rather than locking in today's options.
2. Build the evaluation set before training: representative Cove instructions, structured actions, clarifications, refusals, recovery, coding and selected vision tasks. Keep held-out tasks separate from training examples. Record task success, invalid actions, unsafe actions, user corrections, latency, peak memory and energy impact.
3. Improve prompts, tools, retrieval and execution first. If measurement identifies a trainable gap, use supervised examples and parameter-efficient fine-tuning where supported. Training examples should come from owned/licensed data and explicitly opted-in contributions; never silently upload personal memories or recordings. Any synthetic-data source needs applicable terms checked.
4. Run small training experiments during R2–R3 on suitable hardware; local training feasibility depends on model size, RAM and workload. Larger experiments may require separately budgeted compute and authorization. A model that runs on a Mac is not necessarily practical to train on that Mac.
5. During R4–R6, compare adapted and quantized candidates with the unmodified baseline, including privacy/safety regressions. Ship only measured improvements, with a model version, license disclosures and rollback. Preserve the ability to switch models.

“Cove Local, adapted from [base model]” is an honest possible outcome. Training a new GPT-5/GPT-6-class foundation model from scratch on a consumer Mac is not a credible assumption for this roadmap. Fine-tuning does not automatically create general intelligence parity. Apple system-model weights must not be assumed available for Cove to redistribute or train.

## Proposed tiers and credits

These allocations are proposals; the founder has set prices but has not approved final numeric limits. Set allowances after pilot measurements, not by guessing future API costs.

| Tier | Proposed access |
| --- | --- |
| Free — $0 | Useful local chat, writing, search, everyday desktop/browser tasks, basic documents and user-controlled memory on supported hardware; a limited advanced-workflow allowance. Cloud trial credits only if affordable. |
| Pro — $15/month | Higher advanced-workflow limits, longer jobs, scheduling, reusable workflow tools, larger managed project capacity and a capped cloud allowance. |
| Premium — $25/month | Highest supported workflow/concurrency limits, advanced workflow packs and specialist integrations, priority support and a larger capped cloud allowance. No unlimited frontier-cloud promise. |

Every tier includes mode visibility, permission controls, confirmation for consequential actions, stop, memory inspection/export/deletion and supported recovery. Existing private data must remain accessible/exportable after downgrade. Paid local capacity must respect device limits; money cannot create unavailable RAM or model capability.

Use two clear meters: local workflow allowance and cloud credits. Show included balance, reset date, per-task estimate, actual usage, provider/model and spending cap. Local runs consume user hardware; do not label them as purchased cloud tokens. Explain failure/cancellation charges before use, distinguish actual provider costs from Cove errors, and provide an appropriate refund policy. No automatic paid top-ups without consent. Familiar UX patterns are fine; retain Cove's own layout, assets, copy and brand.

## Privacy and safety acceptance criteria

- Local-only inference and selected personal memory must remain on-device; verify with network-denied tests and observed outbound traffic. Separate modes should identify offline operation, local reasoning with online services, and cloud inference. Never silently escalate to cloud.
- Show the destination and selected data before sensitive cloud/connector operations. Provide app/folder scopes, exclusions and credential redaction. Network requests may reveal queries, IP addresses or account identity even if the model runs locally.
- Encrypt sensitive stored state with appropriate key management; keep credentials in the operating-system credential store. Minimize logs and retention; make telemetry opt-in. Explain backup/export retention and deletion limits honestly.
- Memory and workflow recording require explicit controls: inspect, edit, forget, export and delete. No user-content training by default. Subscription checks must not secretly include task content.
- Treat web pages, files, tool results and plugins as untrusted input. Enforce permission boundaries outside the model and across all agents. Require confirmation for consequential external actions and destructive changes.
- Provide an immediate stop that prevents further actions, visible pending work and an audit trail. Undo only supported reversible operations; cloud steering or local cancellation cannot erase an already sent message.
- Review plugin supply chains, updates, local process access and connector tokens. Local storage alone does not guarantee safety. Commission independent security review before broad autonomous access ships.

## What “better” must mean

Choose target users and benchmark real workflows on fixed hardware against an available Astra-powered product/tool setup, identifying its version and configuration. Compare task completion, correction rate, time, output quality, interruptions, cost and privacy behavior. Publish sample sizes and limitations. A defensible goal is superior local privacy and everyday workflow experience for a defined audience; universal intelligence superiority is not established by this plan.

## Evidence and maintenance

Official model card and main guide rechecked 7 September 2026: [Astra model](https://developers.openai.com/api/docs/models/gpt-6-astra), [model/API guide](https://developers.openai.com/api/docs/guides/latest-model). The model card documents text/image input, text output and supported tools. The guide documents async tools, steering, adjustable reasoning, monitoring and existing orchestration/context features. These are not a downloadable local model release.

Detailed sourced baseline: [Astra/Cove comparison](../research/gpt-6-astra-cove-comparison.md). Founder decisions and source-review boundaries: [project context](../PROJECT_CONTEXT.md). No new runtime implementation or benchmark results are asserted here. Reverify APIs, licenses, hardware, security guidance and economics before implementation.
