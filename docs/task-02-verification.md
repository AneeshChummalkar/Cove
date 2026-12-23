# Task 02 verification notes

Explicit compound clauses are validated as a whole before execution. Unrecognized clauses reject the instruction rather than executing its recognized prefix. Recognized execution failures preserve the executor error; the existing presentation sequence continues to subsequent independently validated actions. Quit and lifecycle confirmation requirements are unchanged.

Duplicate delivery must reuse the submission UUID. A fresh submission receives a fresh UUID and may repeat the same text. IDs are retained for the coordinator lifetime; callers must not reuse an ID for a different request.

## Integration skips

The default suite intentionally skips these opt-in tests:

- CoveLocalTests.testLiveCoveLocalInferenceWhenExplicitlyEnabled: requires installed, available Apple system model; enable COVE_RUN_LOCAL_AI_TESTS=1.
- CoveLocalTests.testLiveCoveLocalIdentityWhenExplicitlyEnabled: same requirement. Prior opt-in run failed the model-disclosure assertion: “Which AI model are you?” returned only the Cove product identity. AIService.identityInstructions explicitly requires distinguishing product and underlying model. The assertion remains unchanged; this is an observed model instruction-following limitation, with no evidence establishing a routing regression.
- CurrencyExchangeProviderTests.testLiveCurrencyProviderWhenEnabled: external network/service availability; enable COVE_RUN_LIVE_INFORMATION_TEST=1.
- LiveInformationProviderTests.testLiveMarketProviderWhenEnabled: external market service; same flag.
- WeatherProviderTests.testLiveWeatherProviderWhenEnabled: external weather service; same flag.
- TaskExecutorTests.testRealApplicationLaunchWhenEnabled: launches Safari and Finder; requires COVE_RUN_APPLICATION_INTEGRATION_TEST=1.
- TaskExecutorTests.testRealSpotifyOpenQuitAndCloseWhenEnabled: opens and quits Spotify, also requires Spotify installed. Do not enable during unrelated desktop work. Existing integration expectations may need separate review against current confirmation requirements.

The prior opt-in run passed inference and all three live-data checks; identity failed. These results are observations from that run, not guarantees of current service availability.

## Safe manual verification

Record running applications first. Save work; avoid closing existing windows. Submit “Open Safari and Finder” once and verify both become available without extra launches. Submit a conversational question containing those names and verify no activation or launch occurs. Quit only applications launched specifically for verification, using normal macOS controls.

For Spotify, record whether it is running and whether playback is active. With user consent to audible playback, submit “Play music on Spotify”; verify actual playback and any reported errors. Restore the previous playback state afterward. Test “Quit Spotify” only after saving work and explicitly accepting Cove's confirmation. Cancel first to verify cancellation has no effect. Do not use the bulk real-application test as a substitute for this controlled procedure.

## Capability mechanisms

Application opening and websites retain UniversalOpenResolver; quitting retains ApplicationQuitResolver and confirmation; Spotify retains the open resolver playback path; calculation retains DeterministicCalculator; weather and markets retain live-information classification and provider execution. Source preservation and mocked tests do not establish live desktop verification.

## Final closure observations

Expanded submission-spy coverage includes all supplied malformed/ambiguous compound examples, unknown `perform` clauses, comma-separated explicit actions, mixed calculator/application commands, first-action failure, second-action failure, duplicate delivery during execution, and independent repeated submissions. Default run: 209 tests, 7 skipped, zero failures. Safe opt-in run before the last added failure test: 208 tests, 2 skipped, zero failures. Identity passed this time without changing its assertion; the prior failure remains an intermittent model instruction-following observation, not a demonstrated routing regression.

Spotify's existing play path opens a Spotify search URI (or web search fallback); it does not verify audible playback. No manual desktop changes were performed in this pass.

The inherited-target gap is now closed at submission preflight: every open/quit target must match the existing installed-app inventory or registered alias, or an existing supported destination category for opening. Fuzzy application lookup and implicit web-search fallback do not qualify. Every task passes the safety policy before presentation, and calculator expressions must evaluate successfully. Both deterministic and model-planned task arrays pass this gate before the first action is presented. Confirmation remains required where previously required.

Final target-validation run: 210 default tests, 7 skipped, zero failures; build and whitespace checks passed. Safe opt-in live-data run: 30 tests, zero skips or failures. Local-model tests were not rerun in this targeted pass; the prior passing run and intermittent identity failure remain recorded above. Real desktop tests remain opt-in and were not run.

Strict validation intentionally refuses unknown names and fuzzy misspellings before execution; users must use installed application names, registered aliases, named websites, or resolvable local destinations. Installed applications can still disappear between validation and execution; executor errors remain authoritative. Registry-backed submission spies cover unknown first/last targets, unsupported operations following valid targets, malformed lists, aliases and ordered valid lists.
