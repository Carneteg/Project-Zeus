# 279/280: controlled model fixtures on populated databases

Owner request: investigate run 42803308583 (run 18), correct the cause in a PR,
retain every test, obtain green CI and a new hash-bound DRIFT_JA. Base main
`9d36c68177c369e4b4912f2a75defa0644f2c40f`. Codex internal verification.

## Evidence and diagnosis

Job 129786146364 stopped before apply: `zeus_selftest_utforska_226` returned
14/36. The production runner intentionally prints counters, not individual
test details. No per-case production transcript is claimed here.

279 already replaces the historical exploration assertions with objective
selection assertions. The failure therefore cannot be dismissed as the runner
accidentally executing only the historical function.

The replacement still assumes a controlled Sonnet/Kimi candidate population.
Its key fixture adds missing credentials for three providers, but leaves other
already active providers eligible. 279's role-receipt fixture correctly makes
those additional providers selectable too. A cheaper eligible MiMo model then
wins, while the comparison fixture insists on Sonnet. This is a fixture
population defect, not evidence that preferring the cheaper eligible model is
a runtime bug.

Read-only production metadata confirmed additional active project providers.
No Vault value, access token, model prompt or customer content was read.
On network-isolated PostgreSQL16, unmodified279 produced36/36 on an empty key
population and17/36 with synthetic active provider metadata. The latter shows
19 failures caused by a cheaper eligible MiMo candidate. This reproduces the
failure class; it is explicitly not an exact replay of production's22 rows.
227's controlled sibling fixture similarly produced6/23 with that population.

## Correction and preserved scope

Within the EXISTING inner rollback blocks of226 and227, set the project
workspace's allowed-provider fixture to Anthropic, Moonshot and Vertex EU.
Their original model comparisons, budget boundaries, negative cases and all
36+23 returned test cases remain intact. No runtime selector, price, actual
credential, connection gate, authorization rule or budget limit is changed.

280 replaces those same test functions again. The identical fixture setup is
therefore carried into280; otherwise the next migration would reintroduce the
defect. SQL281 is byte-identical. Historical installed migrations remain intact;
279 and280 are not installed and receive new candidate hashes.

## Regression and rollback

`tests/db/fixture_population_279.sql` runs after279 and again after280. It:

- Adds synthetic key metadata for all existing providers, with no Vault values.
- Proves an additional cheap provider is eligible outside the controlled tests.
- Runs all36+23 cases twice, with exact case identities and full public/Vault
  table fingerprints unchanged after each call.
- Removes each fixture fix in a nested transaction and requires the old
  population bug to become red without dropping a case.
- Reverses the real runtime cost ordering and requires the retained cases to
  detect it, then restores the exact function definition.
- Confirms test isolation does not restrict the real selector afterwards.

The five279 suites passed36/36,7/7,9/9,7/7,23/23 in a populated isolated clone.
Forward279→280→281 and reverse281→280→279 were replayed against the read-only
production function/ACL/owner/index snapshot. Exact catalog restoration passed.
Recovery packages and their hashes are regenerated for the new candidate
states;278's historical recovery is unchanged. These are isolated catalog
proofs, not a production installation or a full production-data copy.

A rollback-only probe of the existing Supabase17.11 development branch was
requested. Its execute_sql confirmation EXPIRED; no successful native execution
or native result is claimed. The branch's precheck had zero active tasks/cron
and no279 ranking function. No new branch/cost reservation was created.

## Deployment gate

The old279/280 approvals authorize DIFFERENT SQL bytes. Preserve them under
`ersatta_godkannanden`, remove them from the executable approval list, and put
the new concrete hashes under `foreslag_drift_ja` with `godkand=false`.
The preparer must reject these candidates until Tobias explicitly approves
the new hashes. A correction request is not fabricated consent to SQL bytes
that did not exist when the request was made.281's existing approval is unchanged
but its prerequisites prevent it being installed ahead of279/280.

Critical deployment risk remains: altered DDL, shared test-fixture policy rows
and the existing recovery chain. Before production: actual new hash-bound ja,
current main/head CI, required isolated/native evidence, normal rollback-only
production dry run, postflight, stored SQL checksum and unchanged expected
advisors. No automatic workflow start or retry is authorized by this PR.
Existing cloud pause and unrelated PRs remain untouched. No test is removed.
