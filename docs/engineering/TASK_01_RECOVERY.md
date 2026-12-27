# COVE 1.0 Task 01 — sanitized recovery and founder evidence

Recorded 27 December 2026 during the authorized Task 02 development checkpoint. This file retains implementation identity and validation outcomes, not private transcripts, credentials, personal files or raw runtime logs.

## Recovery boundary

The multiline-draft work was interrupted. At Task 02 entry, the repository contained the expected 29 Task 03C files and four recovered composer files on `fix/capsule-lighting-sync` at `c996e1a`. No assumption is made about recovery operations not recorded here. The existing files were reviewed and preserved in place; no reset, clean, stash, branch switch or unrelated replacement was used.

| Recovered file | SHA-256 at Task 02 entry |
| --- | --- |
| `native-notch-overlay/Sources/CoveNotchOverlay/HoverPrompt/HoverPromptView.swift` | `81281f2b12c66017882c43132d0943ba91793fa8dd1c1dce5cffc5237bfff246` |
| `native-notch-overlay/Sources/CoveNotchOverlay/HoverPrompt/PromptDraftSizing.swift` | `2109b8ff005f843c629427b5524a4aaf6dc5a5e8f06775f774c4dd35d238bc7a` |
| `native-notch-overlay/Sources/CoveNotchOverlay/main.swift` | `a17c017629e801cb0201d254f9baac5ba0c12375243f67cd850ffc42890e3cea` |
| `native-notch-overlay/Tests/CoveNotchOverlayTests/PromptDraftTests.swift` | `495cd1a6ffe8df25a6d3a5eb3e9c622e268c431c1f540e06a55f51a663e24f68` |

The composer wraps native text, grows within a screen-relative cap, then scrolls. It retains the existing text view, selection/focus and undo behavior. Return submits, Shift-Return inserts a newline, and Escape dismisses; marked-input composition is protected. The current sizing policy (up to 320 points, screen-relative bounds) is this implementation's policy, not a measurement of Skydive. This baseline still contains the legacy capsule design and orbital lighting; preserving it does not approve it as the target interface.

## Founder Task 01 results

These are founder-reported manual outcomes supplied with the Task 02 directive. They are not independently replayed GUI results from this checkpoint run.

| Check | Result | Qualification |
| --- | --- | --- |
| A Capsule interface | FAIL | Existing appearance is obsolete under the newly approved direction |
| B Local intelligence | PASS | Functional pass does not establish satisfactory reasoning quality |
| C Calculation | PASS | Founder-reported |
| D Application launch | PASS | Founder-reported; no universal process-state verification claim |
| E Website navigation | PASS | Founder-reported |
| F File execution | FAIL | Request produced no observable action; exact cause unestablished |
| G Cancellation and recovery | PASS | Founder-reported |
| H Privacy | PASS | Observational only; not a network-denial/security audit |
| I Settings lifecycle | PASS | Founder-reported |
| J Stability | PASS | No numerical resource/reliability benchmark supplied |
| K Multiline composer | PASS | Founder-reported; also covered by deterministic native editor tests |

Additional founder observation: default intelligence and request-processing quality are unsatisfactory. No quantitative accuracy score, failing request transcript, file path, permission diagnosis, model defect or routing root cause is inferred from that statement.

**Task 01 is not fully validated.** A and F remain failed, and intelligence quality and independent execution coverage need further work. The Task 02 directive permits preserving this development baseline despite these documented defects, superseding the former all-pass checkpoint requirement for development only. Release acceptance is not waived.

## Fresh automated evidence

The composite working tree passed 352 tests, with 8 intentional opt-in skips and zero failures; Swift build passed; all 116 source/test Swift files passed parser validation; tracked and untracked whitespace checks passed; the targeted high-confidence credential scan found no candidates. Sixteen PromptDraftTests exercise native editor behavior, reflow, scrolling, focus/selection, undo/redo, marked text, submit/dismiss semantics and deferred height callbacks. No assertions were weakened or production repair performed during Task 02.

The skipped tests are live local identity, live local streaming, selected-local connection, live currency/market/weather, real app launch and real Spotify open/quit. They require explicit hardware/network/desktop-side-effect flags. This run did not enable those flags, initiate paid probes, install dependencies, modify OS settings or claim fresh GUI validation.

Known failures must be carried into PROJECT_STATE.md, TASK_QUEUE.md and docs/engineering/KNOWN_ISSUES.md. Future investigation must evaluate request understanding, intent classification, model selection, planning, execution, verification and reporting separately. Model/provider acceptance is never evidence that a desktop action occurred.
