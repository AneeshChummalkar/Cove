# COVE CONTEXT & PRODUCT VISION

**Last Updated:** September 2026  
**Development Status:** FROZEN until mid-May 2027 (UG exam preparation)  
**Repository:** AneeshChummalkar/Cove

---

## 1. WHAT IS COVE?

Cove is a **native desktop AI assistant** for macOS (with future Windows support).

### Core Philosophy
- **NOT** a chatbot, browser, extension, or visible-agents dashboard
- **NOT** a browser clone or SaaS dashboard
- **IS** an intelligent interaction layer between user intent and computer capabilities

### Fundamental Interaction Model
```
USER → asks for an outcome
COVE → understands intent
COVE → determines required capabilities
COVE → performs the work
COVE → communicates progress/results naturally
```

The user should not think about:
- Which model to use
- Which app to open
- Which tool to invoke
- Which website to visit
- Implementation details

They simply ask Cove.

---

## 2. PRODUCT DIRECTION & UX PHILOSOPHY

### The Notch as Primary Interface
- Cove is designed around a **compact native macOS notch-style interface**
- The notch is the **primary entry point**
- The notch should **remain CLEAN** (not become a giant permanent chatbot)

### What the Notch Communicates
- Listening / processing state
- What Cove is currently doing
- Progress and state
- Important confirmations
- Concise results when appropriate

### Desktop UI Philosophy
- Notch = minimal, clean, contextual
- Settings window = richer configuration (permissions, integrations, preferences)
- Task-specific UI = can appear elsewhere on desktop (confirmation, input, rich feedback)
- Keep the notch lean; put complex interactions in Settings or task-specific overlays

### Visual Identity
Cove should feel:
- Premium, clean, modern
- Trustworthy, intelligent
- Minimal, fast, calm
- Polished and refined

Inspired by products like Strawberry and Clicky in terms of:
- Product presentation quality
- Interaction quality
- Animation quality
- Visual polish
- Onboarding experience

BUT: Do NOT copy their branding, design, or product structure. Cove's identity is its own.

---

## 3. CURRENT IMPLEMENTATION STATUS

### A. FULLY IMPLEMENTED & WORKING

#### Native macOS Application (Swift / SwiftUI)
- **Notch overlay** — native AppKit implementation with:
  - Safe-area detection for notched/non-notched displays
  - Hover expansion and collapse
  - Settings popover
  - Mouse passthrough
  - Blur and vibrancy effects
  - Spring animations
  - Production-polish pass complete

- **Settings Foundation** — native AppKit Settings window with:
  - Dedicated glass window
  - Animated custom sidebar
  - Modular section controllers
  - Reusable cards and controls
  - Persisted theme switching (Light/Dark/System)
  - Placeholder sections: Account, Privacy, Permissions, AI, General, About

#### Intent Routing & Task System
- **Typed intent routing** — deterministic parsing of user intents
- **Native task execution** — app launching, browser control, native macOS actions
- **Confirmation flows** — explicit user approval for important actions
- **Task state machine** — semantic task states guide UI presentation

#### Live Information System
- **Time handling** — deterministic system clock (Foundation TimeZone)
  - "What time is it?" → actual system time
  - "What time is it in Tokyo?" → Asia/Tokyo timezone
  - Timezone comparison ("How many hours ahead is Tokyo vs New York?")
  - DST handling, calendar boundary awareness
  
- **Weather** — provider abstraction (Open-Meteo)
- **Market information** — stock/crypto data providers
- **Currency conversion** — exchange rate providers

#### Semantic Lighting System
- **Perimeter-following renderer** — follows notch perimeter rather than conic gradient
- **State-driven colors:**
  - IDLE/HOVER → Cove's four-color identity orbit
  - PROCESSING → blue
  - INFORMATION/LIVE-DATA → yellow/information tone
  - ACTION/CONFIRMATION → green
  - FAILURE → red
  - COMPLETION → return to idle orbit

#### Test Suite
- 66+ Swift test files covering:
  - Intent routing logic
  - Task execution
  - Hover interaction state machine
  - Native editing
  - Thinking border rendering
  - Semantic lighting
  - File operations
  - Capability routing
  - Conversation presentation
  - Structured local actions

#### Local AI Integration (Cove Local)
- **Apple Foundation Models** (macOS 26+ with Apple Intelligence)
- **Privacy-first** — no cloud, no logging, no telemetry
- **System Language Model** — on-device inference via Apple's system model
- **Action planning** — structured planning for local-only actions
- **Safety policy** — deterministic actions only, no arbitrary shell execution
- **Deterministic routing** — live information comes from authoritative sources

### B. PARTIALLY IMPLEMENTED / NEEDS HARDENING

