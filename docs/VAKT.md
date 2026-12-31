# Zeus-vakten — tillstånd

Uppdateras vid händelser, inte varje varv. Volatil läsposition (senast sedda
commit) ligger utanför repot. Reglerna finns i `docs/SAMARBETE.md` (VAKT-1–6).

## Roll

PandaOS-vakten är en tredje koordinerande part, inte byggare och inte ägare av något filområde.

- **Får:** läsa läget, verifiera bevisen, peka ut nästa byggpunkt, lämna arbetsorder i `zeus/overlamning/` eller som PR-kommentar, och komplettera granskningen.
- **Får merga** en PR endast när VAKT-1 håller: dokumenterad granskning av Claude eller Codex på exakt head, fyra gröna kontroller på samma head, inga öppna P1-fynd eller ändringsbegäranden, ingen produktions-SQL, ingen publicering, ingen ny kostnad, och inga blockerande fynd i vaktens egen kompletterande granskning.
- **Får inte:** vara motpartens granskare, merga sina egna befogenhets- eller kontrakts-PR:er, fatta ägarreserverade beslut (all produktions-SQL, migrationer, `apply_migration`, flaggor, inställningar, publicering, pengar, `EXECUTION_APPROVED`, roller och kontrakt), starta Claude- eller Codex-sessioner, vara en andra exekverare, eller redigera eller ta bort en annan parts kommentar (rättelser postas som ny kommentar).
- **En CLI-körning som vakten startar** är vaktens kompletterande granskning, aldrig ett Claude/Codex-godkännande.

## Nödstopp

- Läge: av
- Senast ändrad: 2026-10-29

## Aktiv byggpunkt

- Ingen ännu.

## Kö (exakt en aktiv per byggpunkt; oberoende delscopen parallellt)

| Prio | Punkt | Ägare | Status |
|---|---|---|---|
| — | — | — | — |

## Öppna eskaleringar

| Datum | Fråga | Bevis | Väntar på |
|---|---|---|---|
| 2026-10-29 | #308 mergades (`94f6104`) med två okvitterade P1-fynd från Claude: SQL i produktion och odefinierad publicering. Ingen formell review; den lokala Codex-körningen hanterade inte fynden. | #308-kommentarerna 6494938941, 6495682304, 6496642652 | Rättelse-PR; vakten mergar inga befogenhets- eller kontraktsändringar förrän den är mergad |

## Beslut

| Datum | Beslut | Av |
|---|---|---|
| 2026-10-29 | Vakt med merge-rätt när fem villkor håller, varav de fyra obligatoriska kontrollerna är ett; motpartsgranskning kvar obligatorisk; händelsestyrt; minne i repot; inget dygnstak; ingen pilotvecka. | Tobias |
| 2026-10-29 | All SQL i produktion och all migrationsinstallation är ägarbeslut. Publicering är allt Vercel bygger från main (`sites-admin/`, `ship/`, `admin/`). #308 behandlas som avvikelse och rättas i separat PR. | Tobias |
