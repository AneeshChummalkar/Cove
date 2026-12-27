# Task 03C integration and diagnostics

Engineering review: 25 December 2026. Implementation and deterministic automated verification are complete for the scope described below. UI, distribution, and device-matrix validation remain separate release gates.

## Repository safety and initial state

Repository: `/Users/aneeshchummalkar/Developer/Cove`. Branch: `fix/capsule-lighting-sync`. HEAD: `c996e1a Complete Task 03B verified execution`; branch initially matched its origin tracking branch. Initial diff: eight tracked files, 298 insertions / 162 deletions, plus ten untracked files. No branch switch, stash, reset, clean, staging, commit, or push was performed. All initial files remain present. Existing changes were extended in place.

Initially modified tracked files, relative to `native-notch-overlay/`:

- `Sources/CoveNotchOverlay/Chat/ConversationViewModel.swift`
- `Sources/CoveNotchOverlay/LocalAI/CoveLocalRuntime.swift`
- `Sources/CoveNotchOverlay/Services/{AIService,GeminiClient,OpenAIClient}.swift`
- `Sources/CoveNotchOverlay/Settings/SettingsStore.swift`
- `Sources/CoveNotchOverlay/Settings/Sections/AIViewController.swift`
- `Tests/CoveNotchOverlayTests/AIProviderTests.swift`

Initially untracked files:

- `docs/task-03c-model-routing.md`
- `native-notch-overlay/Sources/CoveNotchOverlay/Chat/{ContextSelector,SessionContextStore}.swift`
- `native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/LocalModelDiagnostics.swift`
- `native-notch-overlay/Sources/CoveNotchOverlay/Services/{ModelRequest,ModelRouter}.swift`
- `native-notch-overlay/Tests/CoveNotchOverlayTests/{ContextSelectionTests,GeneralKnowledgeRoutingTests,ModelRoutingTests,RequestPrivacyTests}.swift`

Git's configured fsmonitor initially reported an IPC error. Subsequent read-only checks used `git -c core.fsmonitor=false`; repository configuration was not changed. The first sandboxed test invocation could not write Xcode's compiler cache; the same baseline suite succeeded with sandbox escalation.

## Findings and repairs

1. The reported zero-match diagnostic search is not reproducible in this starting tree. The file already defined diagnostics, and both `CoveLocalRuntime` and Settings referenced them. SwiftPM automatically includes source files under its target directory; compilation and tests confirm inclusion. The earlier search's exact circumstances cannot be established.
2. Ordinary conversation presentation discarded `LocalModelFailure` explanations. It now displays the fixed, actionable category message.
3. An unknown Apple availability condition was mislabeled as a missing framework; a build without the framework was mislabeled as an unsupported OS. These now have distinct model-unknown and framework-unavailable outcomes.
4. The existing classifier handled macOS 26 and 27 errors but lacked deterministic coverage. It now also maps current `GeneratedContent.ParsingError`, `DecodingError`, explicit invalid service responses, and transport timeout evidence. Known session error cases are matched explicitly; future cases stay unknown. New SDK symbols are compiler-gated as well as OS-gated.
5. Request deadlines were checked before dispatch only. A cooperative structured-task deadline now covers routing, availability checks, generation and fallback. Expired requests cannot dispatch or succeed late. Stream forwarding rejects expired updates. Ordinary factory requests and Settings tests use 45 seconds, matching existing cloud request timeouts; no timeout increase was introduced.
6. Direct typed requests could omit context-selection metadata and bypass the 12,000-byte dispatch budget. Dispatch now independently enforces the complete input plus system-instruction byte bound.
7. Stream callbacks relied on the callback task's cancellation flag, which does not identify the original request when a provider calls back from another task. Conversation callbacks now also require the active request ID. Clearing session context cancels the presentation and invalidates callbacks. The request carries the captured context cancellation generation.
8. Typed local/service/URL cancellation now recovers to idle without a failure capsule or successful history entry. Local runtime operations check cancellation around execution and classify failures at the runtime boundary, including injected adapters. Failed partial responses stay out of history.
9. Provider and transport errors could expose arbitrary returned text through diagnostics. Gemini retains known status codes and fixed explanations, without arbitrary API messages, decoding descriptions or transport descriptions. OpenAI errors, shared HTTP mappings and Claude streaming errors likewise omit arbitrary error content. Tests assert synthetic private values do not appear in errors or logs. One existing Gemini assertion was strengthened to expect a safe model-not-found diagnostic and reject the raw API message.
10. Settings already used a selected-provider-only service and actual generation. That design is retained. The connection task is now retained and cancelled when the settings section disappears; cancelled tasks cannot display stale alerts. Unknown connection errors use a fixed explanation.

## Runtime and diagnostic architecture

`SystemLanguageModel.default.availability` determines device/settings/assets readiness. It does not establish generation success. Runtime entry points enforce readiness and cancellation. Each production text, stream or planning operation creates a fresh session, avoiding shared-session transcript mutation. Actor reentrancy can still allow separate sessions to run concurrently; system contention/rate limits are reported, not hidden.

The SDK's session constructors used here are nonthrowing. There is no documented constructor exception to fabricate. `sessionInitialization` is a stage-based classification for an explicitly identified initialization failure, deterministically tested with injection; it is not claimed as an observed Apple failure. Unknown generation errors remain unknown and do not imply unsupported hardware.

The runtime does not prewarm. Prewarming is an optional latency optimization, not a readiness or generation test; adding prewarming to a just-created session is not required for correctness. No prewarm success claim or performance claim is made.

`LocalModelDiagnostics` maps actual framework errors into stable categories and fixed user messages. Cancellation stays `CancellationError` at execution boundaries. Safe diagnostic metadata comprises stage, category, error type and numeric code. Framework debug descriptions, refusal explanations, raw generated content, NSError userInfo, prompts and credentials are excluded.

Supported evidence includes OS/framework absence, Apple's device-not-eligible/settings-disabled/model-not-ready states, assets errors, context overflow, guardrail violations, refusal, session conflicts, rate limiting, unsupported language/operation, parsing/decoding failure, explicit empty output, timeout and unknown error. Every deterministic mapping is covered; genuine hardware states are simulated in unit tests.

