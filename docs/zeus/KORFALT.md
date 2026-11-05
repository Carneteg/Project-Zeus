# Zeus körfält (migration 235)

Status: byggd i PR, **ej i drift** (`supabase/migrations/STATUS.json`).

## Beslutet

Tobias 2026-11-05: "Zeus är det viktigaste av allt så det har obegränsat tak av pengar. Den är ju hjärnan."
Zeus egen cell är projektet `project-zeus` (211), alltså självbygget och allt Zeus bygger åt sig själv. Den
begränsas inte av något penningtak. Projektens tak är oförändrade.

## Cellen avgörs på ett ställe

- `zeus_ar_zeus_cell(projekt)` är sann bara för raden i `zeus_projekt_infra` som har `sjalv`, repot
  `Carneteg/Project-Zeus` och sluggen `project-zeus`. 211:s check och unika index gör att det finns högst en
  sådan rad.
- `zeus_uppdrag_ar_zeus_cell(uppdrag)` läser `agent_tasks.projekt_id`. Det fältet skriver bara Zeus egna
  funktioner (081, `zeus.projekt_fn`).
- Ingen fritext används. Modulanrop och köp har ett `project_id` som anroparen sätter, och därför är de inte
  undantagna.

## Varje penningtak och hur 235 hanterar det

| Tak | Var det prövas | Zeus egen cell | Projekten |
|---|---|---|---|
| Gemensamt månadstak `budget.manadstak_totalt_sek` (146/177) | `zeus_budget_globalt_prova`, anropas av växelns reservation, claim av direkta uppdrag, modulanrop, köp och v5 | Prövas inte: växeln och claim hoppar över anropet | Prövas mot `zeus_budget_global_total_utan_zeus()`, där cellens förbrukning är bortdragen |
| Board OS tak `boardos.manadstak_sek` (044) | `enforce_budget_caps` (köp) | Köp är inte undantagna | Räknas utan cellens modellförbrukning |
| Växelns månadstak `vaxel.manadstak_sek` (212) | `zeus_vaxel_z_modelbudget_guard` | Hoppas över | Räknas utan cellens anrop |
| Arbetsytans budget (033/146) | `zeus_vaxel_reserve_guard` | Hoppas över | Arbetsytans förbrukning räknas utan cellens förbrukning |
| Taket per uppdrag, `agent_tasks.budget_sek <= 500` (055) och `least(..., 500)` (188) | `zeus_vaxel_reserve_guard` | Uppdragets budget prövas inte. Checken och `least` står kvar (se nedan) | Oförändrat |
| `sjalvbygge.budget_sek` och pilotbudgeten (211/212) | `zeus_byggplan_kvar`, plangrinden `zeus_sjalvbygge_plan_budget_guard`, `zeus_byggplan_foresla` | Inget tak: återstoden är `zeus_obegransad_sek()`, plangrinden är tom och planförslaget kräver ingen budget över 0 kr | Gäller inte projekt |
| Cellbudget och planens återstod | `zeus_byggplan_kvar` i planen, nästa order, urvalet, rättningen, budgethöjningen och `zeus_byggorder_uppdrag` | `zeus_obegransad_sek()` | Oförändrat |
| Orderns återstod (201) | `zeus_byggorder_kvar_sek`, används i förbedömningen och i byggets kontext | `zeus_obegransad_sek()` | Oförändrat |
| Orderns budget i molnbygget | `cloud/projektbygge.py` (kostnadstaket och "orderns budget tog slut") | `zeus_moln_bygge_start` skickar `obegransad: true`. Molnbygget godtar flaggan bara tillsammans med Zeus repo. Tid och steg gäller som förut | Oförändrat |
| Molntaket `moln.tak_sek_per_manad` (172/212) | `zeus_moln_bygghinder_order` och `zeus_moln_hinder` | Prövas inte | Gäller bara projektkörningar och räknar bara dem. En vanlig körning prövas inte längre |
| Modellens månadstak `tak_sek_manad` (201) | Förbedömningen (`zeus_byggorder_forbedomning_spara`, 224) | **Kvar:** `zeus_modell_inom_tak_order` finns. Förbedömningen skrivs om av 226/227 och ska byta till den | Oförändrat |
| Växelns edge function | Har inga egna penningtak. Alla belopp prövas av triggrarna. Deno-proven låser att varje rad bär `task_id` | – | – |

Leverantörernas egna gränser ändras inte: nycklar, saldo och frekvens.

