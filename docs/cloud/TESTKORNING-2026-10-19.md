# Granskningsunderlag: EN manuell testkörning av molnexekveraren

Underlaget skrevs av Claude 2026-10-19, på uppdrag av ChatGPT och Tobias. Det gäller exakt en körning av
`zeus-cloud-run.yml` via `workflow_dispatch` på ett befintligt DOCX-underlag. Inget schema och
ingen automatisk start ingår. Molnet räknas inte som fungerande förrän steg 6 nedan är verifierat.

## Läge före testet (verifierat 2026-10-19 cirka 03:50 UTC)

- **Main innehåller:**
  - #29: 121 i drift, självtest 2/2.
  - #32: låsta beroenden och `cloud_capabilities()`.
  - #33: STATUS med 121 i drift.
- **Molnmiljön:**
  - `SUPABASE_SERVICE_ROLE_KEY` finns i miljön `zeus-cloud`. Tobias har bekräftat det.
  - Nyckeln exponeras bara i runtime-steget. ChatGPT har granskat detta i b230862.
- **Växeln:** `exekverare.via_vaxel = true`, och arbetsytan `zeus` är aktiv med `vaxel_pa = true`.
- **`tobias-pc-1`:**
  - Den är aktiv och kör version `adefdab`, med förmågorna `board, nudge, ide_underlag, bygge, auto_update`.
  - Den kör just nu ett nytt filuppdrag, `e44869ee…`, som skapades 03:45.
  - Innan testet måste det uppdraget vara klart, och PC:n måste vara avstängd.
- **Provet:** filuppdraget `b4d1a53f-4a4c-4c6b-91db-2813197b1764`.
  - Det är en DOCX-fil från 2026-10-18 som ligger i felkön.
  - Uppdraget har kostat 5,01 kr och har en budget på 10 kr.
  - Underlagsraden har status `vantar`. `las_underlag` kräver just den statusen.
  - "Analysera igen" (`zeus_felko_atgard('kor_igen')`) sätter uppdraget till `pending` och flyttar den tidigare
    kostnaden till `tidigare_kostnad_sek`. Underlagsraden rörs inte.

## Den enda kodändringen

`cloud_runtime.py` rad 15–16:

```diff
-# No CLI flag or environment variable can enable this review build.
-EXECUTION_APPROVED = False
+# Only a code change can flip this; no CLI flag or environment variable reads it.
+# True since the Claude review 2026-10-19 (M1-M3 fixed, 121 live): the workflow
+# is still manual-only, one task per run, behind the protected zeus-cloud environment.
+EXECUTION_APPROVED = True
```

Docstringen på rad 1 ändras till `"""Cloud adapter. Execution approved for manual workflow_dispatch runs
(Claude review 2026-10-19)."""`.

`cloud/test_runtime.py`: testet `test_main_cannot_register_or_claim_before_review` antar att konstanten
är `False`. Det ersätts av två tester:

```python
def test_main_cannot_register_or_claim_when_the_gate_is_closed(self):
    with patch.object(m, 'EXECUTION_APPROVED', False), \
         patch.dict(os.environ, {'ZEUS_CLOUD_APPROVED': '1', 'EXECUTION_APPROVED': 'true'}), \
         patch.object(m, 'validate_config') as config:
        self.assertEqual(m.main(), 0); config.assert_not_called()

def test_the_gate_is_a_code_constant_only(self):
    src = Path(m.__file__).read_text(encoding='utf-8')
    self.assertIn('\nEXECUTION_APPROVED = True\n', src)
    self.assertNotRegex(src, r"environ[^\n]*EXECUTION_APPROVED|EXECUTION_APPROVED[^\n]*environ|getenv")
```

Inget annat ändras: workflowen, verktygspolicyn, förmågorna och databasen förblir som de är.
Ändringen återställs med en revert-PR som sätter tillbaka `False`.

## Det som skyddar körningen

