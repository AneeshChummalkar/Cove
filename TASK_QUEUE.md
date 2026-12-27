# Explicit engineering task queue

Recorded 27 December 2026. The Task 02 preparation and proposed-task entries below retain historical planning context; the current requested sequence and stage 1 entry supersede their older next-task assumptions. The broader sequence includes outside-notch replies, intelligence/execution reliability and privacy-aware monitoring. Stage 1 only was a run-specific orchestration scope, not a requirement to re-approve later bounded local stages. Each stage still needs its own evidence and safety checks; none of that authorizes new permissions or unsafe actions. States: PROPOSED, APPROVED, IN_PROGRESS, BLOCKED, VALIDATION_PENDING, COMPLETE. Only APPROVED scopes may begin implementation; IN_PROGRESS means an already approved task being executed. Direction approval and a release target do not approve all feature work. Reconcile snapshot status with Git evidence as described in PROJECT_STATE.md.

## COVE-1.0-T01 — recovered draft and founder validation

- State: BLOCKED (full acceptance); composer K is founder-passed and its development source checkpoint is preserved.
- Objective/scope: bounded multiline composer and Task 01 smoke evaluation of the existing baseline.
- Non-goals: full parity, old capsule redesign, new intelligence/voice/monitoring.
- Dependencies: Task 03C baseline; native notch/composer.
- Acceptance: text/focus/selection/scroll/submit/cancel retained and A–K outcomes recorded; full acceptance is not met because A/F failed.
- Required tests: PromptDraftTests, NativeEditingTests, hover/lighting/presentation coverage, full Swift suite/build/parser and founder GUI checks.
- Approval: implementation/recovery authorized; Task 02 explicitly authorizes preserving defects, not declaring Task 01 accepted.
- Evidence: docs/engineering/TASK_01_RECOVERY.md, composer product checkpoint in PROJECT_STATE.md; 16 draft tests and founder K PASS.

## COVE-1.0-T02 — development checkpoint and infrastructure

- Historical preparation scope: documentation review/checks and staging of the 15 listed candidates only. Current local evidence: all three checkpoints exist, with documentation commit `f854c1d3abdd5781b1868234578bc602a5e6ba94`; remote publication remains unverified. Historical staging permissions are not current-run instructions.
- Original Task 02 objective/plan (historical): preserve Task 03C, recovered composer/evidence, shared Codex–Copilot workflow and updated product direction; three separately reviewed commits; conditional branch push. Current review does not execute the Git steps.
- Non-goals: repair/redesign A/F, improve inference, install dependencies/models, reconstruct UI, implement voice/monitoring/control or any next feature.
- Dependencies: expected repository/inventory; development-only acceptance exception recorded in the sourced plan; successful automated/security gates.
- Acceptance: two source checkpoints plus separate documentation checkpoint, sanitized founder/known-issue evidence, coherent instructions/roadmap/queue, clean intended tree, full validation, no secrets, and verified authorized remote branch HEAD after any push.
- Required tests: full Swift suite/build, parser on every source/test file, tracked/untracked/staged whitespace, candidate credential scan, doc/link/authorization consistency, commit memberships and final remote HEAD. No new runtime claims inferred from historical tests.
- Provenance: the sourced Task 02 plan described three reviewed checkpoints and a conditional branch push. The run-specific review boundaries apply temporarily to these Codex runs; they do not revoke the historical plan or create a permanent product decision. The current preparation explicitly permits staging the 15 documentation candidates after checks; earlier review passes left the index untouched. No commit/push is permitted in this run. No push approval is inferred from this review or from passing gates.
- Evidence: source SHAs, earlier checks and the subsequent full local gate results in PROJECT_STATE.md; acceptance/recovery/protocol documents. Determine final delivery from Git rather than invent a future/self SHA here. Matching final remote HEAD and intended three commits satisfy the pending transport gate; no duplicate work or fourth documentation commit is authorized.

## COVE-1.0-T03 — file-execution and intelligence evidence audit

- State: PROPOSED; NOT APPROVED for implementation.
- Objective: reproduce the reported no-action file request safely and establish stage-specific evidence before proposing a repair.
- Scope: fixed nonsensitive reproductions in a disposable directory; separately inspect understanding, intent classification, model selection, action planning, execution, verification and failure reporting; record quality complaints as test cases and identify missing verification coverage.
- Non-goals: inferred root causes, personal-file changes, broad UI/voice/monitoring work, model installation/training, quality/parity claims or unbounded autonomous actions.
- Dependencies: Task 02 delivery evidence and separate founder approval of exact audit/repair boundaries.
- Acceptance: reproducible outcome or precisely documented reproduction blocker, sanitized stage evidence, no false success, a bounded proposed fix/evaluation plan. Repair implementation requires inclusion in a separately approved scope.
- Required tests: focused intent/planning/execution/verification regressions, full native suite/build, permission-denied/cancel/failure and live disposable-workflow checks when authorized.
- Approval status: proposal only.
- Completion evidence: none; founder F failure and unsatisfactory intelligence are starting observations, not diagnoses.

## COVE-1.0-UI-01 — approved direction to executable interface specification