#### Desktop Architecture
- Module structure exists (runtime, task-engine, agent-engine, memory, voice, permissions, security, overlays, notifications, integrations, ui)
- **Status**: Documented placeholders; not full production implementation
- **What's needed**: Gradual implementation as development resumes

#### Website
- Next.js/React/TypeScript foundation started
- Some components built (sphere components, pricing, features, etc.)
- **Status**: Incomplete, needs full implementation and polish

#### Presence Prototype
- Electron-based prototype for desktop runtime representation
- **Status**: Early prototype stage, not production-ready

### C. INCOMPLETE / NOT FULLY IMPLEMENTED

- Full agent/task execution pipeline
- Voice-first interaction mode
- Real permission broker
- Memory/persistence system
- Multi-agent orchestration
- Browser automation framework
- Deep task execution (multi-step workflows)
- Document/PDF intelligence
- Visual teaching capabilities
- Screen understanding (cursor intelligence, diagram explanation)
- Integrations ecosystem

### D. PLANNED BUT NOT IMPLEMENTED

- Voice input/output pipeline
- Vision capabilities
- Cursor interaction
- PDF/document understanding
- Advanced research mode
- Finance/market deep analysis
- Proactive capabilities
- Device sync
- Cross-device trust

### E. FUTURE PRODUCT IDEAS

