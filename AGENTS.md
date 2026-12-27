# Cove engineering instructions

Run-specific review boundaries are recorded in PROJECT_STATE.md. They are temporary run-specific execution limits, not changes to the product contract or permanent product decisions. The original Task 02 plan remains historical context; it does not establish approval to push in this review pass.

Read PROJECT_CONTEXT.md, PROJECT_STATE.md, TASK_QUEUE.md and DECISIONS.md before planning or editing. ROADMAP.md is the single active roadmap. Scoped AGENTS.md files also apply (currently website/AGENTS.md). Historical phase documents are evidence, not current authorization. The supplied 27 December 2026 COVE 1.0 Task 02 plan records the supersession of the old May 2027 expansion freeze and locked legacy capsule appearance; their history is retained in DECISIONS.md.

## Repository and architecture

- native-notch-overlay/: current SwiftPM executable CoveNotchOverlay; AppKit notch/panel, SwiftUI hosted surfaces, native NSTextView composer, separate native Settings window.
- native-notch-overlay/Sources/CoveNotchOverlay/: main.swift hosts lifecycle/geometry; HoverPrompt/ composes native editing; Chat/ owns session context/presentation; Services/ owns immutable ModelRequest, capability routing and provider adapters; LocalAI/ owns Apple runtime/diagnostics; Tasks/ owns intent submission, permission/confirmation, execution and evidence; Settings/ owns preferences/controllers.
- native-notch-overlay/Tests/CoveNotchOverlayTests/: deterministic and explicitly gated integration tests.
- desktop/, backend/, website/: other surfaces/prototypes; directory presence does not prove a shipping service or Windows runtime. Do not install dependencies or modify them for a native-only task.
- docs/engineering/: acceptance, regressions, performance, issues, sanitized recovery and handoff. research/: reference material, not implemented capability claims.

## Commands (repository root, macOS/Xcode)

```sh
swift test --package-path native-notch-overlay --disable-automatic-resolution
swift build --package-path native-notch-overlay --disable-automatic-resolution
swift test --package-path native-notch-overlay --disable-automatic-resolution --filter PromptDraftTests
swift run --package-path native-notch-overlay
```

The last command launches the app; it is not a test assertion. Use only when the approved task requires runtime interaction. See docs/engineering/REGRESSION_PROTOCOL.md for parser, targeted tests, opt-ins and UI verification. Do not change OS settings or read credentials to make tests pass. The package currently has no external dependencies.

## Approved execution protocol

1. Read the files above; reconcile recorded state with actual Git refs and files.
2. Identify an APPROVED task in TASK_QUEUE.md. Product requirements alone are not implementation authorization. No approved task means stop and report the next proposed task.
3. Check pwd, repository root, branch, HEAD, status, staged/unstaged/untracked inventory, origin/upstream and relevant diffs. Preserve all existing work. Unexpected conflicts or changes mean stop before mutation.
4. Inspect existing implementation and applicable instructions; establish baseline tests/build before edits.
5. Implement only that task's scope, preserving unrelated work and architecture. Use focused tests with injected providers/clocks; never weaken assertions to hide failure.
6. Run required targeted/full regressions, build/parser/whitespace and credential checks. Launch and actually observe the app when acceptance requires it; process existence is not GUI verification.
7. Inspect the complete diff; update state, issues, evidence, decisions/roadmap only where supported; report limitations and stop at the correct authorization gate.
8. Consecutive tasks are allowed only if each is APPROVED and its dependencies/acceptance prerequisites are satisfied. This is a human-invoked workflow, not a running autonomous agent.

## Safety and Git boundaries

- Never reset, clean, stash, rebase, rewrite history, force-push, switch branches, merge into main or discard someone else's work without separate explicit authorization. Do not stage everything blindly.
- Review each candidate file and staged membership; exclude caches, builds, temporary artifacts, raw logs and secrets. Run git diff --cached --check before an authorized commit.
- Commit and push require explicit task-specific founder authorization. The original COVE 1.0 Task 02 plan specified exactly three reviewed development checkpoints and a conditional push to fix/capsule-lighting-sync after automated gates; preserve that plan as history and obey the current run-specific review boundary. Its documented founder A/F failures are accepted for this development baseline only, never for release.
- That exception is not standing permission for future commits, pushes or acceptance waivers. Fetch/inspect remote divergence before an authorized push; stop on unexpected divergence rather than merge/rebase/force. Verify remote HEAD afterward.
- Stop for new regressions, unexpected repository/security/privacy concerns, material architecture decisions, unavailable permissions, required founder validation, destructive operations, new dependencies/licenses or paid services. Resolve a regression only within the approved scope; otherwise report the blocker.

## Privacy, execution and product truth

- Local-first; explicit provider-specific cloud authorization. Credentials/fallback preferences are not consent. Local-only/unknown-provenance context must not silently reach cloud. Preserve frozen request preferences, per-item restrictions, bounded successful session history, deadlines, cancellation and ownership gates.
- Preserve the existing provider architecture. Do not install models, train, delegate to services or add providers without scoped approval/license/budget review.
- Keep understanding, classification, model selection, planning, execution, verification and reporting separate. Never claim success from a model's answer, an accepted launch request or a passing mock alone.
- No keys, headers, private prompts/transcripts, screen contents, generated content, arbitrary provider bodies, NSError userInfo or framework debug descriptions in logs/commits. Retain only necessary sanitized metadata.
- Permission-controlled screen monitoring/voice/autonomy are approved product requirements, not currently verified implementations. Never create covert monitoring, uncontrolled background agents or paid probes.
- Current legacy UI is a development baseline. Approved replacement requirements include no orbital lighting/prompt logo, right microphone, translucent dynamic contextual surfaces, menu-bar management/monitoring indicators and separate Settings; no separate suspended Chat panel. Do not reconstruct any of it during Task 02. Exact reference dimensions/letter timings are unmeasured; do not invent them or claim full parity.
- Separate implemented, source-reviewed, automated-tested, hardware-tested, GUI-verified, founder-reported, proposed and unverified evidence. January 24, 2027 is a target, not a delivery guarantee. Documentation is repository continuity, not persistent memory in Cove.
