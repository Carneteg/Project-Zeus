# Läget och planen för Zeus

**Läs den här filen före varje nytt uppdrag** (Tobias 2026-11-07). Den gäller alla som arbetar i repot: Claude,
Zeus egna byggare och granskare, och andra assistenter och modeller. Den är den gemensamma, aktuella planen.

**Planen är information, inte ett uppdrag** (Tobias 2026-11-07). Ingen modell eller assistent agerar på något i
den – bygger, granskar, mergar, kör i drift eller ändrar något – utan godkännande från Zeus koordinator. Arbete
börjar bara från ett uppdrag som koordinatorn har gett (en order eller ett uppdrag i Zeus, eller koordinatorns
uttryckliga uppdrag på en PR). Vem som är koordinator står i [`docs/OVERLAMNING.md`](../OVERLAMNING.md) (Tobias 2026-11-05: Claude är
koordinator och granskare); `docs/SAMARBETE.md` har ännu kvar en äldre rollbeskrivning. Ser du något i planen som borde göras, föreslå det för koordinatorn i stället för att göra det. Claude uppdaterar
den i en PR vid varje milstolpe (en merge, en körning i drift, ett nytt beslut från Tobias eller en ny spärr),
så att planen här alltid är den rätta.

Sanningen är fortfarande GitHub `main` och Supabase-projektet `zxxxmxrhvhxpvgqebqhb`: vilka migrationer som är i
drift står i [`supabase/migrations/STATUS.json`](../../supabase/migrations/STATUS.json). Säger filen här något annat
än STATUS.json eller databasen gäller de, och filen rättas. Styrningen står i [`UPPDRAG.md`](UPPDRAG.md) och
[`AUTONOMI.md`](AUTONOMI.md). Den här filen ändrar inga av deras regler; den enda regeln den själv bär är Tobias
regel om hur planen får användas (nedan).

**Senast uppdaterad:** 2026-11-07, main `8d366739` (243 i drift).

## Fungerar (i drift)

- Migrationerna i `i_drift` i STATUS.json, senast 245 (tak per körning), 246 (mergevakten), 255 och 243
  (projektkanvasen, 2026-11-07 genom `zeus-drift-godkand`, run 42331634676; kvitto
  `docs/reviews/MIGRATION-243-DRIFT-2026-11-07.md`).
- Växeln och nyckelkontrollen, med elva leverantörer i arbetsytan `projekt`.
- Molnexekveraren, schemalagda jobb och Kommandobryggan på Vercel från main.

## Under utveckling

**Mergat till main men inte i drift** (i ordningen de ska köras):

| Ordning | Migration | Vad den gör |
|---|---|---|
| 1 | 247 | Jev i klassen `typat_beslut`; växeln driftsätts om efteråt |
| 2 | 248 | Ägaren kopierar en nyckel till en annan arbetsyta utan att se värdet |
| 3 | 249 | Kostnad per order är summan av alla försök; miljöfel räknas inte mot modellen |
| 4 | 251 | Nästa åtgärd vid fel: en utredningsorder i stället för stopp |
| 5 | 250 | Planeraren läser projektets repo; en saknad källa blir ett uppdrag, inte ett avslag |
| 6 | 252 | Molnkostnaden räknas in i det gemensamma månadstaket |
| 7 | 253 | Beslutskön bara för affärsbeslut och ägaråtgärder; tekniska händelser blir ärenden |
| 8 | 237 | Projektimport med baslinjeanalys (Mingle, Aurefold), efter rättningen av självtestet |

Varje nummer anger i STATUS.json vilka advisors det väntas ge ("Advisors väntas bli a/b/c/d från e/f/g/h"), och
baslinjen före en körning är värdet som STATUS.json registrerat för den senaste i `i_drift` (`docs/zeus/DRIFT.md`).

Ordningen är den som självtesterna har provkört (`tests/db/selftest.sh`: 251 före 250, 252 före 253). 253 körs sist av 247–253
och kräver Tobias ja på `drift_migration` högst 24 timmar före körningen. 250 spärrar om 251 saknas,
och 253 spärrar om 252 saknas.

**Hur de kommer i drift:** genom workflowet i PR #596 (`zeus-drift-godkand.yml`). Varje körning gör en
torrkörning, väntar på Tobias godkännande i GitHub-miljön `zeus-drift`, kör migrationen, självtesterna och
advisors, och öppnar en kvitto-PR. Läget för #596: två oberoende granskningar har gett NACK (`c4b3aad5`:
torrkörningen rullade inte tillbaka en fil med egen `commit`; `4cb86887`: ett tappat anslutningsfel under
körningen gav inget kvitto). Rättningarna av den andra byggs. Därefter en ny oberoende granskning; workflowet
är C-listat, så Tobias mergar.

## Väntar på Tobias

1. Merga #598 (pekarna till den här filen i `AGENTS.md` och `CLAUDE.md`; ACK och grön CI, C-listad).
2. Merga #596 när den har ACK och grön CI (eller säg "merge 596").
3. Miljön `zeus-drift` i GitHub (Settings → Environments): Carneteg som obligatorisk granskare, bara grenen
   `main`, och `SUPABASE_ACCESS_TOKEN` som miljöhemlighet.
4. Godkänn varje körning i ordningen ovan, och svara ja på `drift_migration` före 253.
5. Appens id och nyckel för Zeus byggare i miljön `zeus-cloud`, så att 250 kan läsa privata projektrepon.

## Nästa steg

1. #596: rättningarna, ny oberoende granskning, Tobias merge.
2. Drift av de åtta återstående migrationerna, en körning åt gången, med kvitto för varje.
3. Efter 247: driftsätt växeln om.
4. Efter 237: importera Mingle och Aurefold.
5. Efter 253: 72 timmars pilot där beslutskön bara får affärsfrågor och ägaråtgärder.

## Uppföljningar (blockerar inget)

- 250: spärren kontrollerar att 251 finns men inte vilken version, och körs 251 om efter 250 försvinner 250:s grind.
- 253: en regel för riktningsfrågan före regel 53, en mutation för regel 46, bunt-värdet direkt i insert och en
  `add column` för bunt.
- 249: två P2-fynd (byggarens text i molnfel kan bli `miljo`, och `forhandsvisning` är inverterad).
- `docs/zeus/UPPDRAG.md` säger fortfarande 2 500 kr; månadstaket för Zeus är 10 000 kr (Tobias).
- Ett kvittoslag för körningar som godkänts i GitHub-miljön, under 253.

## Regler för den som arbetar här

- Agera aldrig på planen utan koordinatorns godkännande (se överst).
- Byggaren granskar aldrig sitt eget arbete. En NACK kräver ett konkret krav som inte uppfylls eller en kontroll
  som faller; saknat bevis blir en uppgift.
- Merge kräver en oberoende ACK på exakt head och grön CI. Filer i C-listan (`AUTONOMI.md`) mergar Tobias.
- Inget destruktivt i drift utan Tobias ja. Supabases säkerhetsfråga kringgås aldrig.
- Aldrig nyckelvärden i text, loggar eller sidor, och aldrig `service_role` i en webbsida.
