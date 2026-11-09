# M1 testkvitton

Kodbas: `3efbfd2d0a38e5c85bde8609213371917fe34c9d`. Befintliga lokala prov, inte full CI eller produktionsprov. Governance 3/3 redovisas i M1_3_GOVERNANCE.md; följande är faktiska övriga utskrifter.

## m1-recovery/source/agents/dispatcher-tests.txt

```text
test_a_042_retry_after_a_claimed_failure_is_not_ej_claimad (cloud.test_v172_dispatch.V172Dispatch.test_a_042_retry_after_a_claimed_failure_is_not_ej_claimad) ... ok
test_a_runtime_failure_after_claim_is_misslyckad (cloud.test_v172_dispatch.V172Dispatch.test_a_runtime_failure_after_claim_is_misslyckad) ... ok
test_a_task_that_was_never_claimed_is_ej_claimad_and_can_be_requested_again (cloud.test_v172_dispatch.V172Dispatch.test_a_task_that_was_never_claimed_is_ej_claimad_and_can_be_requested_again) ... ok
test_an_unreadable_task_never_turns_into_ej_claimad (cloud.test_v172_dispatch.V172Dispatch.test_an_unreadable_task_never_turns_into_ej_claimad) ... ok
test_cancellation_still_ends_the_run_through_klar (cloud.test_v172_dispatch.V172Dispatch.test_cancellation_still_ends_the_run_through_klar) ... ok
test_invalid_input_never_reaches_the_database (cloud.test_v172_dispatch.V172Dispatch.test_invalid_input_never_reaches_the_database) ... Invalid korning_id or GitHub run id
ok
test_start_comes_first_with_the_exact_run_and_the_task_is_targeted (cloud.test_v172_dispatch.V172Dispatch.test_start_comes_first_with_the_exact_run_and_the_task_is_targeted) ... ok
test_stopped_before_start_ends_without_claim_and_without_klar (cloud.test_v172_dispatch.V172Dispatch.test_stopped_before_start_ends_without_claim_and_without_klar) ... ok

----------------------------------------------------------------------
Ran 8 tests in 0.004s

OK
Run was stopped before claim
```

## m1-recovery/source/skills/TEST_RECEIPT.md

```text
# M1.2 existing-test receipt

Pinned source: 3efbfd2d0a38e5c85bde8609213371917fe34c9d.
Command: PYTHONPATH=cloud python3 -m unittest discover -s cloud -p test_project_context.py -v
Executed locally in m1-recovery/source/skills on 2026-11-09; no network, model, or production calls.

test_bad_path_fails_before_model ... ok
test_changed_bytes_fail_closed ... ok
test_json_expansion_over_shared_block_limit_fails ... ok
test_production_worker_binds_context_to_agent_reviewer_and_checkpoint ... ok
test_prompt_markers_and_tool_request_stay_inside_digest_bound_json ... ok
test_same_model_neutral_context_contains_files_and_build ... ok

Ran 6 tests in 0.002s. OK. Exit code 0.

Git blob IDs returned by exact-commit GitHub reads:
- cloud/project_context.py: 54f6d91ee44ef2bc688095bde53f572477c094de
- cloud/test_project_context.py: c006dc5e711f22359d4dd42b013db333ee87274d
- worker_v1_2.py: 6f2dd2e4d5663190f593125908b18968fda0410b

This verifies these local tests, not current deployed behavior or an end-to-end provider switch.
```

## m1-recovery/source/cockpit/TEST_ACTIONS.txt

```text
ok 666: green CI without review is external waiting, no owner button
ok staged rollout preserves recorded review waiting without granting owner action
ok ready controls plus concrete queue card yields owner action
ok ready but missing queue card is detected, never an invented button
ok valid yes is reused without asking again
ok new head cannot inherit old approval
ok every read error yields unknown counts, never zero
ok no snapshot is unknown, not an empty queue
ok merge alone is not resolved
ok future or stale evidence cannot enable action
ok a queue PR without work record is visible as missing
ok proof URLs and text cannot inject HTML or scripts
ok fresh empty reads really are zero
ok owner-dependent backlog step without linked question is upcoming
ok all required labels appear in the existing decision surface
20 Cockpit action cases passed
```