| Skydd | Var |
|---|---|
| Workflowen startar bara manuellt, bara på main, i den skyddade miljön `zeus-cloud` och med en körning i taget (`concurrency`) | `zeus-cloud-run.yml` |
| Workflowen har en tidsgräns på 30 minuter, och uppdraget har en egen gräns på 20 minuter (`deadline = 1200`) | Workflowen, `run_once` |
| En körning tar ett uppdrag och avslutas sedan | `run_once` |
| Molnet startar inte om en annan exekverare har synts inom 120 sekunder, och databaslåset (042) avgör | `other_executor_active`, `claim_next_task_ws` |
| Molnet får aldrig byggen eller projektuppdrag eftersom det saknar förmågan `bygge` (121). Filuppdrag får det bara om pypdf finns | 121, `cloud_capabilities` |
| Molnet skriver bara under `docs/cloud/` och har inget skal | `tool_policy` |
| Alla modellanrop går via växeln. Leverantörsnycklar nekas | `require_switchboard`, `validate_config` |
| Uppdraget har en budget på 10 kr, och växelns tak gäller | `agent_tasks.budget_sek`, växeln |

## Körordning (stegen markerade med T görs av Tobias, resten av Claude)

1. **T: Merga PR:en** med kodändringen ovan, efter grön CI. Merga inte förrän steg 2 är klart.
2. **Kontroll av tom kö.** Claude kör en läsfråga. Inga uppdrag får vara `pending`, `claimed` eller `running`, och
   `e44869ee…` måste vara klart. Om något är kvar väntar körningen. Frågan:
   ```sql
   select status, source, count(*) from agent_tasks
   where status in ('pending','claimed','running') group by 1,2;
   ```
3. **Stäng av `tobias-pc-1`.** Claude visar SQL:en och kör den efter Tobias ja i chatten. Raden rör en enda
   worker och tar inte bort någon data:
   ```sql
   update agent_workers set enabled = false where name = 'tobias-pc-1';
   ```
   Därefter väntar vi 2 minuter, så att PC:ns senaste hjärtslag blir för gammalt för `other_executor_active`.
   Ångras med `update agent_workers set enabled = true where name = 'tobias-pc-1';`.
4. **T: "Analysera igen"** på DOCX-filen `b4d1a53f…` i Kommandobryggan. Därefter kontrollerar Claude att exakt ett
   uppdrag är `pending`, nämligen `b4d1a53f…`.
5. **T: Starta "Zeus cloud executor"** manuellt i GitHub Actions på main och godkänn miljön `zeus-cloud`.
6. **Verifiering (Claude, bara läsningar).** Körningen räknas som lyckad först när alla fem punkterna stämmer:
   - `agent_tasks` för `b4d1a53f…`: `status = completed`, `claimed_by` = workern `zeus-cloud`, och
     `cost_sek` ≤ 10 kr.
   - `zeus_ide_underlag` för uppdraget: statusen är inte längre `vantar`, och `ide_id` är satt.
   - `zeus_ideer`: raden med det `ide_id` finns, med `kalla = 'tobias'`, och idékortet syns under "Idéer att
     godkänna". Claude läser bara metadata: id, titel och tid. Kortets innehåll läser bara Tobias.
   - Händelserna `cloud_run_finished` och `cloud_checkpoint_saved` finns. `cloud_task_adapter_failed` och
     `cloud_blocked_other_executor` finns inte.
   - Kostnaden stämmer: `agent_tasks.cost_sek` är lika med `sum(zeus_vaxel_log.kostnad_sek)` för uppdragets
     `task_id` från den här körningen. Runnerns tid från
     GitHub Actions noteras i OVERLAMNING.md, eftersom den inte bokförs än (M5).
7. **Efteråt.** Tobias beslutar om `tobias-pc-1` ska slås på igen. Den förblir avstängd om allt ska skötas i molnet.
   Inget schema slås på. Nästa steg är M4 (start när kön har ett uppdrag, med kostnadstak) och M5
   (runnerkostnad), och M4 kräver Tobias godkännande av kostnaden.

## Om testet misslyckas

- Uppdraget hamnar i felkön på vanligt sätt, och workern sätter statusen.
- Claude läser loggen för workflow-körningen och händelserna och rättar orsaken i en ny PR.
- Ingen ny körning görs förrän rättelsen är mergad.
- `EXECUTION_APPROVED` kan stå kvar som `True`. Workflowen startar ändå bara när någon trycker. Om Tobias
  vill ha spärren stängd återställer en revert-PR den.
- `tobias-pc-1` kan slås på igen med SQL:en i steg 3.
