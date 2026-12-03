# Felrapport 386 (P4): CI-fel i nattisoleringens prob och två granskningsfynd

Gäller migration 386 (en nekad baslinjeanalys görs om) i PR #1211, head 4ebe2947. Inget av felen nådde drift: 386 är
inte installerad (`ej_i_drift` i `supabase/migrations/STATUS.json`), och inget drift-ja är givet.

## 1. CI föll i `tests/test_nightly_isolation.py::test_partial_pass_in_real_legacy_consumers`

**Vad hände.** `docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py` applicerade 386 och fick
`ERROR: 386: oväntad källa för public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean) före installation; ingenting ändrat`.

**Varför.** Proben applicerar migrationerna i nummerordning i en Docker-container och hoppar med avsikt över 341, 343, 344,
350, 352, 354–357, 363–367, 370–373 och 375, som kräver driftkedjan eller rör annat än de tre legacy-läsare som proben mäter.
Utan 352 har `zeus_pastaende_kontroll` 237:s källa (md5 `49ed4c99b568384c0b15f811742a11a1`), och
`zeus_selftest_underlag_ide_352` finns inte. 386:s källkontroll kräver 352:s källa (`8f2bb4a62454a6f0a43f7fe7135b641f`) och
stoppade därför, som den ska. 384 klarar samma prob eftersom dess enda källkontroll (`zeus_byggorder_folj_uppdrag`) gäller
en funktion som proben installerar som i drift. 385 finns inte på main.

**Rättning.** Proben hoppar över 386 med motivering, på samma sätt som 354, 355 och 356 (352-beroende). 386:s md5-skydd är
oförändrat. Att låta 386 godta 237:s källa hade varit fel: ändringen förutsätter 352:s rad och 352:s självtest.

**Varför det inte upptäcktes.** Proben kräver Docker, som saknas i den lokala miljön; där faller testet på ren main av
samma skäl (fyra kända fel i `test_nightly_isolation` och `test_migration_363`), så felet syntes inte som nytt. Det
driftlika provet `tests/db/baslinje_386.sh` använder driftens ordning (`scripts/isolerat_prov.bas_ordning`), inte probens.

**Prov som fångar det.** Proben själv i CI. Lokalt reproducerat utan Docker med en shim som kör probens `docker exec psql`
mot ett färskt PG16-kluster: samma fel före rättningen, `passed: true` efter.

## 2. Granskningsfynd MEDEL: originalet låg kvar i ägarens felkö

**Vad hände.** När 386 beställde ett omförsök för ett misslyckat analysuppdrag (failed, i felkön) låg originalet kvar i
felkön (`i_felko = true`). Ägarens Kör igen (042:s `zeus_felko_atgard`) hade gett en andra analys, och kortet var en
ägarfråga i strid med ägarbeslutet 2026-11-30.

**Rättning.** När omförsöket beställs avfärdar Zeus originalet ur felkön: `i_felko = false`, en rad i `felko_orsak` och
händelsen `felko_avfarda` med aktören `zeus`, som 042:s avfärda men med statusen `failed` kvar (uppdraget är historik).

**Varför det inte upptäcktes.** Provet för fall D skrev statusen `failed` utan att lägga uppdraget i felkön och prövade
bara att omförsöket beställdes.

**Prov som fångar det.** `tests/db/baslinje_386.sql`, fall D: uppdraget hamnar i felkön som i 154/042, originalet lämnar
felkön med `felko_avfarda` (aktör zeus), och ägarens Kör igen nekas med "uppdraget ligger inte i felkön". Provet är rött
mot 386 före rättningen och grönt efter.

## 3. Granskningsfynd LÅG (Gemini): svepets urval

**Vad hände.** Svepet filtrerade bort hanterade uppdrag innan det valde det senaste per projekt, och anropade hanteringen
också för projekt vars senaste uppdrag väntade eller hade en rapport (tomma anrop varje timme; hanteringen gav null).

**Rättning.** Svepet väljer först varje projekts senaste analysuppdrag efter installationen och filtrerar sedan (avslutat,
nekat eller failed, ingen rapport, inte redan hanterat).

**Prov.** `tests/db/baslinje_386.sql` (fall B, C, E, F och G, där ett andra svep ger 0) och `tests/test_migration_386.py`.

## Summor efter rättningen

- `supabase/migrations/386_baslinje_omforsok.sql`: sha256 `d3c8bf97b45c2ebcb6cbf5b062a7111ff108935f58e6579969c9f0ab2575cdc6`
  (före: `c6b5541b7776db5c886a4be70df3b02c74c61df5fc413f3469e83fbe0cf69745`).
- `supabase/rollback/386_baslinje_omforsok.sql`: oförändrad, `e0cb08bba0d2a5215fdbbb7db78b7ccf2511c8d53a8f19c0c3e81ba1449a04d0`.
