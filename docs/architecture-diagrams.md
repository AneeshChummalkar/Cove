# Cove Architecture Diagrams

Status: target architecture diagrams. These diagrams describe intended system boundaries, not proof that every component is implemented. Mermaid diagrams render in supported Markdown viewers.

## Shared Runtime

```mermaid
flowchart TD
  User[User] --> Surfaces[Voice, Text, Notch, Cursor Lens]
  Surfaces --> Context[Context Broker]
  Context --> Policy[Permission and Visibility Policy]
  Policy --> Reasoning[Reasoning and Planning Engine]
  Reasoning --> Router[Mode and Tool Router]
  Router --> Quick[Quick Task]
  Router --> Lens[Lens]
  Router --> Mission[Mission Orchestrator]
  Mission --> State[Mission State and Checkpoints]
  Reasoning --> Memory[Scoped Memory]
  Quick --> Tools[Allowlisted Tool Runtime]
  Lens --> Tools
  Mission --> Tools
  Tools --> Adapters[macOS and Windows Adapters]
  Adapters --> Apps[Supported Apps and OS]
  Tools --> Verify[Outcome Verification]
  Verify --> Mission
  Verify --> Activity[Activity and Evidence Log]
  Policy --> Audit[Security Audit Log]
  State --> Activity
```

## Lens Context Flow

```mermaid
sequenceDiagram
  participant U as User
  participant C as Cursor/Selection Surface
  participant B as Context Broker
  participant P as Visibility Policy
  participant L as Lens
  participant M as Model
  participant A as Activity Log

  U->>C: Select text or invoke Lens
  C->>B: Request context for active target
  B->>P: Check app, source, and scope
  P-->>B: Allow minimal context or block
  B->>L: Text plus source provenance
  L->>M: Grounded summarize/explain/extract request
  M-->>L: Response with source references
  L-->>U: Result and page/selection references
  L->>A: Record invocation and result metadata
```

## Mission Lifecycle

```mermaid
stateDiagram-v2
  [*] --> Draft
  Draft --> PlanReview
  PlanReview --> Ready
  PlanReview --> Draft: User edits
  Ready --> Running
  Running --> AwaitingApproval
  AwaitingApproval --> Running: Approved
  AwaitingApproval --> Paused: Deferred
  Running --> Paused
  Paused --> Running: Resume after revalidation
  Running --> Recovering: Recoverable failure
  Recovering --> Running: Safe retry
  Recovering --> Failed: Cannot recover
  Running --> Completed: All required outcomes verified
  Running --> Cancelled
  Failed --> [*]
  Completed --> [*]
  Cancelled --> [*]
```

## Tool Execution and Verification

```mermaid
sequenceDiagram
  participant R as Reasoning/Planner
  participant T as Tool Registry
  participant P as Permission Broker
  participant X as Tool Runtime
  participant V as Verification
  participant M as Mission State
  participant L as Activity Log

  R->>T: Propose typed tool call
  T->>P: Check risk and scope
  P-->>T: Allow, ask, deny, or pause
  T->>X: Execute approved bounded action
  X-->>V: Tool result
  V->>V: Check expected postcondition
  V-->>M: Verified, failed, or unverified
  M->>L: Record evidence and state transition
```

## Trust and Restricted Context

```mermaid
flowchart TD
  Screen[Potential desktop context] --> Broker[Context Broker]
  Broker --> Policy{Visibility policy}
  Policy -->|Allowed and relevant| Min[Minimum required context]
  Policy -->|Restricted or uncertain| Block[Block or ask user]
  Min --> UserAction[Explicit user invocation]
  UserAction --> Lens[Contextual assistance]
  Lens --> Result[Grounded result with provenance]
  Result --> Save{User asks to save?}
  Save -->|Yes| Memory[Scoped memory with source]
  Save -->|No| Ephemeral[Ephemeral processing]
  Block --> Notice[Explain limitation]
```

## Trust Surface

The desktop UI should expose:
- What Cove is currently using as context.
- Which mission or task is active.
- What Cove intends to do next.
- Which permission rule applies.
- Whether an outcome is verified.
- What has been stored in memory.
- How to pause, cancel, or stop execution.

The user-facing activity history and security audit log serve different purposes: one explains work; the other records security-relevant events.
