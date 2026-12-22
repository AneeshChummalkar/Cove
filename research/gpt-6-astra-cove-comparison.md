# GPT-6 Astra and Cove: public capability reference

Reviewed 5 September 2026. This is a public-documentation review and source-level Cove comparison, not a benchmark, API integration, claim to know model internals, or exhaustive inventory of all OpenAI products. Documentation can change; recheck before implementation and in May 2027.

## Comparison boundaries

Astra is a model used with API features, hosted services, and application-provided tools. Cove is a desktop product with a local model and runtime. A capability documented for Astra plus tools does not mean the bare model contains a desktop application, Blender, voice pipeline, local filesystem, or persistent user memory. Availability in a particular app or account is separate from API documentation.

Legend: **Code** = present in reviewed Cove sources, not newly runtime-tested; **Partial** = narrower implementation; **Planned** = not established as working in this review; **Documented** = official API capability, not a benchmark result.

| Capability | Cove today | Astra with suitable tools | Cove ambition / evidence needed |
| --- | --- | --- | --- |
| Conversation and streamed replies | Code | Documented | Reliable, personal, concise responses |
| Reasoning, coding, research | Selected model determines quality; no comparative benchmark | Documented intended strengths | Benchmark real local models rather than promise parity |
| Local inference | Code: eligible Apple system-model Macs | Reviewed docs establish hosted API access, not local weights | Make supported hardware and offline behavior clear |
| Native notch presence and settings | Code | Application responsibility; no conclusion about every OpenAI UI | Preserve Cove's existing interface |
| Open apps and bounded Mac actions | Code | Possible through supplied tools | Verify results and hardware-specific failures |
| General desktop/screen operation | Planned beyond bounded commands | Documented computer-use integration | Permission-scoped observation/action loop |
| Autonomous app building and testing | Planned | Coding plus filesystem, shell, build and inspection tools | Isolated project workspace and real verification |
| Blender creation/editing | Planned | Requires working UI or app integration; no guarantee for arbitrary requests | App-specific integration and inspected output |
| Live information | Code: specific providers | Web search tool documented | Distinguish local inference from online data requests |
| Documents, spreadsheets, presentations | General artifact workflow not established | File/search/code tools can support workflows | Local parsers, renderers, output verification |
| Context | Partial: six in-memory conversation turns | Long context, persisted reasoning and compaction | Durable local project state with user controls |
| Long-term personal memory | Specification/planned | Application-level feature; context is not equivalent to memory | Editable, deletable, source-attributed local memory |
| Typed actions and permission checks | Code, bounded coverage | Structured outputs/tools; application still enforces access | Extend capability scopes and auditability |
| Background jobs and async tools | General job system planned | Documented async tool support | Job registry, timeouts, cancellation and recovery |
| Mid-task corrections | API steering not established | Documented WebSocket steering | Visible corrections and separate cancellation handling |
| Multiple cooperating agents | Planned | Documented API orchestration | Bound local RAM, concurrency and permissions |
| Voice | UI states/specifications; full pipeline not established | Astra model card is text/image input, text output | Separate local speech recognition and synthesis |
| Windows | Prototype/planned | Supplied environment determines OS access | A tested Windows runtime and local model path |
| Website, subscriptions, support | Website pages; production commerce not established | Product/business infrastructure is separate | Free / $15 / $25 plans, validated economics |

## Public Astra features and implications

### Model capability and modalities

The model reference lists reasoning, coding, research, computer use, and document work; text/image inputs and text output; a 1,050,000-token context and 128,000-token output limit. Supported effort levels are low, medium, high, xhigh, and max. It lists streaming, structured output and function calling, plus web/file search, image generation, code interpreter, shell, patching, skills, computer use, MCP and tool discovery. Image generation is a connected tool, not the model's native text-output modality. These limits are not promises of accuracy or hardware requirements for Cove.

