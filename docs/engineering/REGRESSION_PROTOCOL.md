# Native regression and checkpoint protocol

Run from the repository root on macOS with supported Xcode/Swift/AppKit. Inspect Package.swift first; it currently declares no external package dependencies. Do not install anything to run this protocol. A sandbox compiler-cache restriction may require scoped execution approval; it is not a test result.

## Baseline and full gates

```sh
git status --short
git branch --show-current
git log -1 --oneline
swift test --package-path native-notch-overlay --disable-automatic-resolution
swift build --package-path native-notch-overlay --disable-automatic-resolution
git diff --check
```

If configured Git fsmonitor emits its known IPC error, use `git -c core.fsmonitor=false ...` for that read/check; do not change repository configuration. Inspect staged diff and all untracked files separately; `git diff --check` alone excludes untracked content. Before an authorized commit, inspect explicit staged membership and `git diff --cached --check`. Never use an unrestricted stage-all command.

Parser gate for every Swift source/test file (syntax only; not a substitute for compilation/tests):

```sh
python3 - <<'PYCODE'
from pathlib import Path
import subprocess
paths = list(Path('native-notch-overlay/Sources').rglob('*.swift'))
paths += list(Path('native-notch-overlay/Tests').rglob('*.swift'))
subprocess.run(['xcrun', 'swiftc', '-frontend', '-parse', *map(str, paths)], check=True)
print('Parsed', len(paths), 'Swift files')
PYCODE
```

Review compiler warnings/errors and inspect new failures before proceeding. No assertion removal/weakening and no repeated retries to hide timing failures. Use controlled continuations/injected clocks/providers for deterministic races. Scan the explicit candidate inventory for credential/private-key/token patterns, printing file/line and suppressing values. Review logs, docs, test fixtures, links and artifacts manually as well; a pattern scan alone is not a security proof. Never stage .build/, raw /tmp logs, credentials, private transcripts/screenshots or personal data.

## Relevant targeted suites

```sh
swift test --package-path native-notch-overlay --disable-automatic-resolution --filter 'PromptDraftTests|NativeEditingTests|HoverInteractionStateMachineTests|ThinkingBorderRenderingTests|SemanticLightingStateTests|ConversationPresentationTests|TaskPresentationTests|RequestPrivacyTests|ContextSelectionTests|ModelRoutingTests|AIProviderTests|ConversationRecoveryTests|Phase4ReliabilityTests|Phase5DiagnosticsTests|LocalConcurrencyReliabilityTests|LocalPlanningHandoffReliabilityTests|IntelligenceLifecycleTests|ExecutionOutcomeTests|OutcomeReportingTests|StructuredLocalActionTests'
```

Add targeted cases for the approved change and retain unrelated tests. Exact suite counts change with source; record actual results, not a fixed expected-success number.

## Intentional opt-ins

Ordinary suite currently skips eight tests: live local streaming/identity/selected-local connection (`COVE_RUN_LOCAL_AI_TESTS=1`), live currency/market/weather (`COVE_RUN_LIVE_INFORMATION_TEST=1`), real app launch and Spotify open/quit (`COVE_RUN_APPLICATION_INTEGRATION_TEST=1`). Each skip needs a recorded reason. Local generation requires an eligible OS/device, Apple Intelligence and ready assets. Live data requires external services. Real-app tests change desktop state and can need installation/confirmation. Do not enable all flags indiscriminately or use paid probes.

When a separately approved task requires hardware inference:

```sh
COVE_RUN_LOCAL_AI_TESTS=1 swift test --package-path native-notch-overlay --filter CoveLocalTests.testLiveCoveLocalInferenceWhenExplicitlyEnabled
COVE_RUN_LOCAL_AI_TESTS=1 swift test --package-path native-notch-overlay --filter LocalModelDiagnosticsTests.testLiveSelectedLocalConnectionWhenExplicitlyEnabled
```

Record actual readiness, provider, nonempty generation, failures and sample latency without raw content. Availability or a credential alone is not success. Past intermittent identity behavior is recorded in docs/task-02-verification.md; do not weaken its assertion.

## Actual app validation when required

Supported executable/product is CoveNotchOverlay; debug configuration is native-notch-overlay/.vscode/launch.json. Supported root launch:

```sh
swift run --package-path native-notch-overlay
```

Identify an existing process exactly before replacing it; use normal shutdown where possible and never kill unrelated apps. Verify the correct freshly built executable, liveness and logs. Actually observe notch/composer/Settings and required workflows; no visual claim from a PID. Native GUI automation previously could not attach to the unbundled SwiftPM process; if unavailable, record BLOCKED and request exact founder-assisted checks. Do not change OS settings/permissions blindly.

For runtime acceptance, record A capsule, B local knowledge/follow-up, C 125*8=1000, D harmless built-in app with observed state, E example.com without forms, F uniquely named disposable folder/confirmation, G cancel/replace/history/recovery, H consent/privacy (label observational vs controlled), I Settings leave/reopen/stale alerts, J stability and K multiline wrap/grow/cap/scroll/focus/selection/undo/IME/submit/dismiss. Do not modify personal files. A blocked mandatory release check is not a pass. Task 02's explicit development-only exception is documented in ACCEPTANCE_CRITERIA.md, not a general waiver.

## Documentation-only validation

The run-specific review boundaries for these Codex runs are recorded in PROJECT_STATE.md; they do not revoke the historical plan or create permanent product decisions. The current preparation permits staging only the 15 reviewed documentation candidates after local checks; earlier review passes left the index untouched. No commit, push, network, installs, settings or source changes are permitted in this run. Publication commands below are protocol for separately authorized execution, not approval to push now.

Check required file inventory, local Markdown links/anchors where applicable, repository paths/commands/suites, status provenance, known failures, current vs historical authority, no unintended task/Git authorization, no dependency/source changes, whitespace and credential patterns. Confirm preserved source hashes/commit memberships. Freshly rerun full regression/build if production source changes after validation; otherwise avoid needless repeated suites. Before authorized push, fetch the exact development branch, inspect divergence, stop on unexpected remote changes, push without force and compare actual remote HEAD to local HEAD. No main push, release or tag.
