# Cove

COVE is a desktop intelligence runtime. Native macOS is the current implementation priority. This repository preserves a **development baseline, not a release-ready or full-parity product**: the founder reports capsule interface and file-execution failures, unsatisfactory default intelligence and incomplete independent verification coverage.

The approved COVE 1.0 direction and January 24, 2027 target are recorded in [DECISIONS.md](DECISIONS.md) and the single active [ROADMAP.md](ROADMAP.md). Voice, continuous monitoring, advanced control/installation, orchestration, durable memory and Windows are requirements/future work, not capabilities inferred from prototypes. There is no separate suspended Chat-panel requirement. The legacy capsule/orbit is preserved for checkpointing, not approved as the final appearance.

## Native development

On macOS with Xcode/Swift/AppKit, from the repository root:

```sh
swift test --package-path native-notch-overlay --disable-automatic-resolution
swift build --package-path native-notch-overlay --disable-automatic-resolution
swift run --package-path native-notch-overlay
```

The last command launches Cove; compilation/process existence is not GUI validation. The Swift package currently has no external dependencies. Do not install website dependencies for a native-only task. See [REGRESSION_PROTOCOL.md](docs/engineering/REGRESSION_PROTOCOL.md) for opt-in tests, parser checks and runtime acceptance.

## Repository and continuity

- native-notch-overlay/: current AppKit/SwiftUI/native-text editor runtime and tests.
- desktop/, website/, backend/: additional surfaces/prototypes; not proof of shipping agents, Windows, accounts or billing.
- docs/: engineering evidence and historical specifications; research/: reference material.
- [AGENTS.md](AGENTS.md), [PROJECT_STATE.md](PROJECT_STATE.md), [TASK_QUEUE.md](TASK_QUEUE.md) and [HANDOFF.md](docs/engineering/HANDOFF.md): shared Codex–Copilot workflow and explicit task/Git boundaries.
- [TASK_01_RECOVERY.md](docs/engineering/TASK_01_RECOVERY.md) and [KNOWN_ISSUES.md](docs/engineering/KNOWN_ISSUES.md): sanitized founder evidence and unresolved defects.

Only approved task scopes may be implemented. The development checkpoint exception does not waive release gates or authorize future commits/pushes. Documentation does not create a continuously running autonomous agent. The website remains a commercial/onboarding/support surface around the desktop runtime, with production status separately verified.
