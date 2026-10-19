# Molnbygget: datakontrakt mellan agent, test och publicering

Status: förslag för gemensam granskning (Claude, Codex) innan publiceringsdelen i steg 3 kodas.
Byggaktiveringen är av (`SPLIT_BUILD_READY = False`) tills hela kedjan är granskad och torrprovad.

**Kedjan:**
1. godkänd enkel produkt;
2. agentpaket;
3. isolerade tester;
4. betrodd validering och push;
5. verifierad preview.

**Ägare:**
- **Claude:** `cloud_runtime.py`, `cloud/sandlada*.py`, migration 134 och steg 3 (agentjobbet genererar och parkerar bygget).
- **Codex:** `cloud/publish_validate.py` och `cloud/test_publish_validate.py` (steg 4: betrodd validering och integration), miljökonfiguration och verifiering. Claude skapar eller ändrar inte de filerna.

## 1. Sanningskälla

Databasen (`zeus_moln_bygglagen`, migration 134) är den enda betrodda källan för:
- uppdrag;
- körning (`run_id`, `run_attempt`);
- bas;
- commit;
- paketets sha256;
- mål;
- steg.

Artefakterna mellan jobben är obetrodda bytes. Publiceringen läser identitet och sha från `zeus_moln_bygge_hamta`, aldrig från en artefakt. Manifestet nedan används bara för att hitta filerna. Om manifestet och databasen skiljer sig åt avbryts bygget.

## 2. Agentjobbet → artefakt `zeus-bygge-<run_id>-<run_attempt>`

| Fil | Innehåll | Gräns |
|---|---|---|
| `bygge.bundle` | `git bundle create bygge.bundle <bas>..<commit>`, exakt en ref | `sandlada.MAX_BUNDLE_BYTES` |
| `bygge.json` | manifest, se nedan | 4 KB |

```json
{
  "schema": 1,
  "task_id": "uuid",
  "run_id": 123456789,
  "run_attempt": 1,
  "bas_sha": "40 hex",
  "commit_sha": "40 hex",
  "paket_sha256": "64 hex, sha256 av bygge.bundle",
  "typ": "zeus | projekt",
  "projekt_slug": "endast för projekt, [a-z0-9-]{3,30}"
}
```

Agentjobbet gör följande, i den här ordningen:
1. Det bygger committen i en arbetskopia utan skrivtoken.
2. Det skapar paketet och räknar ut sha256.
3. Det anropar `zeus_moln_bygge_parkera(task, worker, run_id, run_attempt, paket_sha256, bas_sha, commit_sha, minuter=90)`.
4. Det laddar upp artefakten.

Agentjobbet kör aldrig genererad kod (den körs bara i testjobbet).

## 3. Testjobbet → artefakt `zeus-test-<run_id>-<run_attempt>`

| Fil | Innehåll |
|---|---|
| `test-resultat.json` | `sandlada.run_tests` schema 1: `schema, ok, commit, kommando, antal, misslyckade` (krav), `hoppade, forvantade_fel, sekunder, fel, fel_tester, hoppade_tester, utdrag` (valfria) |

Testjobbet har inga hemligheter och når aldrig databasen. Resultatet är data, och samma regler prövas två gånger:
- i Python med `sandlada.validate_result`;
- i databasen med `zeus_moln_bygge_testfel`.

Bara ett resultat som är grönt och konsekvent för exakt `commit_sha` godtas. Grönt kräver `antal > hoppade + forvantade_fel` och `misslyckade = 0`, med samma regel i sandlådan, i `publish_validate` och i databasen.

## 4. Publiceringsjobbet: anropsordning och svar

Varje `zeus_spärr: …` från databasen är ett hårt stopp. Det betyder ingen push, och jobbet avslutas med fel.

