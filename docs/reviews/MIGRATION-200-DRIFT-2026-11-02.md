# Migration 200 i drift (2026-11-02)

**Migration:** `200_budgetstopp_ingen_dyrare_modell.sql`. Vid budgetstopp byter Zeus aldrig till en dyrare modell.
- `zeus_modellbyte_vid_fel` sätter en prisgräns vid budgetstopp: orderns modells pris per miljon utdatatoken.
- `zeus_byggorder_valj_auto` respekterar gränsen. Finns ingen oprövad modell som inte är dyrare, behåller ordern sin modell och stoppvakten frågar ägaren.
- `zeus_selftest_modellval_uppgift` ersätts.

**Källa:** main `b5bae66` (#415), med grön CI. Samma PR gav byggaren mellanlagring (`cachad_forfragan` i `cloud/projektbygge.py`).

**Fil:** md5 `26be1ae51a8914daad5bcf05a369418f`.

**Ja från Tobias 2026-11-02, i chatten:** "ja 1–4".

## Torrkörning

Claude prövade prisgränsen i en transaktion som avslutades med `raise`, så ingenting sparades. Med gränsen 220 kr, alltså Opus 5.5:s pris, återstod 3 kandidater i `koda-stor`. Triggern fanns.

Lokalt gav `tests/db/selftest.sh` exit 0. Mutationsprovet utan prisgränsen gav 5/6 med "valdes en dyrare modell: Fable i stället för Opus".

## Drift

- version: `20261102082520`
- namn: `budgetstopp_ingen_dyrare_modell`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** 6/6. Allt rullades tillbaka.
- **Lagrad SQL-text:** md5 `524e22cbc6e33f9da8c7fb68f345c3b7`. Det är filen utan sista radbrytningen, och innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 13/0/111/1, oförändrad.

## Efter driften

Polymorphic Del 2 (order 7e38ca54) fick tillbaka Opus 5.5 med Claudes motivering:
- Budgetstoppet 08:01 berodde på att inget mellanlagrades. 20 anrop kostade 50 kr, och det var inte modellens fel.
- Budgeten är 140 kr.

Uppdraget 5b150844 kördes igen och mellanlagrar nu samtalet.

## I samma PR

`KARTA.migration` är nu `'200'`.
