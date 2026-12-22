# Cove Vision

Cove is an intelligent desktop layer that helps people understand and complete work across their computer.

It should feel less like visiting a chatbot and more like having a capable, permission-aware assistant present where work happens. Cove combines voice and text interaction, cursor-aware context, reasoning, controlled computer actions, memory, and resumable missions.

## Product Thesis

The next useful desktop assistant should do more than respond to commands. It should understand the user's immediate context, help interpret what is on screen, turn objectives into plans, execute approved steps through tools, verify outcomes, and preserve progress when work is interrupted.

Cove's intended product identity is:

**Context-aware assistance + objective-driven execution + verified outcomes + continuity.**

This is a design direction, not a claim that every capability is already implemented or that Cove is categorically better than competing products.

## The Five Signature Systems

### 1. Cove Lens — Cursor-Aware Contextual Intelligence

Lens brings assistance to the point of work. When the user selects or hovers over supported content, Cove can offer a compact contextual pop-up rather than requiring the user to copy content into a separate chat.

Initial targets:
- PDFs and documents: summarize a page or selected passage, explain terminology, extract key points, answer questions, and cite page numbers.
- Webpages: summarize the current article or selected text and identify claims or key details.
- Code editors: explain selected code, trace an error from visible diagnostics, and suggest changes for user review.
- Email: summarize a selected message or thread and prepare a draft for approval.
- Spreadsheets: explain selected formulas and summarize selected tabular data.

Lens must distinguish source content from model-generated explanation. It should show the source used, avoid unsupported claims, and never silently read restricted content. Hover is a suggestion trigger, not consent to execute consequential actions. The user can dismiss, pause, or disable Lens.

### 2. Mission Mode — Objective-Driven Execution

Mission Mode accepts an outcome rather than only a single command.

A mission should:
1. Clarify the desired outcome and constraints.
2. Build a visible, editable plan.
3. Identify required tools, data, and permissions.
4. Execute one bounded step at a time.
5. Verify important results against observable evidence.
6. Pause for approval, missing information, or unsafe actions.
7. Report completed, failed, and unverified steps separately.

A mission is not considered complete merely because a tool call returned. Completion requires evidence appropriate to the task.

### 3. Memory — User-Controlled Working Context

Memory should help Cove retain relevant preferences, project context, decisions, and task history across sessions.

Requirements:
- User inspection, correction, export, and deletion.
- Clear source and reason for retained information.
- Separation between global user context, project context, and individual mission/agent state.
- No silent promotion of sensitive screen content into long-term memory.
- Retrieval should be relevance-based and explainable.
- Users can disable memory or limit its scope.

### 4. Observe — Permission-Based Desktop Awareness

Observe provides the context Lens and Mission Mode need: active application identity, selected content, supported accessibility information, and screen context where explicitly permitted.

Requirements:
- Prefer structured accessibility/document APIs over screenshots when possible.
- Make capture state visible and provide a global pause/disable control.
- Process the minimum context needed for the current request.
- Keep sensitive surfaces blocked by default: password managers, banking and payment apps, credential dialogs, private browsing, and OS security prompts.
- Never bypass application or operating-system access controls.
- Do not treat visibility on screen as permission to store or transmit content.

### 5. Continuity — Resumable Work

Continuity preserves mission and agent state across app restarts and user interruptions.

Each mission should retain:
- Goal, constraints, and current plan.
- Completed, failed, skipped, and pending steps.
- Evidence and references for completed work.
- Pending approvals and unresolved questions.
- Permission scope and execution history.
- Checkpoint and resume metadata.

Users must be able to pause, resume, cancel, inspect, and delete mission state. A resumed mission must revalidate permissions and stale assumptions before acting.

## Shared Intelligence Architecture

The five systems are not separate assistants. They share:

- **Interaction layer:** voice, text, notch/capsule, cursor pop-up, and notifications.
- **Context broker:** collects only permitted, task-relevant context.
- **Reasoning and planning engine:** interprets intent, decomposes goals, and selects tools.
- **Mission orchestrator:** tracks state, dependencies, checkpoints, and retries.
- **Tool runtime:** performs bounded operations through platform and application adapters.
- **Permission broker:** approves, denies, scopes, and records actions.
- **Verification layer:** checks observable outcomes and labels uncertainty.
- **Memory service:** retrieves and stores user-approved context.
- **Activity and audit logs:** provide understandable history and security records.

## Interaction Modes

### Quick Task
Immediate, bounded actions such as opening applications, opening websites, calculator requests, Spotify controls, and supported live information.

### Lens
Contextual explanation and transformation of content the user selects or permits Cove to inspect.

### Mission
A multi-step objective with a plan, progress state, tool use, permissions, and verification.

### Background Agent
An explicitly configured process that runs on a schedule or trigger with a narrow goal, scope, memory namespace, notification policy, and stop conditions.

## Design Principles

### Desktop-First
Cove lives on macOS and Windows. The website remains a support surface, not the primary product.

### Voice and Text
Voice should be a natural hands-free interface, while text remains available for quiet environments, precision, and review. Voice availability does not imply continuous listening; activation and capture state must be explicit.

### Privacy-First
Prefer local processing and storage where practical. Cloud reasoning or sync must be disclosed and controlled.

### Permission-First
Every tool action is classified by risk. Autonomy is restricted to explicit scopes and must never override operating-system protections.

### Verifiable
Cove distinguishes planned, attempted, succeeded, failed, and unverified actions. It does not claim completion without evidence.

### Interruptible
Pause, cancel, deny, and emergency stop controls must remain available.

### Honest
Cove communicates uncertainty, missing access, unsupported tasks, and limitations instead of inventing results.

## What Cove Is Not

Cove is not:
- A chatbot website with a desktop wrapper.
- A voice skin over a generic LLM.
- A hidden screen recorder.
- An unrestricted automation script.
- A system that claims to complete tasks without verification.
- A promise of universal compatibility with every application.

## Current Implementation Status

The currently validated macOS baseline supports six capability groups: opening applications, quitting applications, opening multiple websites, Spotify playback, calculator, and live weather/market data. The native notch/capsule interface is present.

Lens, Mission Mode, the full memory system, broad Observe integrations, Continuity, and Windows parity are roadmap targets. Specifications must not be confused with shipped functionality.

## Product Success Criteria

Cove should be evaluated using repeatable task benchmarks:
- Intent classification accuracy and safe handling of ambiguity.
- Lens factual accuracy with source/page grounding.
- Mission completion rate measured by verified outcomes, not tool-call count.
- Recovery rate after recoverable failures.
- Permission correctness and restricted-context leakage tests.
- Resume accuracy after interruption or restart.
- Latency, resource use, and battery impact.
- User ability to understand and stop what Cove is doing.
