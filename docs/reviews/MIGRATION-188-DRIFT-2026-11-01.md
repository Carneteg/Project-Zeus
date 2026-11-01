# Migration 188 i drift (2026-11-01)

**Migration:** `188_moln_projektbygge.sql`. Molnet väljer och startar Zeus byggordrar i samma kö som andra molnkörningar (steg 2):
- en körning åt gången;
- inom månadstaket för runnern;
- med nödstoppet;
- bara för projekt med ett eget, klart repo.

Den nya inställningen `bygge.molnet` är **av**. Ingen byggorder väljs förrän den slås på, och det kräver ett eget ja när flödet `zeus-project-build.yml` (steg 3) och organisationen med appen (steg 4) finns.

**Källa:** main `a5f8e8b` (#376, squash av head `ce945fc`). CI var grön på alla kontroller för `ce945fc`.

**Fil:** md5 `ce14aa60e7c2278c6a950e5aae11a60b`.

**Ja från Tobias 2026-11-01:** "ja och ja" i chatten, alltså merge och drift. Merge-frågan i beslutskön är `3307702c`.

## Torrkörning (cirka 06:36 UTC)

Claude körde hela filen och fyra självtester i ett DO-block som avslutades med `raise`. Ingenting sparades.

| Självtest | Resultat |
|---|---|
| `zeus_selftest_moln_bygge` | 10/10 |
| `zeus_selftest_moln_kokopplad` (172, med ersatt vakt, begäran och dispatch) | 13/13 |
| `zeus_selftest_moln_kor_igen` (174) | 4/4 |
| `zeus_selftest_byggorder` (185) | 16/16 |

## Drift

- version: `20261101063740`
- namn: `188_moln_projektbygge`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:**
  - var för sig: moln_bygge 10/10, moln_kokopplad 13/13, moln_kor_igen 4/4, byggorder 16/16 och modellval 8/8;
  - körs moln_kokopplad i samma sats direkt efter moln_bygge ger den 6/7, eftersom de två proven ändrar samma kö i samma transaktion. Var för sig och i torrkörningen är de gröna.
- **Lagrad SQL-text:** 1 sats på 32 456 tecken med md5 `ce14aa60e7c2278c6a950e5aae11a60b`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Läge:** `bygge.molnet` = false och 0 molnkörningar med byggorder. Ingenting har startats.
- **Rättigheter:**
  - bara service_role får köra `zeus_moln_bygge_start`;
  - de nya interna funktionerna kan inte köras av någon API-roll.
- **Säkerhetsrapport (advisors):** 12/2/99/1, oförändrat från baslinjen efter 187.

## Inte ändrat
- Urvalet för arbetsytan zeus. Zeus-uppdrag går först som förut.
- Budgettak, nödstopp och publiceringsregler.
- Befintliga projekt, uppdrag och molnkörningar.
