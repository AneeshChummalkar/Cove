# Cove Roadmap

This roadmap describes the intended evolution of Cove from its currently working macOS assistant into a contextual, objective-driven desktop agent. Roadmap items are targets until implemented, tested, and explicitly marked complete.

## Product Direction

Cove's defining product systems are:

1. **Cove Lens:** cursor-aware contextual intelligence for supported PDFs, webpages, code, email, and documents.
2. **Mission Mode:** visible plans and multi-step objective execution.
3. **Memory:** user-controlled context across projects, conversations, and missions.
4. **Observe:** permission-based awareness of active applications and screen context.
5. **Continuity:** persistent mission state, checkpoints, pause/resume, and recovery.

All five share a reasoning engine, context broker, tool runtime, permission broker, verification layer, and activity/audit history. Voice, text, the notch/capsule, and cursor pop-ups are interaction surfaces over the same system.

## Validated Baseline

The currently validated macOS build supports:
- Open applications.
- Quit applications.
- Open multiple websites.
- Spotify playback.
- Calculator.
- Live weather and market data.

The capsule lighting synchronization fix passed manual visual testing. This baseline must remain stable while new systems are added.

## Development Sequence

### Phase 0 — Stabilize the Existing Runtime

- [x] Fix capsule lighting synchronization.
- [ ] Improve intent routing so questions, commands, ambiguous requests, and unsupported requests are distinguished safely.
- [ ] Add regression tests for all six current capability groups.
- [ ] Verify errors are reported honestly and unsupported requests never trigger unrelated actions.

**Exit criteria:** Existing capabilities remain reliable; ambiguous or unsupported requests do not cause unintended system actions.

### Phase 1 — Intelligence Foundation

- [ ] Define a provider-neutral reasoning interface for local and cloud models.
- [ ] Add structured intent classification and response generation.
- [ ] Add context assembly with explicit source and permission metadata.
- [ ] Add plan representation for multi-step tasks.
- [ ] Add tool selection constrained by an allowlisted tool registry.
- [ ] Add result verification and safe failure handling.
- [ ] Build an evaluation set for intent, reasoning, tool selection, and factuality.

**Exit criteria:** Cove can interpret supported natural-language requests, produce structured plans, select only permitted tools, and report uncertainty without executing unsupported actions.

### Phase 2 — Cove Lens

- [ ] Build a cursor-context broker and compact contextual pop-up.
- [ ] Support explicit text selection as the first reliable context source.
- [ ] Add PDF extraction with page mapping and page-grounded summaries.
- [ ] Add webpage context through supported browser integrations.
- [ ] Add selected-code explanation for supported editors.
- [ ] Add email and spreadsheet context through explicit selection or supported connectors.
- [ ] Provide summarize, explain, extract, ask, and save-note actions.
- [ ] Show sources and distinguish document facts from generated explanations.
- [ ] Add dismiss, snooze, pause, and per-application controls.

**Exit criteria:** Lens provides useful, grounded assistance on supported content without continuously capturing the screen or interrupting the user.

### Phase 3 — Mission Mode

- [ ] Define mission schema: goal, constraints, plan, dependencies, permissions, state, evidence, and artifacts.
- [ ] Build a visible plan preview and user-editable steps.
- [ ] Execute bounded steps through the shared tool runtime.
- [ ] Add checkpoints, cancellation, pause/resume, and approval gates.
- [ ] Verify important outcomes through observable evidence.
- [ ] Separate completed, failed, skipped, and unverified steps in reports.
- [ ] Add safe retry and recovery policies.

**Exit criteria:** Cove can complete a bounded multi-step task with visible progress, permission enforcement, and evidence-based reporting.

### Phase 4 — Memory and Continuity

- [ ] Add local, inspectable user memory.
- [ ] Separate user, project, mission, and agent memory scopes.
- [ ] Add source attribution, retention controls, export, correction, and deletion.
- [ ] Persist mission checkpoints and pending approvals.
- [ ] Restore missions after restart without blindly replaying stale actions.
- [ ] Revalidate permissions, context, and assumptions before resuming.
- [ ] Add memory retrieval evaluation and privacy tests.

**Exit criteria:** Relevant context and mission progress survive restarts while remaining inspectable, editable, scoped, and deletable.

### Phase 5 — Observe and Application Integrations

- [ ] Build a permission-aware context broker.
- [ ] Prefer accessibility APIs, document APIs, and explicit selection over screenshots.
- [ ] Add visible capture state and global pause/disable controls.
- [ ] Add supported macOS application adapters.
- [ ] Define equivalent Windows adapters without coupling core logic to one OS.
- [ ] Block sensitive surfaces by default and test those boundaries.
- [ ] Add screen-context freshness and provenance checks.

**Exit criteria:** Cove can obtain minimal, task-relevant context from supported apps with clear user permission and reliable restricted-surface enforcement.

### Phase 6 — Voice and Proactive Interaction

- [ ] Improve voice input, interruption, correction, and follow-up handling.
- [ ] Add optional voice output and configurable wake/activation behavior.
- [ ] Make microphone capture state explicit.
- [ ] Allow Lens suggestions to be invoked by cursor or shortcut without unsolicited pop-ups.
- [ ] Add mission notifications and approval requests.
- [ ] Keep voice and cursor interaction connected to the same reasoning and permission system.

**Exit criteria:** Voice and contextual interactions remain responsive, controllable, and privacy-preserving.

### Phase 7 — Cross-Platform and Production Hardening

- [ ] Keep shared intent, planning, mission, memory, and permission logic platform-neutral.
- [ ] Complete Windows desktop runtime and interaction surface.
- [ ] Validate macOS and Windows behavior against the same task benchmark.
- [ ] Harden signing, updates, local storage, encryption, crash recovery, and audit integrity.
- [ ] Profile startup, inference latency, memory use, CPU/GPU use, and battery impact.
- [ ] Complete accessibility, security, privacy, and failure-mode testing.

**Exit criteria:** Core product behavior is consistent across supported platforms, and security, reliability, and performance meet documented release criteria.

## Non-Negotiable Engineering Rules

- Preserve the current six working capability groups.
- Do not replace the native macOS interface with a prototype or rewrite the app without a separate decision.
- Do not mark a feature complete because its UI or specification exists.
- Do not run consequential actions without the permission broker.
- Do not treat a model's assertion as proof that an action succeeded.
- Do not silently capture or retain sensitive screen content.
- Keep every long-running mission interruptible and auditable.
- Prefer small, tested changes over broad rewrites.

## Measurement

Track:
- Intent accuracy and false-action rate.
- Tool-selection accuracy.
- Verified mission completion rate.
- Lens answer grounding and citation accuracy.
- Recovery and resume success.
- Permission-policy violations (target: zero).
- Restricted-context exposure (target: zero).
- Median and tail latency, resource use, and battery impact.

A feature moves from planned to complete only after implementation, automated tests, manual validation, and documentation are all updated.
