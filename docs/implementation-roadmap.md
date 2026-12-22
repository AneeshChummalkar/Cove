# Cove Implementation Roadmap

Status: planning document. Items below are proposed implementation work, not shipped features. The current macOS baseline and the target product architecture are deliberately tracked separately.

## Phase 0 — Stabilize Current Capabilities

Goals:
- Preserve the six validated capability groups: app launch, app quit, multi-website opening, Spotify playback, calculator, and live weather/market data.
- Improve intent routing so questions are not mistaken for commands.
- Prevent unknown or unsupported requests from triggering unrelated system actions.
- Add regression tests and manual checks for the existing capabilities.
- Preserve and validate the native capsule UI.

Exit criteria:
- No unintended app launches for conversational or unsupported requests.
- All six capability groups pass regression tests.
- Errors are communicated honestly.

## Phase 1 — Intelligence Foundation

Goals:
- Define a provider-neutral model interface for local and cloud reasoning.
- Separate intent classification, conversational response, planning, and tool selection.
- Build a context broker with source provenance and permission metadata.
- Represent plans and tool calls as typed structured data.
- Constrain model-proposed tools to an allowlisted registry.
- Add postcondition verification and safe error recovery.
- Establish an evaluation suite for intent accuracy, tool selection, grounding, and false actions.

Exit criteria:
- Natural-language requests are routed correctly.
- Unsupported requests remain non-executable.
- Tool proposals cannot bypass permission checks.
- The system can distinguish success from unverified execution.

## Phase 2 — Cove Lens Vertical Slice

Start with one reliable document workflow before expanding across applications.

Goals:
- Add explicit text selection as the first context input.
- Extract PDF text while preserving page numbers.
- Build a compact cursor/selection pop-up with Summarize, Explain, Simplify, Extract, and Ask actions.
- Ground answers in the source passage and page references.
- Add an explicit user action before sending content to a cloud model.
- Support dismissal, pause, and per-app disable controls.

Later Lens targets:
- Webpage/article context.
- Selected code and visible editor diagnostics.
- Selected email/thread context and user-approved drafts.
- Spreadsheet formulas and selected ranges.

Exit criteria:
- A user can select a PDF passage or page, request help, and receive an accurate response with correct page references.
- Unsupported or scanned content fails transparently.
- No content is stored in long-term memory unless explicitly saved.

## Phase 3 — Mission Mode Vertical Slice

Goals:
- Define mission goal, constraints, plan, dependencies, tools, permissions, state, and completion criteria.
- Show a user-editable plan before execution.
- Execute a small number of bounded steps using existing tools.
- Add pause, cancellation, approval gates, and checkpoints.
- Verify postconditions before marking steps complete.
- Produce a report separating verified, failed, and unverified steps.

Exit criteria:
- One bounded multi-step task can be planned, executed, paused, resumed, and verified end to end.

## Phase 4 — Memory and Continuity

Goals:
- Add inspectable local memory with user/project/mission scopes.
- Add source attribution, correction, export, and deletion.
- Persist mission state and pending approvals.
- Revalidate stale context and permissions on resume.
- Prevent cross-project and cross-agent memory leakage.

Exit criteria:
- Relevant project context and mission progress survive restart and remain under user control.

## Phase 5 — Observe and Application Adapters

Goals:
- Add a context broker for active app and permitted screen context.
- Prefer accessibility APIs and structured document interfaces over screenshots.
- Add visible capture state and global pause.
- Integrate supported macOS apps one at a time.
- Keep sensitive surfaces blocked by default.
- Design platform-neutral contracts for Windows adapters.

Exit criteria:
- Context retrieval is scoped, attributable, permissioned, and tested against restricted surfaces.

## Phase 6 — Voice, Notifications, and Proactive Assistance

Goals:
- Improve voice input, interruption, correction, and follow-up context.
- Add optional voice output and explicit activation behavior.
- Show mission progress, approvals, and completion notifications.
- Make Lens invocation available through cursor, keyboard shortcut, and voice.
- Avoid unsolicited interruptions and continuous capture.

Exit criteria:
- Voice and proactive surfaces use the same permission, task, and mission runtime.

## Phase 7 — Windows and Production Readiness

Goals:
- Port shared runtime contracts and mission logic to Windows.
- Implement Windows-specific desktop, accessibility, and notification adapters.
- Validate feature parity using shared task tests.
- Harden signing, updates, local storage, encryption, crash recovery, and audit logs.
- Measure latency, resource use, and battery impact.

Exit criteria:
- Core workflows are consistent and safe on macOS and Windows.

## Implementation Rules

- Do not rewrite the working macOS application as part of a feature task.
- Do not add placeholder UI and label it as a working capability.
- Keep each phase focused on an end-to-end vertical slice.
- Treat model output as a proposal, not permission or evidence.
- Verify important actions using observable postconditions.
- Preserve user control over context, memory, and autonomy.
- Update this roadmap only when implementation and validation justify a status change.