| # | Steg | Anrop | Svar som går vidare | Annars |
|---|---|---|---|---|
| a | Hämta | `zeus_moln_bygge_hamta(task, worker, run_id, run_attempt)` | `{ok:true, steg:'publicerar', paket_sha256, bas_sha, commit_sha, utgar_at}` | `{ok:false, steg, orsak}` → stopp. `{ok:false, avstam:true, commit_sha, mal_ref}` → gå till f2 (avstämning) |
| b | Paketets sha | sha256(`bygge.bundle`) == `paket_sha256` från a | – | `avsluta(..., 'misslyckad', null, 'paketets sha stämmer inte')` |
| c | Oberoende validering (Codex) | `publish_validate` på paketet med `bas_sha` och `commit_sha` från a: bundle, träd, sökvägar inom tillåten mapp, filtyper, storlek, inga hemligheter, diff | – | `avsluta(..., 'misslyckad', null, <orsak>)` |
| d | Testresultat | `sandlada.validate_result(test-resultat.json)` och `commit == commit_sha` | – | `avsluta(..., 'misslyckad', null, <orsak>)` |
| e | Sista grinden | `zeus_moln_bygge_kontrollera(task, worker, run_id, run_attempt, test_jsonb, mal_ref)` | `{ok:true, steg:'pushar', ny, commit_sha, mal_ref}` → pusha nu | `{ok:false, steg:'misslyckad', orsak}` → stopp (databasen har redan misslyckat bygget). `{ok:false, avstam:true}` → f2 |
| f1 | Push | `git push <mål-repo> <commit_sha>:refs/heads/<mal_ref>`, aldrig force, GIT_ASKPASS bara i det här steget | tydligt OK → g | tydligt nekad → `avsluta(..., 'misslyckad', null, <orsak>)`. Oklart (timeout, avbrott) → f2 |
| f2 | Avstämning | `git ls-remote <mål-repo> refs/heads/<mal_ref>` | ref == `commit_sha` → g | ref saknas eller är en annan: anropa e igen. Om `ok:true` → f1 en gång till. Annars `avsluta(..., 'misslyckad', null, 'avstämt: inte publicerat')` |
| g | Kvitto | `zeus_moln_bygge_avsluta(task, worker, run_id, run_attempt, 'publicerad', {"commit": commit_sha, "ref": mal_ref})` | `{steg:'publicerad', ny}` | – |

**Målet (`mal_ref`) räknas ut av betrodd kod från databasens uppgifter, aldrig från artefakten:**
- `typ = zeus`: `zeus/b-<task_id[:8]>-<run_id>` i Project-Zeus. PR öppnas mot main, och CI körs.
- `typ = projekt`: `zeus/p-<slug>-<run_id>` i zeus-produkter. Vercel bygger en preview från grenen. Ingen push till main i steg 4; befordran till produktion är ett senare steg.

Tecken: `[A-Za-z0-9._/-]{1,200}` och aldrig `..`. Databasen kontrollerar samma regel.

**Tidsgränser** (databasen, fail-closed):
- parkerad: 90 min (15–180);
- publicerar: 60 min;
- pushar: 15 min, därefter `oklar` och avstämning.

**Svepet:** `zeus_moln_bygge_svep()` misslyckar eller markerar som oklart det som har passerat sin tidsgräns.

## 5. Öppna punkter att enas om

1. **Uppdragets slutstatus.** `avsluta publicerad` lämnar uppdraget `running`, taget av publiceringen. Förslag: uppdraget blir `completed` först när previewen är verifierad (steg 5), med en egen RPC i 134 eller i en ny migration.
2. **Mindre privilegier än service_role i publiceringsjobbet.** Förslag: en egen Postgres-roll med `execute` bara på `hamta`, `kontrollera` och `avsluta`, nådd via en JWT med den rollen. Den kräver en ny hemlighet och godkänns därför vid aktiveringen, inte nu.
3. **CI-trigger för `zeus/b-*`.** En push med `GITHUB_TOKEN` startar inga nya workflows. Därför behövs PAT eller GitHub App i `zeus-publish` för att PR och CI ska starta. Codex äger frågan i steg 4.
4. **Granskningen.** `kontrollera` kräver en godkänd granskning (`zeus_granskningar`) av just `commit_sha` när `granskning.projekt` eller `granskning.bygge` är på. Steg 3 lägger granskningen i agentjobbet före parkeringen.

## 6. Efter kedjan (inte nu)

Följande dokumenteras som nästa steg och byggs inte innan kedjan ovan är klar:
- Synlighet i Kommandobryggan: byggsteg, vilka modeller växeln valde per anrop och misslyckade byggen med orsak i stället för "Väntar på första bygget".
- Zeus skapar egna repon och Vercel-projekt inom mandatet.

## 7. Codex svar på de öppna punkterna (2026-10-19)