SDK review used Apple Swift 6.4.4 and the installed macOS 27.3 SDK. Package deployment remains macOS 13; binary `LC_BUILD_VERSION` reports minimum 13.0. Local inference and registry minimum remain macOS 26. `otool -L` confirms Foundation Models is weak-linked. The repository has no tracked Xcode project, entitlement file or app packaging script for this executable. The inspected debug binary has `get-task-allow`; this does not establish release signing, sandbox entitlements, notarization or distribution compatibility.

Official references checked during the audit:

- [Apple generation error migration](https://developer.apple.com/documentation/foundationmodels/languagemodelsession/generationerror): Xcode 27 builds use newer error types; deployment to 26 still requires legacy handling.
- [Apple session errors](https://developer.apple.com/documentation/foundationmodels/languagemodelsession/error): concurrent requests and transcript mutation.
- [Apple generated-content parsing errors](https://developer.apple.com/documentation/foundationmodels/generatedcontent/parsingerror).
- [macOS 26 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-26-release-notes): prewarming is a latency optimization.

## Connection-test semantics

Settings saves the selected credential, freezes provider configuration, and constructs `makeSelectedService` with fallback disabled. It sends only the fixed `Reply with OK.` prompt through the same `ModelRequest`, authorization, routing, byte-budget and deadline boundary used by ordinary generation. A nonempty result is required. Credentials alone never establish success.

For Cove Local, `LocalConnectionTester` first reports availability, then invokes that selected service for actual on-device generation. Reports separately identify availability passing, generation succeeding, and typed failure. If availability fails, generation is not attempted. A generation failure after successful availability is explicitly described as such. Unit tests cover both outcomes, empty output, cancellation, typed failures and successful recovery. No background paid probes were added.

## Preserved privacy and context guarantees

Frozen provider/model/credential/grant snapshots remain in use. Credentials and fallback configuration do not grant consent. Both request policy and service grants must permit each cloud destination. Context provenance and per-item restrictions are rechecked before dispatch/fallback. Local selections cannot reach another provider. Unknown provenance is cloud-ineligible. Derived answers inherit the intersection of input permissions.

Only complete successful eligible turns are appended by the conversation lifecycle. Default storage stays six turns / 48,000 UTF-8 bytes. Selection stays 12,000 bytes including instructions, renders the current message exactly, omits irrelevant/budget-excluded whole turns with metadata, and explicitly rejects oversized current messages or relevant context forbidden to the selected destination. Byte counts never establish token fit. Routing reports unknown access/capabilities honestly; no model-quality benchmark or remote model availability is invented.

## Files changed in this pass

Extended initial files: `ConversationViewModel.swift`, `CoveLocalRuntime.swift`, `LocalModelDiagnostics.swift`, `AIService.swift`, `GeminiClient.swift`, `OpenAIClient.swift`, `AIViewController.swift`, `AIProviderTests.swift`, `ContextSelectionTests.swift`, `RequestPrivacyTests.swift`.

Additional tracked files edited: `LocalInferenceRuntime.swift` (distinct framework-unavailable reason), `ClaudeClient.swift` (safe streaming error).

New files: this report, `LocalModelDiagnosticsTests.swift`, `ModelRequestReliabilityTests.swift`, `ConversationRecoveryTests.swift`. Other initial uncommitted files were preserved without rewriting them. Package configuration and model preferences were not changed.

## Automated evidence

Commands use `--package-path native-notch-overlay` from the repository root.

| Check | Result |
| --- | --- |
| Initial uncommitted-tree baseline: `swift test` | 290 tests, 7 skipped, 0 failures |
| Final targeted diagnostics/privacy/routing/context/providers/lifecycle/lighting run | 126 tests, 1 opt-in skip, 0 failures |
| Final complete `swift test` | 310 tests, 8 skipped, 0 failures |
| `swift build` | Passed |
| `xcrun swiftc -frontend -parse` across all source/test Swift files | 112 files passed |
| Compiler diagnostics in final targeted/full logs | No warnings or errors |
| `git -c core.fsmonitor=false diff --check` | Passed |
| Binary linkage / minimum OS / debug entitlements inspection | Completed; observations above |

Twenty tests were added: eight diagnostic tests (including constructed legacy/current SDK errors, injected actual runtime entry points, and an opt-in real connection test), five deadline/error-safety tests, four conversation recovery tests, two context/selected-connection tests, and one Gemini error-redaction test. Existing privacy, provenance, fallback, capability, uncertainty, execution/confirmation, capsule and context tests remain enabled.

Logs: `/tmp/cove03c-baseline.log`, `/tmp/cove03c-targeted-final.log`, `/tmp/cove03c-full-final.log`, `/tmp/cove03c-build-final.log`, `/tmp/cove03c-parse.log`. The full suite's eight skips are the new opt-in local connection test and the existing local inference/identity, live currency/market/weather and real app launch/Spotify tests. No intermittent failures were observed.

## Real local smoke tests

Two additional automated tests explicitly exercised the installed Apple model on this host with fixed nonsensitive prompts and no cloud grants:

- `COVE_RUN_LOCAL_AI_TESTS=1 swift test --package-path native-notch-overlay --filter CoveLocalTests.testLiveCoveLocalInferenceWhenExplicitlyEnabled`: passed; actual streaming returned `Ready.`. A single sample measured first text at 2.797 seconds and total generation at 2.797 seconds. This is an observation, not a performance guarantee.
- `COVE_RUN_LOCAL_AI_TESTS=1 swift test --package-path native-notch-overlay --filter LocalModelDiagnosticsTests.testLiveSelectedLocalConnectionWhenExplicitlyEnabled`: passed; the exact `makeSelectedService` + `LocalConnectionTester` path reported availability passing and actual nonempty on-device generation succeeding. Test duration was 2.449 seconds.

Logs: `/tmp/cove03c-live-local.log`, `/tmp/cove03c-live-connection.log`. These are hardware-backed automated checks on this host, not manual Settings-button or notch interaction checks. No cloud credentials or private conversation content were used.

## Limits and manual release checks

Structured-task timeout cancellation is cooperative. An Apple/third-party operation that ignores cancellation can delay teardown; Cove rejects its late result but cannot forcibly terminate Apple's inference process. The new tests cover cooperative cancellation and late returns after ignored cancellation, not a permanently hung OS operation.

Only the installed SDK/toolchain was compiled, and only this host's ready-model generation paths were exercised live. Older SDK builds, macOS 13–25 launch compatibility, Intel/unsupported devices, Apple Intelligence disabled/downloading states, and release packaging remain unverified on physical devices. Error construction and dependency injection do not prove those hardware conditions were reproduced. No external cloud requests or credential validation were performed.

Required manual checks:

1. In the running app on an eligible Mac with ready assets, select Cove Local and use Test Connection. Verify the report states actual generation success only after a nonempty result; test an ordinary streamed conversation and a follow-up.
2. Repeat with Apple Intelligence disabled and with assets unavailable/downloading where reproducible. Confirm actionable failure, no cloud transmission and recovery after readiness returns.
3. Cancel/replace an active local request; leave/reopen Settings during a connection test. Confirm no stale capsule, alert or successful history turn, then run a valid subsequent request.
4. With suitable long input, verify actual Apple context overflow, guardrail/refusal and available contention/rate-limit conditions. Do not force or claim irreproducible framework states; deterministic tests cover their mapping.
5. For each cloud provider with authorized credentials, test success, invalid credentials and nonempty validation; disable its explicit grant and confirm no request dispatch. Test permitted fallback and context-restricted rejection. These are deliberate provider tests, not automatic paid probes.
6. Verify existing app/file actions, confirmation controls, capsule recovery and notch presentation on the real desktop; the opt-in integration tests remain separate.
7. Test a properly signed release bundle on the supported OS/device matrix, including an older OS without Foundation Models. Inspect final release entitlements and network behavior. Weak linkage alone does not establish launch compatibility.

## Final Git state

Branch and HEAD remain `fix/capsule-lighting-sync` / `c996e1a`. Nothing staged, committed or pushed. Exact final `git status --short` (fsmonitor disabled for this read only):

```text
 M native-notch-overlay/Sources/CoveNotchOverlay/Chat/ConversationViewModel.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/CoveLocalRuntime.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/LocalInferenceRuntime.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/AIService.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/ClaudeClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/GeminiClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/OpenAIClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Settings/Sections/AIViewController.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Settings/SettingsStore.swift
 M native-notch-overlay/Tests/CoveNotchOverlayTests/AIProviderTests.swift
?? docs/task-03c-integration-and-diagnostics.md
?? docs/task-03c-model-routing.md
?? native-notch-overlay/Sources/CoveNotchOverlay/Chat/ContextSelector.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Chat/SessionContextStore.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/LocalModelDiagnostics.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Services/ModelRequest.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Services/ModelRouter.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ContextSelectionTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ConversationRecoveryTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/GeneralKnowledgeRoutingTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/LocalModelDiagnosticsTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ModelRequestReliabilityTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ModelRoutingTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/RequestPrivacyTests.swift
```

## Phase 4 / Phase 5 closure audit (continuation)

This continuation started on the same branch/HEAD with 10 modified tracked files and 14 untracked files. Fresh baseline: 310 tests, 8 opt-in skips, zero failures; build passed. Prior work was preserved. The developer reports that all six original Phase 3 checks and all seven integration checks passed (13 total). These are developer-reported manual results, not independent Codex UI or release validation. Earlier manual-check lists above are historical; this section records the later report and independent evidence separately.

### Initial requirement matrix

| Phase 4 requirement | Initial classification | Inspection evidence / gap |
| --- | --- | --- |
| Frozen preferences/configuration/credentials within model requests | Already satisfied | FrozenProviderSettings and equality admission |
| Local planning-to-conversation provider snapshot and deadline | Missing | The handoff recaptured mutable Settings and started a fresh conversation deadline |
| Independent authorization, privacy, provenance and per-item restrictions for fallback | Already satisfied | ModelRouter eligibility and dispatch policy checks |
| Capabilities and availability uncertainty | Already satisfied | Declared profiles, unknown limitations, dispatch recheck |
| Input byte budget and immutable current message | Already satisfied | ContextSelector and independent dispatch bound |
| Bounded fallback / no local-to-cloud / no cancellation fallback | Already satisfied | Finite candidate list, local boundary, cancellation propagation |
| Single deadline across attempts | Partially satisfied | Shared deadline exists; add deterministic expiry coverage around availability/fallback |
| Conservative partial-stream fallback | Already satisfied | No streaming fallback, even before first output |
| Only complete streams count as success | Missing | Remote adapters accept nonempty EOF without terminal evidence |
| Stream ownership after request replacement | Already satisfied | Active request ID checks |
| Stream ownership after terminal outcome/cancellation from another task | Partially satisfied | Retained callback can outlive same request; no dispatch-lifetime gate |
| Explicit session/generation ownership | Partially satisfied | Captured but not checked by each callback |
| Local inference concurrency bound | Missing | Actor awaits allow unlimited separate model sessions |
| Successful history and six-turn / 48,000-byte limits | Already satisfied | Append after successful nonempty result; upstream false stream success remains a gap |
| Desktop executor verification and capsule geometry | Already satisfied for this scope | Existing execution evidence and presentation paths; no changes required |

| Phase 5 requirement | Initial classification | Inspection evidence / gap |
| --- | --- | --- |
| Local OS/framework/device/settings/assets/unknown availability | Already satisfied | LocalModelDiagnostics mappings and SDK-error tests |
| Local overflow/guardrail/refusal/session/rate/timeout/cancellation/decoding/empty/unknown | Already satisfied | Typed runtime boundary and fixed diagnostic messages |
| Cloud authentication/privacy/capability/overflow/timeout/cancellation/decoding/empty | Already satisfied with an exception | OpenAI streaming empty output is incorrectly requestFailed |
| Cloud rate limit vs transport vs unknown vs configuration | Partially satisfied | Several known boundaries collapse into unavailable |
| Diagnostic redaction | Partially satisfied | Most boundaries are fixed; Gemini cancellation still forwards localizedDescription |
| Availability vs generation and acceptance vs execution | Already satisfied | Local connection report and Task 03B verification evidence |
| Selected-only, authorized, fixed-prompt connection test | Already satisfied | makeSelectedService disables fallback |
| Settings section-disappearance cancellation | Already satisfied, coverage missing | Retained task cancelled in viewWillDisappear; needs deterministic lifecycle test |
| Whole connection-test deadline including local availability | Partially satisfied | LocalConnectionTester starts timeout only after availability |
| Background paid probes | Not applicable | None present or required |
| Real device-state and release compatibility matrix | Unverified independently | Developer reports checks passed; no new release artifact inspection implied |

### Lifecycle trace and existing behavior retained

The native submission coordinator cancels superseded planning/execution/presentation, uses deterministic task routing and existing safety/verification controls, then routes conversation through local planning when selected. Conversation capture freezes provider/model/credential/grant settings, session ID, request ID, context generation and one deadline. ContextSelector prepares whole eligible turns and records byte accounting and omissions. ModelRequest carries those immutable inputs; ModelRouter evaluates configuration, provider-specific consent, provenance, per-item restrictions, declared capabilities, availability and context compatibility. ProviderFallbackService refreshes dispatch availability, checks cancellation/deadline again, then invokes the selected frozen adapter. Streaming is provisional presentation; only a successful completed nonempty result reaches history. Failure or cancellation leads to the existing transient recovery path. History remains six turns / 48,000 UTF-8 bytes, and dispatch independently enforces 12,000 input bytes including instructions. No byte-to-token conversion was added.

Nonstream fallback is a finite pass through the existing eligible candidate order, with independent eligibility and remaining-deadline checks. Cancellation and expired deadlines cannot start another attempt. Relevant private/unknown-provenance context cannot be removed to make a cloud request eligible. No credential, fallback preference or availability observation grants consent. Streaming fallback remains disabled before and after the first partial. Failed/empty/truncated stream output is replaced by the existing failure presentation, never mixed with another provider's answer or appended as a successful turn.

Task 03B executor evidence and verification remain separate from model/provider acceptance. The existing task coordinator, confirmation controls, dependent-plan semantics, calculator, app/file/system operations, live information and capsule geometry/lighting were not rewritten. Architecture diagrams and the older implementation roadmap are specifications/plans, not implemented-feature evidence. The post-freeze roadmap remains a proposal and the product expansion freeze remains in effect.

### Defects and exact closure repairs

- **Terminal evidence was missing:** OpenAI, Claude, Gemini and Ollama streaming adapters formerly returned any nonempty accumulated text on clean EOF. They now require `response.completed`, `message_stop`, a successful `finishReason`, and `done: true`, respectively. Known failed/incomplete/truncated/refused/safety terminal events fail explicitly. Text after successful terminal evidence is ignored. Explicit incomplete termination on nonstream responses is also rejected. A complete response with no text is distinct from an interrupted response. Existing success fixtures now include real protocol terminal evidence; successful response assertions remain intact.
- **Local planning could change the request destination:** the coordinator formerly recaptured Settings after awaiting a local plan. A Settings change could therefore move that original local submission to an authorized cloud provider. The coordinator now captures an explicitly local FrozenProviderSettings snapshot and one 45-second deadline before planning, reuses the same deadline helper for the typed plan result, and passes the original snapshot/deadline into the existing conversation path. The deadline helper was generalized to Sendable results rather than duplicated. Planning cancellation also clears the capsule without a failure presentation. Controlled tests change Settings while a plan is held and prove the handoff stays local with the original deadline; expired planning cannot dispatch conversation.
- **Same-request callbacks outlived their operation:** a per-invocation synchronized stream gate now closes on return, failure or parent cancellation, including when the provider calls back from another task. It stores only an open/closed flag, not response text. The conversation callback additionally checks the captured request ID, session ID, context generation, active generation scope and deadline. Its scope closes as soon as generation returns/throws; duplicate/empty visible snapshots are suppressed. Replacement protections remain in place.
- **Deadline checks had an await gap:** dispatch now rechecks the same deadline after availability and before adapter creation. An injected `now` function allows deterministic expiry tests without sleeping. No fallback attempt resets the deadline and the default remains 45 seconds.
- **Connection availability was outside the timeout:** LocalConnectionTester now bounds availability and generation together. Reports distinguish an attempted generation from a deadline preventing generation after availability. Settings constructs the selected-only typed ModelRequest from the same frozen settings and passes the same deadline through its test task, local readiness/generation check and service. Disappearance cancels/invalidate its test ID; stale tasks cannot clear a newer task or show an alert. Internal injectable service/alert seams exercise the real controller lifecycle without a network call or modal dialog. Settings layout/navigation were retained.
- **Actor reentrancy admitted unbounded local sessions:** the shared CoveLocalRuntime now admits one inference operation at a time across text, streaming and planning, failing overlap with typed `sessionBusy` at the correct stage. Readiness queries remain independent. There is no queue, global scheduler, retry or serialization of cloud/Ollama/executor work. Controlled held-backend tests establish the overlap scenario and prove admission is not released until an underlying cancelled operation actually returns. Cancellation is checked again after readiness, before dispatch. Failure/cancellation release admission reliably when the operation exits.
- **Cloud failure evidence was collapsed:** existing AIServiceError categories now distinguish provider configuration, HTTP rate limiting, known transport failure, unclassified failure and incomplete output, with fixed actionable messages. Authentication, privacy, unsupported capabilities, overflow, cancellation, timeout, parsing/decoding, empty output, provider unavailability, guardrail and refusal remain distinct where supported by actual evidence. A generic Ollama error no longer asserts that a model is missing or its process stopped. An unrecognized Apple availability reason now retains the same unknown-condition message through the factory and direct diagnostic paths.
- **Two Gemini description leaks remained:** cancellation forwarded a transport localizedDescription, and nonstream decoding appended a decoding localizedDescription. Both now use fixed text; safe numeric transport/status metadata remains available. Opt-in local benchmark/identity tests no longer print raw generated content on success or assertion failure. No API key, header, arbitrary provider body, private prompt/conversation, raw generated content, NSError userInfo or framework debug/refusal text is added to diagnostics.

Official protocol references checked during this continuation: [OpenAI stream lifecycle](https://developers.openai.com/api/docs/guides/streaming-responses), [Claude streaming](https://platform.claude.com/docs/en/build-with-claude/streaming), [Claude stop reasons](https://platform.claude.com/docs/en/build-with-claude/handling-stop-reasons), [Gemini finish reasons](https://ai.google.dev/api/generate-content#FinishReason), and [Ollama chat termination](https://docs.ollama.com/api/chat). No provider/model identifiers or paid availability probes were added.

### Final requirement matrix

| Requirement group | Final classification | Evidence |
| --- | --- | --- |
| Frozen settings, independent fallback eligibility, explicit provider consent and local/context boundaries | Already satisfied and regression-tested | Existing RequestPrivacyTests, ModelRoutingTests, ContextSelectionTests and provider fallback tests |
| Single deadline, no cancellation/expiry fallback, no indefinite retry | Satisfied after repairs; automated-tested | Phase4 controlled clock/continuation tests plus ModelRequestReliabilityTests |
| Local planning handoff retains the original local snapshot/deadline and handles cancellation | Satisfied after repair; automated-tested | Three LocalPlanningHandoffReliabilityTests |
| Partial failure before/after first output and conservative no-stream-fallback policy | Already satisfied; additional regression-tested coverage | Phase4 and provider fixtures |
| Terminal completeness, empty output, late provider output | Satisfied after repairs; automated-tested | All four adapters' terminal/EOF/truncation/empty fixtures |
| Request/session/generation/presentation stream ownership | Satisfied after repairs; automated-tested | Same-request terminal callbacks, foreign-task cancellation, expiry, replacement and clear-context tests |
| Local overlap bounded without global orchestration | Satisfied after repair; automated-tested | Three controlled LocalConcurrencyReliabilityTests |
| Successful history, retention, byte limits, message integrity and derived permissions | Already satisfied; upstream terminal gap repaired and regression-tested | Existing context tests and conversation recovery/history assertions |
| Local failure categories, unknown availability and safe metadata | Already satisfied; unknown factory message made consistent | Actual SDK-error construction and runtime-injection diagnostics tests |
| Configuration/authentication/privacy/capability/overflow/rate/timeout/cancellation/guardrail/refusal/decoding/empty/transport/unknown/incomplete failures | Satisfied where evidenced; automated-tested | Typed adapter mappings, Phase5DiagnosticsTests and provider fixtures |
| Redaction and generation-vs-availability/execution truthfulness | Satisfied after repairs; automated-tested/source-reviewed | Gemini secret fixtures, safe local metadata, connection reports and preserved executor evidence |
| Selected-only authorized connection test, nonempty generation, one deadline and disappearance/stale-alert recovery | Satisfied after repairs; automated-tested | Factory privacy tests and actual AIViewController lifecycle/typed-request tests |
| Background paid probing, new scheduler or expanded product capabilities | Not applicable | None introduced |
| Physical reproduction of every framework/device state; signed/notarized release/OS-device matrix | Unverified independently | Developer reports all 13 manual checks passed; no artifact matrix or release signing evidence supplied to this continuation |

### Files and regression coverage in this continuation

Production files extended: `Chat/ConversationViewModel.swift`; `LocalAI/{CoveLocalRuntime,LocalInferenceRuntime,LocalModelDiagnostics}.swift`; `Services/{AIService,ModelRequest,OpenAIClient,ClaudeClient,GeminiClient,OllamaClient}.swift`; `Settings/Sections/AIViewController.swift`; `Tasks/PromptSubmissionCoordinator.swift`.

Tests extended: `AIProviderTests.swift`, `CoveLocalTests.swift`, `RequestPrivacyTests.swift` (the existing Ollama stream fixture now marks its terminal response). New files: `Phase4ReliabilityTests.swift` and `Phase5DiagnosticsTests.swift`. Both are included automatically by the existing SwiftPM test target. Documentation extended: this report and `task-03c-model-routing.md`. No new production file, dependency, router, request contract, context store or diagnostic subsystem was created. Package.swift, SettingsStore and user model preferences were not changed in this continuation.

Twenty-six deterministic tests were added: nine Phase4ReliabilityTests, three LocalConcurrencyReliabilityTests, three LocalPlanningHandoffReliabilityTests, five Phase5DiagnosticsTests and six provider terminal/redaction tests. Existing assertions about successful output, fallback attempts, privacy and execution behavior remain. Exact diagnostic expectations were updated for newly distinct evidence-based categories and conservative wording; success fixtures were completed rather than assertions relaxed.

During implementation, compilation caught an inferred closure missing its MainActor annotation and an escaping closure requiring explicit `self`; both were corrected. One intermediate full-suite run failed only the old exact Ollama "isn't running" string assertion; it now checks the conservative unavailable explanation and retains its selected-only attempt assertion. No timing failure was hidden by rerunning until success.

### Final validation and evidence — 26 December 2026

The task was resumed from the in-progress Phase 4/5 tree on 26 December: the same repository, branch and HEAD, now with 13 modified tracked files and 16 untracked files. That difference from the original 10/14 inventory consists of the authorized work described above, not a branch change or unrelated work. Current code was revalidated before further documentation changes. The original 310-test baseline was measured earlier in this continuation; it was not reconstructed by reverting the tree. Prior `/tmp` logs are ephemeral; the current results below have fresh logs.

| Current check | Observed result |
| --- | --- |
| Full Swift suite | **336 tests, 8 opt-in skips, 0 failures** |
| Targeted Phase 4/5, handoff, provider, privacy, context, routing, conversation, executor, confirmation/presentation and lighting coverage | **200 tests, 3 local opt-in skips, 0 failures** |
| `swift build --package-path native-notch-overlay` | **Passed** |
| Swift parser validation | **114 source/test files passed** |
| Real Apple streaming and selected-local connection smoke tests, explicitly enabled separately | **2 tests passed, 0 skips, 0 failures** |
| Final targeted/full/build/parser diagnostics | **No compiler warnings or errors** |
| `git -c core.fsmonitor=false diff --check` | **Passed** |
| Staged diff | **Empty** |

Commands and fresh logs:

- `swift test --package-path native-notch-overlay` → `/tmp/cove03c-closure-full-final.log`.
- Targeted `swift test --package-path native-notch-overlay --filter ...` selecting the Phase4, Phase5, local concurrency/handoff, provider/privacy/context/routing, conversation, structured-action/execution/presentation and lighting suites → `/tmp/cove03c-closure-targeted-final.log`.
- `swift build --package-path native-notch-overlay` → `/tmp/cove03c-closure-build-final.log`.
- `xcrun swiftc -frontend -parse` over all Swift source/test paths → `/tmp/cove03c-closure-parse-final.log`.
- `COVE_RUN_LOCAL_AI_TESTS=1 swift test --package-path native-notch-overlay --filter 'CoveLocalTests.testLiveCoveLocalInferenceWhenExplicitlyEnabled|LocalModelDiagnosticsTests.testLiveSelectedLocalConnectionWhenExplicitlyEnabled'` → `/tmp/cove03c-closure-live-final.log`.

Both live tests performed actual nonempty on-device generation with fixed nonsensitive prompts. The selected-local connection path separately reported readiness passing and generation succeeding. The streaming smoke sample measured first text at 6.482 seconds and total generation at 6.485 seconds. Conditions were not controlled across historical samples, so this is neither a latency guarantee nor evidence attributing a performance change to this patch. No raw generated content was logged.

All eight default-suite skips and reasons:

1. Live local identity: requires `COVE_RUN_LOCAL_AI_TESTS=1`; not selected in the separate two-test smoke run.
2. Live local streaming: requires the same opt-in; subsequently passed in the separate smoke run.
3. Live selected-local connection: requires the same opt-in; subsequently passed in the separate smoke run.
4. Live currency provider: requires `COVE_RUN_LIVE_INFORMATION_TEST=1`; external-service testing is excluded from ordinary unit runs.
5. Live market provider: same external-service opt-in requirement.
6. Live weather provider: same external-service opt-in requirement.
7. Real application launch: requires `COVE_RUN_APPLICATION_INTEGRATION_TEST=1`; it changes the desktop.
8. Real Spotify open/quit/close: same desktop-integration opt-in requirement.

No paid cloud calls, new dependencies, staged files, commits or pushes were made. No original untracked file was removed. The developer's quit request was honored by checking the process state: Cove was already no longer running, and this validation did not relaunch the application UI.

### Independent verification, limitations and closure recommendation

**Implemented:** the repairs above, including the local planning snapshot/deadline handoff and its cancellation-completion notification. Provider-category explanations now reach ordinary conversation presentation as fixed actionable summaries. The native layout, lighting and execution-verification architecture remain intact.

**Automated-tested independently:** the current full and targeted suites, controlled clocks/continuations, SDK-error mappings, real Settings-controller cancellation/stale-alert handling without modal UI, and the two actual on-device generation paths on this host. The injected conversation service factory avoids hardware/cloud dependencies in the planning-handoff regression. Injected request closures do not read Keychain settings merely to construct an unused planning snapshot.

**Developer manually verified:** all 13 reported checks (six Phase 3 plus seven integration/diagnostics). This is retained as the developer's report; these manual checks were not independently replayed against the final diff by Codex.

**Release evidence independently inspected:** the current debug executable weak-links Foundation Models and declares minimum macOS 13.0; local inference remains gated at macOS 26. Debug entitlement inspection finds `com.apple.security.get-task-allow=true`. The inspection log is `/tmp/cove03c-closure-binary-final.log`. This is debug-binary evidence, not proof of release signing, notarization, sandbox configuration, or OS/device-matrix validation. Release packaging was not expanded into this task.

**Known limitations:** cancellation remains cooperative. An uncooperative OS/provider operation can delay structured-task teardown and retain local admission; Cove rejects late results and reports busy until that operation returns, but cannot forcibly terminate Apple's process. There is no queue or automatic retry. Separate sessions do not prove semantic model quality or task correctness. Byte limits are not token limits. Unsupported/unknown remote schemas fail conservatively; live cloud access, every framework/device failure state, and the release compatibility matrix were not reproduced independently here.

**Remaining release gates:** associate manual results with a concrete build/device/OS matrix; smoke-test the final desktop build's request replacement/cancellation, Settings disappearance/reopening and local-planning provider-change behavior; validate selected cloud providers with explicit consent and suitable credentials; and inspect the actual release artifact's signing/notarization/entitlements and supported OS/device launches. These are release-validation gates, not authorization to start packaging work or to claim the developer's reported checks were independently repeated.

**Task 03C recommendation:** close the scoped engineering implementation and automated reliability work, with these explicit release/OS validation limitations recorded. No unexplained regression remains in the final checks. This is not a claim that the whole product is release-ready.

**Task 03D readiness:** the request/privacy/context/routing/recovery foundation is ready for separately scoped requirements and evaluation. No Task 03D reasoning capability, quality benchmark, voice, persistent memory, chat panel, agent orchestration, model installation or Windows work was implemented. The expansion freeze through May 2027 has not been changed by this task.

**Committed:** no. **Pushed:** no. **Staged:** no.

### Exact final Git status — closure

Branch `fix/capsule-lighting-sync`; HEAD `c996e1a`. The original baseline work and all continuation edits remain uncommitted.

```text
 M native-notch-overlay/Sources/CoveNotchOverlay/Chat/ConversationViewModel.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/CoveLocalRuntime.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/LocalInferenceRuntime.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/AIService.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/ClaudeClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/GeminiClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/OllamaClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Services/OpenAIClient.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Settings/Sections/AIViewController.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Settings/SettingsStore.swift
 M native-notch-overlay/Sources/CoveNotchOverlay/Tasks/PromptSubmissionCoordinator.swift
 M native-notch-overlay/Tests/CoveNotchOverlayTests/AIProviderTests.swift
 M native-notch-overlay/Tests/CoveNotchOverlayTests/CoveLocalTests.swift
?? docs/task-03c-integration-and-diagnostics.md
?? docs/task-03c-model-routing.md
?? native-notch-overlay/Sources/CoveNotchOverlay/Chat/ContextSelector.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Chat/SessionContextStore.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/LocalModelDiagnostics.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Services/ModelRequest.swift
?? native-notch-overlay/Sources/CoveNotchOverlay/Services/ModelRouter.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ContextSelectionTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ConversationRecoveryTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/GeneralKnowledgeRoutingTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/LocalModelDiagnosticsTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ModelRequestReliabilityTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/ModelRoutingTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/Phase4ReliabilityTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/Phase5DiagnosticsTests.swift
?? native-notch-overlay/Tests/CoveNotchOverlayTests/RequestPrivacyTests.swift
```

## Conditional Git checkpoint validation — 26 December 2026

The founder subsequently authorized two separate commits and a conditional push, **only after mandatory automated, hardware and live application checks pass**. This supersedes the earlier no-commit instruction only within those gates; it does not establish standing commit/push authorization.

### Repository and fresh checks

Repository, `fix/capsule-lighting-sync`, HEAD `c996e1a`, the 13-modified/16-untracked inventory, empty index, and tracking branch `origin/fix/capsule-lighting-sync` matched expectations. Origin fetch/push URL is `https://github.com/AneeshChummalkar/Cove`. No branch switch, history rewrite, discard, dependency installation, staging, commit, push or merge occurred during this checkpoint attempt.

Fresh verification against this exact source tree:

| Check | Result | Evidence |
| --- | --- | --- |
| Complete suite | PASS: 336 tests, 8 intentional skips, 0 failures | `/tmp/cove-checkpoint-full.log` |
| Targeted suites | PASS: 200 tests, 3 local opt-in skips, 0 failures | `/tmp/cove-checkpoint-targeted.log` |
| Swift build | PASS | `/tmp/cove-checkpoint-build.log` |
| Parser | PASS: 114 Swift source/test files | `/tmp/cove-checkpoint-parser.log` |
| Real Apple local streaming | PASS: available, actual nonempty generation | `/tmp/cove-checkpoint-local-stream.log` |
| Real selected-local connection | PASS: availability passed, actual generation succeeded | `/tmp/cove-checkpoint-local-connection.log` |
| Compiler warnings/errors | None in the fresh validation logs | Same logs |
| Diff whitespace / index | PASS / empty | `git diff --check`, `git diff --cached --quiet` |
| High-confidence credential-pattern scan | No findings across the 29 candidate text files | File/line-only scan; no secret values printed |

The eight ordinary-suite skips remain the explicitly gated local identity, local streaming, selected-local connection, live currency/market/weather, real app launch and real Spotify integration tests. Two of these skipped local tests were then explicitly enabled and passed separately. The external-service and desktop-side-effect opt-ins remain disabled; their ordinary-suite skips do not substitute for the mandatory live checks below.

Both hardware tests used Cove Local's Apple system model with fixed nonsensitive prompts and no cloud grant or paid API. The streaming sample measured first text at 2.894 seconds and total generation at 2.895 seconds; the connection test completed in 2.537 seconds. These single samples are not performance guarantees.

No new production defect was established during this checkpoint review. The existing Task 03C request/privacy, context, routing, provider terminal validation, cancellation/deadlines, local admission, frozen planning handoff, history and diagnostic paths were reviewed against their regression coverage. The review did not add production changes. The pattern scan is a targeted check, not a claim that automated scanning alone proves all security properties.

### Launch evidence and automation blocker

Supported product: `CoveNotchOverlay`, the executable target in `native-notch-overlay/Package.swift`. Existing Swift debug launch configuration names the same target. Launch used the existing procedure:

```sh
swift run --package-path native-notch-overlay
```

The newly built process was independently observed as PID **5511**, executing:

```text
/Users/aneeshchummalkar/Developer/Cove/native-notch-overlay/.build/out/Products/Debug/CoveNotchOverlay
```

`pgrep`, `ps` and executable mappings agreed on that path. The process remained alive after more than six minutes. No existing Cove process needed replacement. Startup output redirected to `/tmp/cove-checkpoint-runtime.log` contains successful build completion; it does not independently prove that AppKit initialization, the overlay or Settings rendered. Process existence and the lack of an observed exit are not visual verification.

The desktop automation bridge rejected both `CoveNotchOverlay` and the verified full executable path as `Invalid app`. Its inventory did not expose Cove as a controllable app. A fallback attempt to inspect the desktop through Finder timed out and reset the automation kernel. No permission bypass, packaging workaround, alternate UI automation technology or unrelated-process termination was attempted. The source uses an accessory AppKit app and native prompt/Settings interactions; these now require founder observation on this host.

### Live functionality matrix at the stop checkpoint

| Test | Status | Actual evidence / outstanding check |
| --- | --- | --- |
| A Capsule | BLOCKED | Geometry/lighting/presentation regressions pass automatically; overlay appearance and live recovery not visually observed |
| B Local intelligence | BLOCKED | Both hardware generation paths pass; Settings-button generation, general knowledge and contextual follow-up still require actual UI testing |
| C Calculator | BLOCKED | Deterministic calculator/execution tests pass; `125 * 8 = 1000` not entered and observed in the running app |
| D Application execution | BLOCKED | No live Calculator launch was performed through Cove; accepted requests are not independent process-state verification |
| E Website | BLOCKED | No live `example.com` command was submitted through Cove |
| F File operations | BLOCKED | No live disposable folder workflow or confirmation interaction was performed; no personal files changed |
| G Cancellation/recovery | BLOCKED | Controlled request replacement/cancellation/history tests pass; running-app interruption/recovery not observed |
| H Privacy | PASS (deterministic mechanism) | Fresh privacy/routing fixtures reject unauthorized fallback and preserve local/context boundaries; live-process network traffic was not independently captured |
| I Settings lifecycle | BLOCKED | Real controller tests pass without modal UI; actual sidebar navigation and stale-alert rejection not observed |
| J Stability | BLOCKED | Correct process remained alive; visual stuck states, completed-workload stability and sustained resource behavior remain unverified |

No failed mandatory test was reclassified as a pass. The blocked checks prevent the Task 03C commit, infrastructure checkpoint and push. Earlier developer-reported manual results remain historical; they were not used to replace this directive's fresh required runtime validation.

### Founder-assisted validation steps

The freshly built process was left running for these checks. Do not launch a second instance unless the existing process has exited.

1. Observe the notch/capsule. Click its prompt surface to focus the native editor. Confirm idle lighting, hover/expansion geometry and readable processing/result states. Report any missing surface or permission prompt rather than changing permissions blindly.
2. Open the capsule gear → AI. Select **Cove Local**, leave cloud grants unchanged, and press **Test Connection**. Record whether the dialog explicitly says actual on-device generation succeeded.
3. In the prompt, submit **What is photosynthesis?** Wait for completion and idle, then submit **Why is it important for plants?** Record both coherent presentation and contextual follow-up behavior.
4. Submit **Calculate 125 multiplied by 8.** Verify the displayed result is **1000**.
5. Submit **Open Calculator**. Independently confirm the actual Calculator window/process, not only Cove's acceptance message.
6. Submit **Open example.com**. Confirm the browser reaches that public site; do not submit forms or account actions.
7. First ensure the disposable folder name is unused, then submit **Create a folder named CoveCheckpoint-20261226-7F2A9C on my Desktop, then open it.** Confirm that exact folder exists and Finder opens it. If a confirmation is presented, test its cancellation before any consequential action. Clean up only this test artifact, using Trash if desired; do not touch personal files.
8. Start a nonsensitive local question and use an existing supported cancel/replace interaction if available. Confirm no stale text or incorrect success appears, then run the calculator command again. If the current UI exposes no interruption mechanism, report **BLOCKED** for this live subcheck; dismissing an editor or killing the process is not proof of cancellation/history correctness. Internal cancellation/history behavior is separately covered by the fixtures.
9. In AI Settings, start a local connection test and immediately leave the section, then reopen it. Confirm no alert from the abandoned test appears. Run a fresh local test and confirm it succeeds.
10. Leave Cove running briefly after these checks. Report any crash, stuck processing state, startup/runtime warning or obvious resource problem. Use a harmless unsupported request if needed to observe error presentation followed by a successful calculator request.

Return A–J as PASS/FAIL/BLOCKED with observations and any exact error text, excluding keys, private conversation content and sensitive system details. A blocked or failed required result keeps the push gate closed.

### Deferred checkpoints and next action

- Task 03C commit SHA: **not created**; mandatory live checks are blocked.
- Engineering infrastructure inventory/commit SHA: **not created**. The directive places this after securing Task 03C, so AGENTS.md/ROADMAP.md and the proposed state/queue/decision files were not modified prematurely.
- Push: **not attempted**. Remote branch HEAD has not been freshly fetched or verified; only configured origin/upstream were verified. No remote divergence claim is made.
- Final repository state at this stop: same branch/HEAD, 13 modified tracked files, 16 untracked files, empty index. Only this existing Task 03C report was extended during the checkpoint attempt.
- Proposed Task 03D scope remains preparation only: audit intelligence architecture and natural-language intent/context/requirements; evaluate model/tool selection and structured multistep planning; define reasoning, local quality and resource benchmarks. No model installation, training, voice/Cartesia, UI redesign or implementation is authorized. Record it as PROPOSED in TASK_QUEUE.md only when the infrastructure stage is reached.
- Next required founder action: complete/report the fresh live checks above, or resolve the desktop automation blocker. Then resume the conditional source/staged review, Task 03C commit, separate infrastructure checkpoint, and remote divergence/push verification. Existing conditional authorization persists; no standing future-task or future-push permission is inferred.

## Development-checkpoint authorization — 27 December 2026

The COVE 1.0 Task 02 founder directive explicitly supersedes the earlier all-pass commit/push gate **for a development checkpoint only**. Founder Task 01 results are A capsule FAIL; B local intelligence PASS; C calculation PASS; D application launch PASS; E website navigation PASS; F file execution FAIL; G cancellation/recovery PASS; H privacy PASS (observational only); I Settings PASS; J stability PASS; K multiline composer PASS. These are founder-reported results, not fresh independent GUI verification. A request produced no observable file action; no root cause has been established. Default intelligence/request processing is reported unsatisfactory. The legacy capsule appearance is obsolete under the new product direction.

This authorization permits preserving the baseline with those defects documented; it does not repair them, establish full Task 01 acceptance, validate full Skydive parity, or waive release gates. The active product direction and January 24, 2027 target supersede the historical May 2027 expansion freeze and fixed legacy capsule/lighting decisions recorded above. Those statements remain historical context rather than current instructions. The canonical current decisions will be in DECISIONS.md and the current task state in PROJECT_STATE.md. Sanitized recovery and founder evidence accompany the separate composer checkpoint at docs/engineering/TASK_01_RECOVERY.md.

Fresh composite-tree validation for the development checkpoint: 352 tests, 8 intentional opt-in skips, zero failures; Swift build passed; all 116 Swift source/test files parsed; tracked/untracked whitespace checks passed; targeted high-confidence credential patterns found no candidates in the 33 reviewed files. These results apply to Task 03C plus the recovered composer, not solely to the first commit's source tree. No new production repair or UI reconstruction was performed in Task 02.
