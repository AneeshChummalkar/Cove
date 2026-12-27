# Performance and quality evidence

Recorded 27 December 2026. This register separates measurements, founder observations and proposed evaluation work. It establishes no Skydive benchmark or promised release performance.

| Evidence | Conditions / scope | Result / limit |
| --- | --- | --- |
| Current composite regression suite | Task 03C plus recovered composer; installed macOS/Xcode environment; ordinary opt-ins disabled | 352 tests, 8 skipped, 0 failures; about 5.4 seconds of test execution in the initial fresh Task 02 run, not app inference latency |
| Isolated Task 03C staged tree | Temporary verification copy, ordinary opt-ins disabled | 336 tests, 8 skips, 0 failures; about 5.3 seconds of test execution |
| Historical local streaming smoke | Fixed nonsensitive prompt, Apple system model; earlier checkpoint records | Single total-generation samples around 2.8–6.5 seconds across runs; uncontrolled conditions, not a repeatable distribution or regression attribution |
| Historical local selected-connection smoke | Fixed prompt on an eligible ready host | Nonempty generation passed in earlier recorded runs; no fresh hardware run in Task 02 |
| Founder intelligence observation | Task 01 manual report | Functional B PASS, but default reasoning and request processing unsatisfactory; no measured accuracy score or established root cause |
| Founder stability/GUI | J/K PASS, A/F FAIL | Reported observations, not CPU/memory/energy/animation-frame or universal reliability measurements |

No current peak memory, sustained CPU, energy, p50/p95 inference latency, task-accuracy distribution or comparative Skydive numbers are established. The January 24, 2027 target is a schedule goal, not a performance guarantee. The four-second placeholder cycle is an approved UI requirement; exact letter cadence/reference dimensions remain unmeasured.

## Proposed evaluation design (not an approved implementation task)

Use fixed nonsensitive held-out tasks and declared hardware/OS/model/build, consent/permission conditions, cold/warm state, repetitions, failures and tool availability. Measure understanding/classification/model choice/planning/action/verification/reporting separately; distinguish executor latency from inference and UI latency. Include no-action/denial/clarification, cancellation, stale-output and partial-failure cases. Record task success, unsafe/invalid actions, false-success rate, corrections, resource peaks and responsiveness under long drafts and concurrent requests.

Propose thresholds only after measurements and founder acceptance of workload/hardware. Do not train/install models or buy services/compute from this document. Never optimize by weakening privacy, timeouts, confirmation or verification. Report feasibility/scope risks honestly rather than manufacturing numbers to fit the target.

## Follow-up local gate observation — 27 December 2026

Fresh full local suite: 352 XCTest cases, eight intentional opt-in skips, zero failures; reported test duration 5.437 seconds (5.468 overall), test build 0.72 seconds. Separate incremental build: 0.41 seconds. Exact commands and initial sandbox cache blocker are in PROJECT_STATE.md. These are single development gate observations, not inference latency, resource measurements, a benchmark comparison or a release performance guarantee.