- Visual diagram teaching (move cursor through diagram while explaining)
- Context-aware assistance (understanding active window, document, selected text)
- Screen understanding (explain what's visible, click actions)
- Personalized assistant naming (product = Cove, user's assistant = "Nova", "Atlas", etc.)
- Extensive integrations (Gmail, Slack, GitHub, Notion, Spotify, etc.)
- Cursor intelligence (point at things, user says "click that")

---

## 4. ARCHITECTURE OVERVIEW

### Main Components

#### Native macOS App (native-notch-overlay/)
**Technology:** Swift 5.9+, SwiftUI, AppKit  
**Entry Point:** `main.swift`

Directory structure:
```
Sources/CoveNotchOverlay/
├── Intent/              # Intent parsing & routing
├── Tasks/               # Task execution & state
├── Services/            # Live data providers, weather, market, time
├── Settings/            # Settings UI (Account, Privacy, Permissions, AI, General, About)
├── LocalAI/             # Apple Foundation Models integration
├── Chat/                # Conversation/chat UI
├── HoverPrompt/         # Hover state interaction
├── State/               # Application state management
├── ThinkingBorderView.swift # Semantic lighting renderer
└── main.swift           # Main entry point
```

#### Desktop Runtime (desktop/)
**Technology:** TypeScript/React (prototype), Next.js (website)  
**Status:** Architectural placeholders; not production code

```
desktop/
├── runtime/             # Core runtime orchestration (placeholder)
├── task-engine/         # Task execution (placeholder)
├── agent-engine/        # Agent orchestration (placeholder)
├── memory/              # Persistence/memory (placeholder)
├── voice/               # Voice pipeline (placeholder)
├── permissions/         # Permission broker (placeholder)
├── security/            # Security policies (placeholder)
├── overlays/            # Desktop UI surfaces (placeholder)
├── notifications/       # Notification system (placeholder)
├── integrations/        # Third-party integrations (placeholder)
├── os/                  # macOS/Windows adapters (placeholder)
├── ui/                  # UI components (placeholder)
├── prototype/           # Early Electron prototype
├── presence-prototype/  # Runtime presence visualization
```

#### Website (website/)
**Technology:** Next.js 14+, React, TypeScript, Tailwind CSS, Framer Motion

### Key Architectural Principles

1. **Typed Intent System**
   - Intents are explicitly typed (not free-text model output)
   - Router determines which capability handles each intent
   - Fallback to conversation when deterministic routing is insufficient

2. **Live Information > Model Hallucination**
   - Weather, market, time, currency use authoritative sources
   - System clock is source of truth for time
   - Providers kept internal (provider names don't leak into UI)

3. **Safety-First Action Execution**
   - Deterministic `IntentRouter` classifies actions
   - `ActionSafetyPolicy` validates actions outside the model
   - `TaskExecutor` performs operations with confirmations when needed
   - NO arbitrary shell command execution

4. **Semantic Lighting**
   - Lighting reflects task state, not provider identity
   - Perimeter-following renderer (not conic gradient)
   - Colors map to semantic meaning (processing, info, action, error, idle)

5. **Privacy by Design (Cove Local)**
   - No URLSession, no endpoints, no telemetry
   - Conversation stays in-memory only
   - Apple Foundation Models for on-device inference
   - No logging or tracking

---

## 5. CURRENT TESTING INFRASTRUCTURE

### Swift Tests (66 files in native-notch-overlay/Tests/)
- **IntentRouterTests** — intent parsing & routing
- **TaskPresentationTests** — task state & UI presentation
- **HoverInteractionStateMachineTests** — hover state transitions
- **ThinkingBorderRenderingTests** — semantic lighting
- **NativeEditingTests** — editing capabilities
- **SemanticLightingStateTests** — lighting state transitions
- **FileOperationTests** — file handling
- **StructuredLocalActionTests** — local AI action planning
- **ConversationPresentationTests** — conversation UI
- **CapabilityRoutingTests** — routing to appropriate handlers

### How to Run Tests
```bash
COVE_RUN_LOCAL_AI_TESTS=1 swift test --filter CoveLocalTests/testLiveCoveLocalInferenceWhenExplicitlyEnabled
```

---

## 6. IMPORTANT ARCHITECTURAL DECISIONS

### Time Handling (Deterministic)
- Uses Foundation TimeZone for accuracy
- No model hallucination of time
- Handles DST, calendar boundaries, timezone comparisons
- Specific city/timezone routing (Tokyo → Asia/Tokyo, etc.)

### Live Data Presentation
- **Internal:** Provider names (Open-Meteo, Gold API, ExchangeRate-API)
- **External:** Clean user-facing response without provider names
- Validation layer ensures cleanliness

### Semantic Lighting
- Connected to **typed task state**, not arbitrary model output
- Perimeter renderer specifically tuned to notch shape
- DO NOT replace this system casually

### Local AI Decisions
- Apple Foundation Models only (macOS 26+ requirement)
- NO arbitrary model-generated commands
- Action planning produces structured `GeneratedLocalActionPlan`
- All actions converted to existing `TaskType` and validated by `ActionSafetyPolicy`
- Defense-in-depth: safety check at planning, execution, and result stages

---

## 7. FUTURE DIRECTIONS (DO NOT IMPLEMENT NOW)

### Phase 5: Local Runtime Lifecycle
- Core runtime process management
- Local configuration persistence
- Device identity
- Model routing
- Event routing
- Execution orchestration

### Voice-First Interaction
- Natural voice input/output
- Conversational interaction through Bluetooth headsets
- Wake detection and voice identification (optional)
- Clear recording indicators
- Push-to-talk fallback
- Microphone permission isolation

### Vision & Screen Understanding
- Cursor targeting and positioning
- Mouse movement, clicking, scrolling
- Visible UI element understanding
- Screen context capture
- Visual grounding
- Permission/safety boundaries

### Visual Teaching Mode
- Understand diagrams and visual content
- Move cursor through components while explaining
- Visual highlighting and indication
- Support for: charts, graphs, circuit diagrams, engineering diagrams, code architecture
- Interactive explanation (vs. just describing)

### PDF/Document Intelligence
- Document summarization
- Section extraction
- Question answering over documents
- Diagram understanding
- Table understanding
- Citation-aware answers
- Document comparison
- Search within documents
- Study mode support
- Follow-up questions

### Multi-Agent Orchestration
- Specialized internal agents (research, browser, document, coding, visual, scheduling)
- Transparent to user ("ONE Cove" feeling)
- Internal: agents handle specific domains
- External: user sees unified assistant

### Research & Decision Mode
- Multi-step research workflows
- Information collection and comparison
- Tradeoff analysis
- Decision-useful results (not just search results)
- Current pricing and availability

### Deep Task Execution
- Multi-step workflows with progress indication
- Understanding/Planning/Comparing/Checking/Preparing steps
- Execution history preservation
- Task resumability

### Integration Ecosystem
- Communication: Email, Slack, Teams, Telegram, messaging
- Productivity: Google Calendar, Drive, Notion, Linear, Jira, Asana, Trello
- Development: GitHub, GitLab, Vercel, cloud services
- Media: Spotify, YouTube, podcasts
- Finance: Market data, financial information, news
- Native: macOS apps, files, system capabilities, audio, browser

### Personalization
- Product brand: Cove
- User's assistant name: Customizable (Nova, Atlas, Friday, etc.)
- Extends to: notch appearance, voice personality, onboarding, visual identity

---

## 8. DEVELOPMENT PHILOSOPHY (CRITICAL)

### When Resuming Development (Mid-May 2027)

1. Inspect the existing repository
2. Understand current architecture
3. Identify existing implementations
4. Avoid unnecessary rewrites
5. Preserve working functionality
6. Add tests for new behavior
7. Build and test before declaring success
8. Never claim a feature works without validation

### Preferred Flow for Features
```
Typed intent
→ Planning/routing
→ Explicit capability/tool
→ Validation
→ Permission/approval (when necessary)
→ Execution
→ Progress events
→ Result
→ Presentation
→ Logging/history
```

### What NOT to Do (FROZEN until May 2027)
- ❌ Redesign the macOS notch UI
- ❌ Rewrite existing task/intent routing
- ❌ Delete working code
- ❌ Restructure repo unnecessarily
- ❌ Implement future roadmap features
- ❌ Refactor just to match personal preference
- ❌ Start building the website
- ❌ Begin the agent system

---

## 9. SAFETY & TRUST PRINCIPLES

1. **Deterministic Actions Only**
   - No free-text command generation
   - Explicit typed capabilities
   - Validation outside the model

2. **Confirmation for Sensitive Actions**
   - Sending messages
   - Deleting files
   - Financial transactions
   - System changes
   - Account modifications

3. **User Remains in Control**
   - Never silently perform actions
   - Clear communication of intent
   - Easy pause, stop, deny
   - Permission levels (Ask Always, Ask Important Only, Autonomous)

4. **Privacy First**
   - No telemetry (for local functionality)
   - Conversation stays local
   - Explicit permission for screen access
   - No upload without consent

---

## 10. PRODUCT PRINCIPLES (PRESERVE ALWAYS)

1. Cove is an **assistant**, not merely a chatbot
2. User asks for an **outcome**, not a technical workflow
3. Cove determines **how** to accomplish the outcome
4. **Complexity is hidden** whenever possible
5. **The notch stays clean**
6. Rich task interaction happens **elsewhere on the desktop**
7. **Live/current information** comes from authoritative sources
8. Model **never fabricates** current data
9. Actions require **permissions, validation, confirmation**
10. **No arbitrary model-generated shell commands**
11. Cove should be **fast**
12. Cove should feel **trustworthy**
13. **ONE assistant** (even if multiple internal workers)
14. Personalization is **user-controlled**
15. Product remains **native & elegant** (not a browser clone)

---

## 11. EXISTING DOCUMENTATION

### In Repository
- `README.md` — Project overview
- `ROADMAP.md` — Product roadmap
- `VISION.md` — Product vision statement
- `native-notch-overlay/LOCAL_AI.md` — Cove Local architecture
- `desktop/README.md` — Desktop architecture
- `desktop/*/README.md` — Module-specific docs (placeholders for future)
- `website/README.md` — Website project info

### Test Documentation
- Inline Swift tests with clear naming
- Test classes describe specific behaviors

---

## 12. TRANSITION TO DEVELOPMENT (May 2027)

When you resume work:

1. **Read this file** to restore context
2. Check `git log` for recent decisions
3. Read the existing code comments and test names
4. Review the Swift module structure
5. Understand the existing task routing system
6. Study the semantic lighting implementation
7. Look at the local AI integration pattern
8. Check which tests pass/fail
9. **Ask yourself**: "What's the smallest valuable next step?"
10. Build incrementally

**Important**: This repository contains working code. Respect the existing architecture. The goal is to add capabilities, not to rewrite everything.

---

## 13. COMMERCIAL MODEL (Future)

### Concept
- **FREE**: Limited monthly credits (enough to experience Cove)
- **PAID**: Substantially more usage, additional capabilities, higher limits

### Potential Features
- Monthly credit allowance
- Additional credit purchases  
- Usage dashboard
- Billing management
- Plan upgrades
- Usage history

**Important**: Exact pricing and limits are NOT finalized. Do not invent final pricing.

---

## 14. FROZEN STATUS

**COVE DEVELOPMENT IS FROZEN UNTIL MID-MAY 2027**

Reason: UG exam preparation

**During freeze**:
- ❌ Do NOT implement future features
- ❌ Do NOT redesign the UI
- ❌ Do NOT restructure the codebase
- ❌ Do NOT make speculative changes
- ✅ Maintain this documentation
- ✅ Review architecture
- ✅ Understand existing code
- ✅ Plan future work

When development resumes, we continue from this existing codebase.

---

## 15. KEY FILES TO UNDERSTAND

### Swift (Native macOS)
- `native-notch-overlay/Sources/CoveNotchOverlay/main.swift` — entry point
- `native-notch-overlay/Sources/CoveNotchOverlay/Intent/` — intent routing
- `native-notch-overlay/Sources/CoveNotchOverlay/Services/` — live data providers
- `native-notch-overlay/Sources/CoveNotchOverlay/LocalAI/` — Apple Foundation Models
- `native-notch-overlay/Sources/CoveNotchOverlay/ThinkingBorderView.swift` — semantic lighting

### Website
- `website/app/page.tsx` — homepage
- `website/app/layout.tsx` — layout
- `website/app/components/` — reusable components

### Documentation
- `VISION.md` — Product vision
- `ROADMAP.md` — Next sprint directions
- `desktop/README.md` — Desktop architecture overview

---

## 16. CONTACT & CONTEXT

**Author**: Aneesh Chummalkar  
**Project**: Cove  
**Repository**: AneeshChummalkar/Cove  
**Current Status**: Frozen for UG exam prep  
**Resume Date**: Mid-May 2027  

---

**This document is the source of truth for Cove's product context, architecture, and development philosophy. When development resumes, refer to this file to restore full context.**
