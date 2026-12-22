# Cove

Cove is a desktop-first personal AI runtime designed to understand a user's intent and help complete work across the computer.

The desktop runtime is the product. The website supports downloads, accounts, devices, cloud sync, security settings, and documentation. Cove is not a chatbot website or an AI SaaS dashboard.

## Product Thesis

Cove should operate as an intelligent layer over the user's computer: available through voice, text, the desktop presence surface, and contextual cursor interactions. It should understand permitted context, plan toward user-defined objectives, use tools under explicit permissions, verify important outcomes, and preserve work across sessions.

Cove's intended distinction is not simply that it can launch applications or answer questions. It is the combination of contextual assistance, objective-driven execution, verifiable actions, and resumable work.

## Signature Product Systems

- **Cove Lens:** Cursor-aware contextual assistance for PDFs, webpages, code, emails, and other supported content. It can summarize, explain, extract, and answer questions about selected or permitted content, with source references where available.
- **Mission Mode:** Turns a user objective into a visible plan, executes approved steps, tracks dependencies, and reports verified outcomes.
- **Memory:** User-controlled, inspectable context for preferences, projects, decisions, and relevant task history.
- **Observe:** Permission-based understanding of the active application and screen context, with restricted surfaces excluded by default.
- **Continuity:** Persistent mission state, checkpoints, pause/resume, failure recovery, and a clear activity history.

These systems share one reasoning and orchestration layer, permission broker, tool interface, and verification pipeline. They are product targets, not claims that all capabilities are currently implemented.

## Current Baseline

The currently validated macOS build has six working capability groups:

1. Open applications.
2. Quit applications.
3. Open multiple websites.
4. Spotify playback.
5. Calculator.
6. Live weather and market data.

The native notch/capsule interface is the current desktop interaction surface. The capsule lighting synchronization fix has passed a manual visual check. Advanced mission execution, contextual document intelligence, persistent memory, broad screen awareness, and cross-session continuity remain planned work.

## Core Principles

- Desktop-first and voice-capable
- Privacy-first and permission-first
- Contextual, but never covert
- Human control over consequential actions
- Local processing where practical
- Explicit uncertainty and honest completion reporting
- Auditable, interruptible execution
- macOS and Windows as target platforms

## Modes

### Quick Task

For immediate, bounded actions such as opening an application, opening websites, calculating, or retrieving supported live information.

### Lens

For contextual help on the content the user is viewing or explicitly selects.

### Mission

For multi-step objectives that need planning, tools, checkpoints, and verification.

### Background Agent

For explicitly authorized ongoing work with a defined goal, schedule or trigger, permission scope, memory, and stop conditions.

## Repository Structure

- `native-notch-overlay/`: current native macOS application.
- `desktop/`: desktop architecture and platform work.
- `backend/`: supporting service architecture.
- `website/`: product support website.
- `docs/`: product, runtime, security, and implementation specifications.
- `research/`: technical and competitive research.

## Trust and Permissions

Cove must make clear what it can see, what it remembers, what it is about to do, and what it has done. Users must be able to pause or stop active work. Sensitive actions require explicit approval; autonomy is limited to user-defined scopes. Password managers, banking surfaces, credential dialogs, private browsing, and OS security prompts are restricted by default.

## Getting Started

For the current website:

```bash
cd website
npm install
npm run dev
```