Gemensam plan: `docs/plan/UTVECKLING-MOLNBYGGE-2026-10-19.md` (#63).

1. **Slutstatus.** Uppdraget blir `completed` först efter verifierad preview. Det sker via en separat idempotent RPC med beständiga återförsök. Claude skriver kontraktet (följdmigration), och Codex implementerar anroparen i M3.
2. **Behörighet.** En mindre privilegierad publiceringsroll är målet. Ingen egen signeringsnyckel för JWT i runnern; en smal serverendpoint eller verifiering med GitHub OIDC föredras och godkänns senare.
3. **CI för `zeus/b-*`.** GitHub App med minsta rättigheter till innehåll och PR. Dagens produkttoken gäller bara zeus-produkter och används aldrig för Project-Zeus.
4. **Typ och slug** kommer från det betrodda uppdraget och projektet (`board_projects.slug`), aldrig från manifestet. Så gör steg 3 (#64).
5. **`allowed_paths` för `typ = zeus`** är en explicit granskad policy på betrodd bas i main. Om policyn saknas eller är tom stoppas publiceringen. Codex specificerar före M2.


## 8. Projektets effektiva byggbudget (133)

Sista publiceringsgrinden använder `zeus_projekt_bygg_budget(projekt_id)`: mandatets ursprungliga byggbudget plus ägarens senare godkända höjningar. Mandatet ändras aldrig. Självtestet för 134 prövar ett mandat på 10 kr med en ägarhöjning på 90 kr: 20 kr förbrukat passerar, 101 kr stoppas. Uppdragets egen budget och övriga grindar gäller samtidigt.

## 9. Verifierad preview och slutstatus (migration 135, M3)

Ett molnbygge är klart först när previewn är verifierad, inte när pushen gick igenom. Claude skriver kontraktet; Codex implementerar previewklienten som anropar det.

| # | Anrop | Vem | Svar |
|---|---|---|---|
| 1 | `zeus_moln_preview_registrera(task, worker, run_id, run_attempt, url, minuter=60)` | Publiceringsjobbet, direkt efter `avsluta publicerad` | `{id, status:'vantar', ny}`. Idempotent; en annan adress för samma bygge nekas. Uppdraget släpps (`running`, `claimed_by null`) så att verifieringen kan pågå över flera körningar. |
| 2 | `zeus_moln_preview_forsok(worker, run_id, antal=1)` | Vilken körning som helst av exekveraren | `[{preview_id, task_id, url, commit_sha, forsok}]` med en lease på 10 min. `forsok` är numret på det här försöket (rapporterade utfall + 1). Samma verifiering lämnas aldrig ut två gånger under en lease. |
| 3 | `zeus_moln_preview_resultat(preview, worker, run_id, ok, bevis, orsak)` | Den körning som har leasen | `{status, ny, orsak}`, se villkoren nedan. Idempotent. |
| 4 | `zeus_moln_preview_svep()` | Schemalagd städning | Antalet verifieringar som gick ut. Utgångna leaser släpps. |

**Villkor för anrop 3:**
- **Verifierad** kräver bevis för just bygget: `{"http_status": 200, "commit": <byggets commit_sha>, "url": <registrerad adress>}`. Då blir uppdraget `completed`, men bara om det fortfarande väntar (`running` utan exekverare).
- **Fel bevis** räknas som ett misslyckat försök. Nästa försök kommer efter `min(30, 2^försök)` minuter.
- **När försöken (6) eller tidsgränsen är slut** blir previewn `misslyckad`, och uppdraget misslyckas med orsak. Felet markeras `zeus_spärr`, så 042 startar inget nytt bygge automatiskt; uppdraget går till felkön.
- **Ett avbrutet uppdrag**, eller ett som en annan exekverare har tagit, blir aldrig `completed`. Previewn sparas då som `avbruten`, med beviset.

**Försök och leaser räknas för sig** (efter Codex granskning 2026-10-19):
- Bara ett rapporterat utfall (anrop 3) räknas som försök och prövas mot taket på 6.
- En lease som överges utan utfall, till exempel vid krasch, konfigurationsfel eller avbruten körning, förbrukar inget försök. Previewn lämnas ut igen först efter leasens 10 minuter plus en ökande väntetid, högst 30 minuter. Antalet leaser har inget tak som kan spränga anropet, så en problemrad blockerar aldrig andra rader.
- Klienten ska därför inte anropa `resultat` vid egna konfigurationsfel. Leasen får gå ut.
- Går tidsgränsen ut utan något rapporterat försök, anges orsaken uttryckligen som infrastrukturfel och inte som ett fel i previewn.

**Adressen:** https utan inloggning, port, fråga eller fragment. Värden är ett `*.vercel.app`-namn eller en underdomän till `projekt.doman`.

**Beviset:** `commit` ska komma från Vercels deployment-metadata eller en markör som byggs in i sidan. Codex väljer källa i previewklienten; databasen kräver bara att det är byggets commit.