- State: PROPOSED; NOT APPROVED for implementation.
- Objective/scope: turn DECISIONS.md interface requirements into measured/reference-independent acceptance cases and a bounded reconstruction plan.
- Non-goals: claiming measured Skydive dimensions/internal architecture, keeping the obsolete orbit/prompt logo as the target, creating a suspended Chat panel, or silently implementing the full redesign.
- Dependencies: Task 02; separate founder approval; explicit desktop/permission/state acceptance scope.
- Acceptance: testable states for dynamic notch/translucency, microphone placement, founder-specified four-second placeholder cycle and typing/deletion, contextual scroll surfaces, menu-bar management/monitoring indicator and separate Settings; exact unspecified measurements remain labeled unknown or design choices.
- Required tests: geometry, editing/accessibility/focus, mode/cancel/error recovery and physical GUI scenarios, plus existing native regressions for any approved implementation.
- Approval status: product direction confirmed, executable task not yet approved.
- Completion evidence: none.

## LEGACY-03D — COVE Mind preparation

- State: PROPOSED; NOT APPROVED for implementation.
- Objective/scope: audit intelligence architecture; specify natural-language intent, contextual reasoning, requirement extraction, model/tool selection, structured multistep planning and separate reasoning/local-quality/resource evaluations.
- Non-goals: training/installing models, voice/Cartesia, screen monitoring, UI reconstruction, broad tool privileges, opaque reasoning disclosure or parity claims.
- Dependencies: known file/quality/verification issues and representative evaluation set; separate founder-approved task specification/budget/license scope.
- Acceptance: stage-specific capability/evaluation plan with privacy, resource, failure and verification gates; no model quality inferred from source presence.
- Required tests: representative intent/planning/tool-selection/evidence fixtures; latency/resource/accuracy measurements on declared hardware when separately authorized.
- Approval status: proposal only; the approved product requirement does not begin Task 03D.
- Completion evidence: none.

Other roadmap families are not executable approvals. Create their complete task records (objective, scope, non-goals, dependencies, acceptance, required tests, approval and evidence) before seeking task authorization. Stop after Task 02 delivery; do not autonomously promote proposed tasks.

## COVE-1.0-UI-01 / stage 1 — clean composer and idle placeholder

- State: VALIDATION_PENDING (implementation and automated gates complete; manual GUI/accessibility acceptance outstanding); stage 1 was selected as the implementation run's orchestration scope within the broader requested sequence after Task 02's local checkpoint.
- Scope: remove legacy prompt identity/decorative lighting from runtime presentation; clean compact composer, display-only “Control computer” placeholder with approximately four-second holds and letter typing/deletion; pause/reset on focus/draft/visibility changes, respect reduced motion, preserve bounded native editing and accessibility.
- Non-goals: external reply surfaces, intelligence/execution repair, screen capture/monitoring, voice, exact proprietary parity, installs/network/settings/permission changes or Git staging/commit/push.
- Acceptance/tests: deterministic placeholder lifecycle tests, native editing/draft regressions, relevant/full local suite, parser/build/whitespace; actual GUI appearance/accessibility/IME/display behavior remains separately observed evidence.
- Later stages: replies outside the notch, intelligence/execution reliability and explicit privacy-aware monitoring are part of the broader requested sequence; each receives separate testing and verification, without a blanket re-approval requirement for later bounded local stages. Stage 1-only orchestration was not a user revocation. Existing A/F and quality/privacy limitations remain open; safety/permission boundaries still apply.

Stage 1 automated evidence: six new placeholder tests; focused suite 58/0 failures; full suite 358 cases/eight intentional opt-in skips/zero failures; build and 118-file parser passed. See PROJECT_STATE.md for commands and manual checks. No later stage starts from these results.

## Outside-reply increment / stage 2

- State: VALIDATION_PENDING (implementation and automated tests complete; real GUI/accessibility/display acceptance outstanding); bounded continuation of the requested sequence, preserving unstaged stage 1.
- Scope: route actual conversation replies/errors and task results to one reusable native reply-only surface outside the notch; retain complete long text, request ownership, stable streaming updates, explicit close/Escape, native selection/accessibility, screen-safe placement and display-change recovery. Keep existing task dispatch, confirmation and stage 1 editor behavior.
- Interim limits: current coordinator is single-owner; a new submission cancels/replaces the current presentation, and the UI blocks new prompts while processing. The current surface retains the latest submission's results only, not concurrent task history. The notch still carries progress/confirmation and Settings. These do not satisfy the requested composer-only/multitask design.
- Non-goals: concurrent scheduling, mic/voice/listening, menu-bar migration, model/credential/keychain changes, misrouting repairs, capture/monitoring, live model/network probes, OS/settings/permissions, Git writes or restarting PID 9972.
- Acceptance: tested result routing and single-owner lifecycle, no timer loss of completed replies, streaming deduplication/stale suppression, clear/dismiss/replacement, long/error/multistep content, geometry and display loss/recovery, existing editor/task/confirmation regressions, full local suite/build/parser/whitespace and documentation checks. Actual GUI remains unverified until observed.
- Next sequential work after this report: composer-only notch and concurrent prompts/multiple task lifecycles; menu-bar C management and right microphone/voice/listening; intelligence/execution reliability including reported reply-OK misrouting and credential-prompt observation; explicit privacy-aware monitoring. Sequence safely with evidence, no blanket permission expansion or proprietary-parity claims.

Stage 2 automated evidence: 11 new reply tests; focused 72/0 skips/0 failures; full 369/eight opt-in skips/0 failures; final build 0.46 seconds; 121-file parser passed. Manual GUI acceptance remains outstanding. See PROJECT_STATE.md for exact commands, initial corrected diagnostics, provenance and limitations. Stop after this increment’s report; no later feature is implemented in this pass.
