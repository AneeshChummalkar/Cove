# Cove Desktop AI Runtime Blueprint

Status: target architecture specification. This document describes intended architecture; it is not evidence that the listed services or integrations are already implemented.

## Product Position

Cove is a desktop-first personal AI runtime. Its intended identity is an intelligent layer over the computer that combines contextual assistance, objective-driven execution, verified outcomes, and continuity.

Cove is not only a chatbot or a voice interface for launching applications. Its defining product systems are Cove Lens, Mission Mode, user-controlled Memory, permission-based Observe, and Continuity.

## Core Principles

- Desktop first: work happens in the local desktop runtime, not a web dashboard.
- Context first: use only task-relevant context the user has permitted.
- Objective first: support goals and plans, not only isolated commands.
- Trust first: expose what Cove sees, remembers, and controls.
- Permissioned by design: all consequential actions pass through a permission broker.
- Local first where practical: prefer local context processing and storage when quality and performance allow.
- Verified: distinguish planned, attempted, succeeded, failed, and unverified outcomes.
- Interruptible: pause, deny, stop, and kill switch controls remain available.

## Target Runtime Structure

```text
desktop/
  runtime/
  interaction/
    voice/
    text/
    notch/
    cursor/
  intelligence/
    reasoning/
    context-broker/
    planner/
    evaluation/
  lens/
    context-adapters/
    document/
    browser/
    code/
    email/
    spreadsheet/
  missions/
    orchestrator/
    state/
    checkpoints/
    recovery/
  memory/
    user/
    project/
    mission/
    agent/
  tools/
    registry/
    execution/
    verification/
  permissions/
  security/
  os/
    macos/
    windows/
  notifications/
  activity/
```

The current repository may not yet follow this target structure. Refactor incrementally only when a concrete implementation task requires it; do not create empty folders merely to make the tree look complete.

## Runtime Domains

| Domain | Responsibility |
| --- | --- |
| Interaction | Voice, text, notch/capsule, cursor Lens pop-up, notifications, and accessibility. |
| Context Broker | Resolves the active app, selection, document/page, and source provenance under policy. |
| Reasoning | Interprets intent, asks clarifying questions, and produces structured responses. |
| Planner | Decomposes objectives into ordered steps with dependencies and completion criteria. |
| Mission Orchestrator | Owns mission state, checkpoints, approvals, retries, pause/resume, and cancellation. |
| Lens | Coordinates context-specific summarization, explanation, extraction, and question answering. |
| Memory | Stores user-approved preferences and scoped project, mission, and agent context. |
| Tool Registry | Exposes typed, allowlisted tools with input schemas and risk classifications. |
| Tool Runtime | Executes bounded actions through platform and application adapters. |
| Verification | Checks observable postconditions and attaches evidence to results. |
| Permission Broker | Applies user policy and requests approval for consequential actions. |
| Security | Protects local state, credentials, audit records, and global stop controls. |
| Activity | Presents readable task and mission history; security audit records remain tamper-evident. |
| OS Adapters | Encapsulate macOS and Windows accessibility, automation, notifications, and app control. |

## Shared Execution Contract

Every tool call should carry:
- Request and mission identifiers.
- Declared purpose and target.
- Typed, validated inputs.
- Required permission scope and risk classification.
- Context provenance and freshness where relevant.
- Expected postcondition.
- Timeout and cancellation behavior.

Every result should report:
- Attempted action.
- Tool outcome.
- Verification status and evidence.
- Error or uncertainty.
- Whether a retry is safe.
- Any approval required for the next step.

A model may propose a tool call, but it cannot grant itself permission. The permission broker is authoritative.

## Mission Lifecycle

```text
Draft -> Plan Review -> Ready -> Running
                         |          |
                         |          +-> Awaiting Approval
                         |          +-> Paused
                         |          +-> Recovering
                         |          +-> Completed (verified)
                         |          +-> Failed / Cancelled
```

Missions must have explicit goals, constraints, plan steps, dependencies, permissions, checkpoints, artifacts, and completion criteria. Resuming a mission requires revalidating stale context and permissions; the runtime must not blindly replay an old action.

## Lens Context Lifecycle

```text
Candidate -> Policy Check -> User Invocation -> Minimal Context Retrieval
          -> Reasoning -> Grounded Result -> Optional User-Approved Action
```

Hover or screen visibility alone does not authorize cloud transmission, memory writes, or consequential actions. Prefer accessibility and document APIs over screenshots. Record source references for document-grounded answers.

## Memory Boundaries

- Global user memory is user-controlled and separate from agent memory.
- Project memory is scoped to an explicitly identified project.
- Mission state stores progress and evidence, not arbitrary screen recordings.
- Agent namespaces are isolated by default.
- Sensitive information requires stricter handling and must not be silently promoted to long-term memory.
- All memory must be inspectable, correctable, exportable, and deletable.

## Permission and Safety Model

Actions are classified by impact and reversibility. The broker may allow, ask, deny, or pause. Autonomous operation is restricted to an explicit user-approved scope and expiration/stop conditions. Sending messages, spending money, deleting data, changing security settings, or exposing private information requires explicit approval.

Restricted screen surfaces include password managers, banking/payment apps, credential dialogs, private browsing, and OS security prompts. Cove must not bypass platform permissions or security boundaries.

## Current Baseline and Target Boundary

The currently validated macOS baseline supports opening applications, quitting applications, opening multiple websites, Spotify playback, calculator, and live weather/market data. The native notch/capsule interface is the current interaction surface.

The reasoning, Lens, mission orchestration, persistent memory, broad Observe integrations, verification pipeline, Continuity, and Windows runtime described here are target architecture until implemented and tested.

## Engineering Strategy

- Preserve existing working behavior and UI.
- Implement the smallest vertical slice that proves a system end to end.
- Keep core models and orchestration platform-neutral.
- Keep OS-specific behavior behind adapters.
- Add automated tests for policy, state transitions, failure recovery, and verification.
- Use real macOS hardware for visual, accessibility, and performance validation.