## m1-recovery/source/cockpit/TEST_WORKSTATE.txt

```text
OK 3 uppdrag = 2 projekt + 1 Zeus, samma objekt i alla grupper
OK två agenter hos samma leverantör är två uppdrag
OK moln + uppdrag + dubbla meddelanden räknas bara en gång
OK en gammal egen signal stoppar bara det uppdragets puls
OK avslutat självbygge stoppar dess puls och lämnar projektarbetet aktivt
OK terminal uppdragsrad i körningsvyn slår gammalt running-jobb
OK cachelagrad terminal körningsrad överröstar inte ett färskt återstartat uppdrag
OK cachelagrat avslut i arbetsunderlaget överröstar inte en färsk uppdragsstatus
OK sen eller duplicerad arbetshändelse återöppnar inte avslutad körning
OK ett nytt task_started efter avslut är ett nytt försök, inte en sen arbetshändelse
OK agent_completed avslutar bara delsteget; oberoende granskning kan fortfarande arbeta
OK hoppad eller reserverad modell skapar varken faktisk modell eller aktivitet
OK delat anropsfilter kräver faktisk anropsevidens och giltig tid
OK worker-heartbeat ensam bevisar inte arbete eller modell
OK framtida tid är aldrig färsk signal
OK ägardirektiv är inte bevis på att en agent arbetar
OK gammal cache skapar inte puls eller ett falskt exakt antal
OK ett gammalt läskvitto upphör att bekräfta aktuellt arbete
OK saknad källa och ofullständigt urval visas inte som noll
OK saknad eller motstridig projektkoppling blir aldrig Zeus
OK framtida plan är knuten till samma projekt och plan, aldrig tilldelad modell
OK modellbyte visar faktiskt anrop och dess historik, inte visningssträng från körningen
OK dialog utan task_id får aldrig en byggorder via två null-kopplingar
OK klar körning ger inte verifierad leverans eller framtida modellval
OK kostnad är färskt explicit belopp; okänt blir aldrig noll
OK färsk databassumma prioriteras framför taskcost0 utan dubblering eller molnminuter
OK gammal aggregatkostnad och ofullständig anropskälla blir aldrig taskcost0
OK dialog tar sin färska aggregerade kostnad en gång och ignorerar cache
OK läsaren läser även avslutade explicit kopplade uppdrag utan skrivning
OK läsfel behålls som okänd källa
OK felaktig källform accepteras inte
OK full läsgräns signalerar ett ofullständigt urval
OK avslutad orders plan kopplar nästa planerade del
OK riktad logg hittar modell utanför globala 120 och väljer uppdaterad lång körning utan dublett
OK begränsad händelselista kan dölja avslut och får därför inte skapa arbetspuls
OK begränsad modellhistorik märks ofullständig
OK fel vid riktad loggläsning märks ofullständigt
OK bekräftat tom källa är komplett
38 tester godkända
```

## Governance – rootens återkontroll av samma befintliga prov

```text
test_required_invariants (test_governance_contract.GovernanceContractTests.test_required_invariants) ... ok
test_runtime_embeddings_are_exact_contract_bytes (test_governance_contract.GovernanceContractTests.test_runtime_embeddings_are_exact_contract_bytes) ... ok
test_unenforced_gates_are_explicit (test_governance_contract.GovernanceContractTests.test_unenforced_gates_are_explicit) ... ok

----------------------------------------------------------------------
Ran 3 tests in 0.001s

OK
```

Kommando: python3 -m unittest discover -s tests -p test_governance_contract.py -v, i verifierad snapshot. Detta är samma tre fall, inte ytterligare tre unika tester.