Source: [Astra model reference](https://developers.openai.com/api/docs/models/gpt-6-astra).

### New controls and migration constraints

The main guide introduces async tools, live steering, changing reasoning effort without rewriting a cached prefix, and provider-side misalignment monitoring. It also identifies streaming, structured output, programmatic tools, orchestration, caching, persisted reasoning, compaction, and pro mode. It recommends explicit behavior instructions and proportionate verification. Astra tool calling requires Responses; `minimal`/`none` are not valid choices from the listed Astra efforts. The current Cove client uses `minimal`, so merely changing its model name would be insufficient. Review unsupported sampling parameters and cache configuration before any future hosted integration. The generic reasoning page describes pro-mode details primarily for GPT-5.6; reverify exact Astra compatibility instead of assuming every example transfers.

Sources: [Model guide](https://developers.openai.com/api/docs/guides/latest-model), [reasoning](https://developers.openai.com/api/docs/guides/reasoning).

### Computer use

An application supplies the execution environment and returns screenshots/results. The guide recommends a code-execution interface for Astra and also supports structured computer actions and existing custom UI tools. Persistent execution state and API conversation state are separate. Cove would need observation, execution limits, permissions, session ownership, and post-action checks. An API continuation cannot reconstruct a lost application session automatically. This makes a desktop runtime substantial engineering work even with a capable model.

Source: [Computer use](https://developers.openai.com/api/docs/guides/tools-computer-use).

### Async tools versus background inference

Async function/custom calls let the model continue while the application runs jobs; results must retain the original call identity. The application owns jobs, dependencies, timeout and error handling. Async does not apply to hosted built-ins or programmatic calls, and the guide warns against combining async tools with parallel tool calls in multi-agent mode. Background response generation is a separate service feature. A local Cove scheduler must also handle device sleep and termination; local jobs cannot keep computing on a powered-off machine.

Sources: [Async tools](https://developers.openai.com/api/docs/guides/async-tool-calling), [background mode](https://developers.openai.com/api/docs/guides/background).

### Steering and cancellation

WebSocket steering queues new user instructions and continues from the existing work. Acceptance does not mean the model already acted on a correction. Steering does not undo previous actions or cancel tools already running. Queued input is connection-scoped and recovery needs application records. For Cove, a user-visible stop mechanism and prevention of new actions after cancellation remain separate requirements.

Source: [Mid-turn steering](https://developers.openai.com/api/docs/guides/steering).

### Multi-agent and programmatic execution

API multi-agent support can coordinate subagents while application-owned functions still execute in the application. The guide documents transport-specific result handling, agent-attributed events and compatibility limits, including separate automatic compaction and no standalone compact endpoint in multi-agent mode. Programmatic tool calling uses hosted isolated JavaScript to coordinate enabled tools; it has no general direct filesystem/network/subprocess access. Client tools still need permission checks and correct result routing. These hosted features require independent local implementations for a fully local Cove.

Sources: [Multi-agent](https://developers.openai.com/api/docs/guides/responses-multi-agent), [programmatic tools](https://developers.openai.com/api/docs/guides/tools-programmatic-tool-calling).

### Context, caching and memory

Persisted reasoning and compaction carry task state across calls. Compaction emits opaque provider-specific state, not an editable user-memory database or transferable model intelligence. Caching reuses computation for matching prompt prefixes; it is not permanent memory. Cove should own readable task records and selective personal memory independently of any provider's context mechanism. Local-model context budgets must be measured separately.

Sources: [Compaction](https://developers.openai.com/api/docs/guides/compaction), [prompt caching](https://developers.openai.com/api/docs/guides/prompt-caching), [reasoning](https://developers.openai.com/api/docs/guides/reasoning).

### Provider monitoring

Misalignment monitoring may flag or block consequential work but does not undo prior actions. Coverage and stopping depend on request/context mechanisms. False positives and missed issues remain possible. Cove must enforce its own access checks before execution; local inference does not inherit OpenAI's monitoring service.

Source: [Misalignment monitoring](https://developers.openai.com/api/docs/guides/safety-checks/misalignment-monitoring).

## Can Astra build a better Cove?

It can assist development: architecture, code, tests, debugging, documentation and review. Successful implementation still requires clear scope, available tools, testing, hardware checks and user feedback. No reviewed evidence establishes that it can independently deliver the entire business or produce a local model superior to itself.

Cove could outperform a general assistant on selected workflows through tighter app integration, dependable offline behavior, lower interruption, useful context and a better interface. That is a testable product hypothesis. Neither an attractive UI nor an orchestrator implies superior general intelligence. Measure task success, correction rate, latency, user intervention, privacy behavior, battery cost and repeated use.

## Where Cove's vision can differ

These are product directions, not proven unique inventions or evidence that competitors cannot implement them:

1. An unobtrusive presence that moves between notch, contextual assistance and a larger workspace.
2. Useful reasoning and personal context retained on the user's own machine.
3. User-controlled memory with provenance, expiration and deletion.
4. Automation learned from an explicitly recorded demonstration, then reviewed before reuse.
5. Recoverable workflows with previews, interruption and an action history. Undo can only be promised for supported reversible operations.
6. Hardware-aware local operation across macOS and Windows, with honest capability limits.
7. A product centered on helping a person resume and finish real work with fewer interruptions.

All require validation. Holographic and physical interfaces remain a separate research horizon.

## Source-reviewed Cove evidence

- `native-notch-overlay/Sources/CoveNotchOverlay/main.swift`: native notch and presentation wiring.
- `native-notch-overlay/Sources/CoveNotchOverlay/Chat/ConversationViewModel.swift`: streaming and six-turn in-memory context.
- `native-notch-overlay/Sources/CoveNotchOverlay/Services/AIService.swift`: provider abstraction and local fallback boundary.
- `native-notch-overlay/Sources/CoveNotchOverlay/Services/OpenAIClient.swift`: current Responses text path; minimal effort setting.
- `native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/CoveLocalRuntime.swift`: Apple system model and structured local planning.
- `native-notch-overlay/LOCAL_AI.md`: local model contract and hardware constraints; historical prose about network answers must be read alongside newer live-information providers.
- `native-notch-overlay/Sources/CoveNotchOverlay/Tasks/PromptSubmissionCoordinator.swift`: deterministic routing and local-plan conversion.
- `native-notch-overlay/Sources/CoveNotchOverlay/Tasks/TaskExecutor.swift`: bounded actions, safety gate and result reporting.
- `docs/agent-memory.md`: explicitly a specification.
- `desktop/prototype/README.md`: explicitly simulated experience.

Review baseline: commit `015b254`. No new runtime tests or head-to-head measurements were performed. The requested memory update changes documentation only.