`zeus_obegransad_sek()` är 99 999 999 kr. Det särskilda värdet ryms i `numeric(10,2)` och i jsonb. Därför
släpper varje befintlig jämförelse cellen utan att skrivas om. Tidslinjen och Kommandobryggan visar talet som
"kvar". Att visa ordet *obegränsat* där är kvar att göra.

**Varför 500-kronorstaket står kvar.** Att ändra checken på `agent_tasks` är en ändring av en het tabell som
alla uppdrag går genom, och `least(..., 500)` ligger i 188:s `zeus_byggorder_uppdrag`. Undantaget i växeln är
mindre riskabelt: uppdraget har kvar en budget för visning och prognos, men växeln prövar den inte för cellen.
Inget annat ställe stoppar på uppdragets budget.

## Säkerhetsräcken som inte är penningtak

- **Loop-skydd.** Gäller alla ordrar, även Zeus egen cell. Inställningen är `bygge.zeus_samma_fel_max`, standard 3.
  När samma felsignatur har kommit så många gånger på samma order (räknat sedan senaste Kör igen eller ja på
  frågan) väljs ordern inte igen. Då kommer 203:s beslut "byter strategi" (`fragat_av` `samma_fel`). Varför det
  behövs: 203:s trappa stoppar samma fel två gånger *på olika nivåer*, men fel som inte räknas mot modellen byter
  aldrig nivå. Det gäller miljö, tidsgräns och skyddsregel.
- **Takt-larm.** Inställningen är `zeus.takt_larm_sek_per_timme`, standard 500 kr. Det som räknas är växelns anrop
  och molnkörningar i cellen under den senaste timmen. Över gränsen läggs en informationsfråga i beslutskön (typ
  `ovrigt`, `fragat_av` `takt_larm`, prioritet låg), högst en per 6 timmar. Den kontrolleras av pg_cron
  `zeus-takt-larm` var tionde minut. Larmet stoppar ingenting.
- **Nödstoppet** stoppar allt, även Zeus: växeln, triggern och byggets hinder.

## Körfält och turordning

`zeus_moln_nasta_bygge` väljer så här:

1. Först en order i Zeus egen cell, om cellen har färre än `moln.zeus_parallella` (2) aktiva körningar.
2. Därefter projekten, ett i taget och cirkulärt efter markören i `zeus_moln_turordning`. Markören är projektet
   som senast fick en körning. Inom projektet går den äldsta ordern först.

Körfälten räknas inte mot varandras gränser. Cellen har `moln.zeus_parallella`. Projekten har
`bygge.max_parallel_per_project` och `bygge.max_parallel_globalt`, och de räknas utan cellen. 211:s spärr för
samma byggleverantör gäller inom ett projekt. En order som bara väntar på merge (`granskas` utan aktiv körning)
spärrar inte leverantören, men dess sökvägar är fortfarande låsta. I cellen räknas en sådan order inte heller som
öppen i `zeus_byggorder_nasta`.

## Kapacitet: varför `korning_pagar` togs bort för byggen

172 hade en enda molnkörning åt gången, och 212 behöll den regeln för byggen ("Kontrollplansuppdrag förblir
seriella"). Den skyddade ingen delad resurs:

- en vanlig körning har eget workflow (`zeus-cloud-run.yml`) och egen concurrency-grupp;
- bygget tar sitt uppdrag direkt i `zeus_moln_bygge_start` och inte ur kön;
- den vanliga körningen återställer inga avbrutna uppdrag;
- den enda delade budgeten var molntaket, och det gäller nu bara projektkörningarna.

Därför hindrar en vanlig körning inte längre ett bygge, och ett bygge hindrar inte en vanlig körning.
Kontrollplanet är fortfarande ensamt genom 212:s unika index och `korning_pagar` mellan vanliga körningar. När ett
vanligt uppdrag inte får starta prövar svepet nästa bygge i stället för att sluta.

## Prov

- `zeus_selftest_korfalt_235()`, 9 prov som rullas tillbaka:
  - loop-skydd;
  - turordning mellan tre projekt;
  - Zeus företräde och eget körfält;
  - merge-väntan;
  - bygge under cloud-run;
  - alla tak slut (Zeus startar och växeln släpper Zeus, projektet stoppas);
  - takt-larm;
  - nödstopp;
  - rättigheter.
- `tests/db/korfalt_235.sql`: självtestet och tio mutationer.
- 212:s och 172:s självtester är uppdaterade på de prov som beskrev de gamla spärrarna. Motiveringen står i
  migrationen.
- `cloud/test_projektbygge.py` (`ZeusKorfalt`) och `supabase/functions/vaxel/korfalt_test.ts`.
