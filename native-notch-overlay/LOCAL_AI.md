# Cove Local architecture

Cove Local is a distinct `AIProvider`. It does not use the Ollama client, an API
key, a Cove server, or another cloud provider. `ProviderFallbackService` treats
it as a privacy boundary and throws its real local availability error without
trying a fallback provider.

## Runtime and model

The first runtime is Apple's Foundation Models framework on macOS 26 or later.
It invokes `SystemLanguageModel.default`, which Apple documents as an on-device
model. The runtime checks the system availability reason before every request,
reuses the OS-managed model, creates a request-scoped session so Cove's existing
conversation context remains authoritative, and streams partial text through
the existing `AIService` callback.

The system model weights are installed and updated by macOS. Cove does not
bundle, download, alter, or redistribute them. Consequently there is no
third-party model license or upstream runtime notice to ship in Cove for this
profile. Use of Apple SDKs and system software remains governed by the applicable
Apple developer and software license agreements.

The exact weights/revision are system-managed rather than pinned by Cove.
`LocalModelProfile.id` therefore identifies the API contract
(`apple.system-language-model.default`), and tests must be rerun after OS model
updates. The profile records its 4,096-token context, streaming, structured
output, tool-calling, instruction-following, offline capability, runtime type,
architecture, OS requirement, and redistribution status.
Benchmark score fields remain unset until that exact system-model revision is
measured; Cove does not manufacture quality or latency numbers.

Primary Apple references:

- <https://developer.apple.com/documentation/FoundationModels/SystemLanguageModel>
- <https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models>
- <https://machinelearning.apple.com/research/apple-foundation-models-2025-updates>

## Hardware selection

`SystemHardwareCapabilityDetector` records CPU architecture, physical and
currently available memory, CPU counts, Metal availability, GPU name, unified
memory, and the recommended Metal working-set size. `LocalModelSelector` filters
profiles by architecture, OS, runtime availability, Metal support, commercial
use, and redistribution verification. It then scores quality, latency, feature
support, and memory headroom. It intentionally does not map RAM tiers directly
to model names.

The initial registry has one verified profile, so current support is limited to
Apple-silicon Macs running macOS 26+ on which Apple Intelligence is enabled and
the system model is ready. Intel Macs receive an honest unsupported-hardware
error. The registry is ready for separately licensed Core AI, MLX, or managed
GGUF profiles after their runtime, quality, performance, and redistribution
rights are verified.

## Actions and safety

The existing deterministic `IntentRouter` remains authoritative for supported
Mac actions. It emits typed `TaskType` values; `ActionSafetyPolicy` validates
them outside the model; `TaskExecutor` performs the operation; and presentation
uses the real `TaskResult`. Deletions and replacements retain their existing
confirmation step.

When the deterministic router would otherwise classify a Cove Local request as
conversation, `CoveLocalActionPlanner` asks the system model for a guided,
structured `GeneratedLocalActionPlan`. Informational and social prompts explicitly
produce a conversation decision. Action entries are converted from
`StructuredLocalActionRequest` to existing `TaskType` values, checked by
`ActionSafetyPolicy`, and passed to the existing `TaskPresentationViewModel` and
`TaskExecutor`. Ordered arrays preserve multi-command execution.

The schema exposes application opening, file/folder operations, brightness,
volume, mute, Wi-Fi, Bluetooth, Dark Mode, Night Shift, and Focus. It deliberately
has no shell, arbitrary API, executor, or confirmation-grant capability. The
local model never receives an executor result and cannot provide action completion
text. User-visible completion or failure is derived only from the real
`TaskResult`. `TaskExecutor` repeats the safety check as a defense-in-depth boundary.

## Privacy

The Cove Local path contains no `URLSession`, endpoint, credential, telemetry,
conversation database, or prompt/response logging. Conversation context remains
in the existing in-memory `ConversationViewModel`. Internet-dependent answers
are not silently fetched, and the system instruction requires the model to state
when live information is unavailable.

## Benchmark command

Run the real local-only integration benchmark on a machine whose system model is
ready:

```sh
COVE_RUN_LOCAL_AI_TESTS=1 swift test \
  --filter CoveLocalTests/testLiveCoveLocalInferenceWhenExplicitlyEnabled
```

The test records time to first streamed output and total response time. It skips
with the exact availability state instead of mocking a successful inference.
