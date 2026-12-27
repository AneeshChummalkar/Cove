# Task 03C Phase 3: deterministic capability matching

`ModelRouter` is a pure eligibility matcher consumed by the existing `ProviderFallbackService`. It does not rank quality, infer complex natural-language requirements, grant execution authority, or make model calls. Requirements come from the immutable request, with streaming added from the actual invocation mode. Existing intent classification and validated action planning remain separate.

## Evidence and candidates

`ModelCapabilityCatalog` describes the exposed adapter contract for registered settings model identifiers: text conversation, learned-knowledge responses through that text contract, and streaming. This is source evidence from the existing OpenAI, Claude, Gemini, Ollama and Apple text adapters and shared instructions, not measured answer quality or proof of remote model access. Unknown identifiers have no confirmed capabilities. Reasoning quality is unknown. Structured output and action planning are unsupported by this text-service path; Apple's existing guided planner is a separate validated path. Configured and effective model identifiers are both recorded, including Gemini's existing adapter mapping.

No cloud capacities are invented. The Apple token capacity is the existing `CoveLocalModelRegistry` declaration; this phase does not measure or update it. Byte counts from Phase 2 do not prove token fit. A trusted complete token requirement (including output reserve), scoped to the exact provider and effective model, can be compared against that model's declared capacity; counts are never reused across different model tokenizers; otherwise compatibility is explicitly unknown and runtime overflow is still possible. Selected-context metadata is retained and its input byte accounting checked for consistency.

## Policy and runtime

The preferred configured model wins when eligible. Otherwise eligible authorized models are considered in the existing fixed fallback order. Decisions record requirements, confirmed capabilities, configuration/credential facts, privacy eligibility, context status, availability observations, rejections, fallback candidates and limitations. Unknown availability permits a provisional text attempt; it is never reported as available.

Authorization uses the existing request and context policies plus the service's captured cloud grants. Credentials are not consent. Local selections remain restricted to their selected provider. Unknown-provenance and private context cannot cross into cloud requests. The selected destination is checked again before dispatch. No new streaming fallback is enabled.

Configuration, credentials and model preferences are frozen. Availability is separate and refreshed immediately before dispatch. The factory uses the existing Apple runtime availability method; cloud and Ollama states remain unknown without a verified observation. No paid cloud probes or new Ollama endpoint probes are added. Adapters still handle actual connection, authentication and model errors. Cancellation stops checks and fallback.

The service exposes the latest immutable routing decision and separate dispatch-time availability observations. These snapshots contain model/policy metadata, not prompts, context text or credentials. No durable history is added.

## Limitations and manual checks

This is deterministic adapter capability matching, not production-grade intelligent routing. Existing ordinary conversations continue to request conversation capability; natural-language complexity inference belongs outside this phase. Runtime access can fail after the last check. Tokenization and model capacity discovery are not implemented. No within-provider model substitution, quality rankings, provider health cache, Settings redesign, document ingestion or voice features are added.

Manual validation should cover each authorized configured provider/model, explicit cloud refusal without consent, local-only requests with the local runtime unavailable, unsupported typed requirements, unavailable Ollama, ordinary general-knowledge answers, and existing action/confirmation/capsule recovery workflows. Check routing metadata without logging private request bodies or credentials.

## Phase 4 / Phase 5 closure

The eligibility router and immutable request contract remain unchanged. Nonstream fallback still makes one finite pass through independently eligible destinations under one deadline. Dispatch now checks the same deadline again after availability. Streaming never falls back, even before its first partial. Partial output is provisional: remote adapters must observe successful terminal evidence before returning a complete result; failed, interrupted, refused, truncated or empty streams cannot become successful history. Per-invocation cancellation/terminal gates and the existing conversation request/session/generation ownership prevent late presentation updates. The local runtime rejects overlapping inference while an earlier operation still owns its resource, without a queue or global scheduler.

A local planning handoff now retains the original explicitly local settings snapshot and original deadline, preventing a Settings change while planning from moving that submission to cloud inference. Planning cancellation and timeout recover without starting conversation.

Settings tests use a selected-only typed request with frozen authorization and one captured deadline. Diagnostics retain known categories and safe metadata without raw error descriptions or generated text. The developer reports all six Phase 3 manual checks and seven subsequent integration checks passed; that report is distinct from independent automated or release-artifact evidence. See the [integration and closure audit](task-03c-integration-and-diagnostics.md#phase-4--phase-5-closure-audit-continuation) for requirement matrices, repairs, tests, validation results and remaining release gates. Task 03D, voice, persistent memory and orchestration were not started.
