# Självbygget: Zeus bygger sig själv (migration 211)

Status: byggt, av från start (`sjalvbygge.pa`). Gäller från att PR:en är mergad och migration 211 körd.

## Varför
Projektvägen bygger kundprojekt i egna repon och nekar uttryckligen `Carneteg/Project-Zeus`. Små ändringar i Zeus egen kod (Kommandobryggan, dokumentation, molnets kod och prov) byggs i dag bara av Claude i chatten. Självbygget låter Zeus bygga dem själv med samma kodagent, sandlåda, CI och granskning, men med ägaren som enda väg in i main.

## Grundregler
1. **Ägaren mergar alltid.** Ingen automerge och ingen push till main. Granskarens ja blir en fråga `merge_pr` i beslutskön (183). `scripts/agarbeslut_verkstall.py` mergar efter ja, grön CI och en ren PR, och bara exakt den head som CI och granskaren godkände.
2. **Projektvägen är orörd.** `zeus_projekt_repo_giltigt`, `validate_order`, `GitHub` och `installation_token` nekar fortfarande Carneteg. Självbygget är en egen väg (`cloud/sjalvbygge.py`, `zeus-sjalvbygge.yml`).
3. **Smal yta.** Bara `sites-admin/`, `docs/`, `cloud/` och `tests/`. Nekas alltid: `.github/`, `.claude/`, `supabase/migrations/`, `scripts/agarbeslut*`, självbyggets egna filer (`cloud/sjalvvakt.py`, `cloud/sjalvbygge.py`, `cloud/test_sjalvbygge.py`, `cloud/github_app.py`, `cloud/projektpr.py`, `cloud/sandlada-sjalv.Dockerfile`), `.env`, nycklar, hemligheter, certifikat och `requirements*.txt`. Spärren (`cloud/sjalvvakt.py`) prövar orderns sökvägar, varje skrivning, ändringarna före commit och den slutliga diffen före push.
4. **Smal nyckel.** `installation_token_sjalv` hämtar installationen genom repot och begär bara `Project-Zeus` med Contents och Pull requests som mest (aldrig Administration eller Workflows).
5. **Av från start.** Inställningen `sjalvbygge.pa` är av, och cellen "Zeus" är pausad tills ägaren aktiverar den (B1).

## Flödet
1. **Cellen.** `board_projects` "Zeus" (slug `project-zeus`) med en rad i `zeus_projekt_infra` där `sjalv` är sann, repot exakt `Carneteg/Project-Zeus` och status `klar`. Cellen har inget mandat; budgeten är `sjalvbygge.budget_sek` (500 kr). Byggplaner föreslås och godkänns som för andra projekt.
2. **Urval.** `zeus_moln_nasta_bygge` väljer en order i cellen bara när `sjalvbygge.pa` är på (och `bygge.molnet`, som för alla byggen). `zeus_moln_workflow` startar `zeus-sjalvbygge.yml` i stället för `zeus-project-build.yml`. En körning åt gången i hela systemet (samma kö och samma `concurrency`-grupp).
3. **Bygget.** `zeus-sjalvbygge.yml` (bara main, miljön `zeus-cloud`, 40 minuter, GITHUB_TOKEN får bara läsa) kör proven, bygger sandlådans bild och sedan `cloud/sjalvbygge.py`. Kodagenten arbetar som i projektvägen men i självbyggets sandlåda (Python 3.12 och Node 22, alltid utan nät). Innan något committas körs `python -m unittest discover -s cloud` och, när Kommandobryggan ändras, `node sites-admin/build.mjs` (bygger om de genererade sidorna, som följer med i commit; 224), `node sites-admin/build.mjs --check` och dess node-prov i sandlådan.
4. **PR.** Grenen `zeus/s-<order>-<körning>` pushas och en PR öppnas mot main. ORDER.md följer inte med. Repots CI (Kontrakt) körs.
5. **Granskning.** Röd CI underkänns som förut (rättning). Grön CI och granskarens ja ger `zeus_sjalv_granskad`: ordern står kvar som `granskas`, PR och head sparas, och ägaren får frågan med rekommendation, risk, vid ja och vid nej. Kopplingen ligger i `zeus_sjalvbygge_pr`.
6. **Ägaren.** Ja: verkställaren mergar exakt den granskade headen och anropar `zeus_sjalv_mergad`, som sätter `godkand`, `verifierad_sha` (209) och nästa order. Nej: ordern underkänns och Zeus gör en rättning med kommentaren (högst `bygge.max_rattningar`, sedan stoppad). Ändrad gren efter granskningen eller konflikt: frågan blir misslyckad och ordern underkänns. En konflikt som bara gäller genererade filer (`sites-admin/index.html`, `sites-admin/v3/index.html`; `bygge.genererade_sokvagar`, 224) är ingen rättning: den löses av verkställaren genom att filen byggs om med `node sites-admin/build.mjs` på grenen, och räknas inte mot `bygge.max_rattningar`. Det är inte byggt än: i dag ger varje konflikt `misslyckad` i `scripts/agarbeslut_verkstall.py` (mergeable_state dirty), och 211:s trigger `zeus_sjalv_svar` räknar den som en rättning. PR mergad eller stängd utanför kön: ordern stoppas.
7. **Spärren i databasen.** Triggern `zeus_byggorder_sjalv_guard` nekar status `godkand` för en order i cellen utom från `zeus_sjalv_mergad`, så att granskningens vanliga godkännande inte kan gå förbi ägaren.

## Prov
- `zeus_selftest_sjalvbygge()` 7/7: cellen och budgeten, projektvägen nekar Zeus repo, av ger ingen körning, på ger `zeus-sjalvbygge.yml`, granskarens ja ger ingen godkänd order, merge efter ja ger verifierad sha och nästa del, nej ger en rättning.
- `cloud/test_sjalvbygge.py`: fel repo, varje nekad kategori, ingen merge i självbygget, nyckelns väg och rättigheter, avstängt självbygge, projektvägen oförändrad, sandlådan utan nät och arbetsflödets grindar.
- `tests/test_agarbeslut.py`: bara den granskade headen mergas, rapporten före verkstalld och omförsök efter ett avbrott.

## Ägarens steg
Se `docs/cloud/GITHUB-APP-ZEUS-BYGGARE.md`, avsnittet Självbygget: installera appen på `Carneteg/Project-Zeus` (bara det repot), skydda main, aktivera cellen, godkänn en plan och slå på `sjalvbygge.pa`.

## Parallellitet och budget (migration 212)

Status: byggd i PR men inte driftsatt. Efter verifierad installation gäller:

- global modellbudget 2 000 kr/månad, under Zeus totala tak 2 500 kr,
- första verifierade självbyggpiloten 250 kr, därefter 500 kr,
- högst 100 kr per parallellt körd byggorder; större order körs seriellt,
- högst två samtidiga byggen per projekt och fyra globalt,
- endast delar med uppfyllda explicita beroenden och icke överlappande sökvägar får köras parallellt,
- samma byggleverantör får inte ha två aktiva order i samma projekt,
- varje order skriver en egen journal i `docs/zeus/builds/<order-id>.md`,
- vanliga kontrollplansuppdrag är fortsatt ensamma.

Saknas `beror_pa` behålls den äldre sekventiella ordningen. En explicit tom lista betyder att delen är oberoende. Databasen äger kapacitets-, budget- och idempotensgrindarna; workflow-concurrency är bara per körnings-id.
