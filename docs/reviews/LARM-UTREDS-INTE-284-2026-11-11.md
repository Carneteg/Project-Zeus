# 284: merge- och installationslarm utreds inte automatiskt

Prov, risk och införande. Skrivet av byggaren (Claude Code) 2026-11-11. Intern verifiering; ingen oberoende granskning påstås. Codex kvalitetsgranskar ändringen som större jobb enligt `docs/zeus/ROLLER.md`.

## Beslut och omfattning

Ägarbeslut Tobias 2026-11-11, steg K1 i `docs/granskning/ZEUS_ATGARDSPLAN.md`: automatiska utredningar av merge- och installationslarm stängs av, de köade avfärdas och de öppna larmärendena stängs i klump. Larmen finns kvar som loggrader.

Bakgrund (FAKTA ur drift, `docs/granskning/ZEUS_GRANSKNING.md` B07 och B08): sedan 7 november har svepet lagt ett betalt utredningsuppdrag per larm. 161 utredningar, 102 misslyckade. Den 11 november kl. 08:55 UTC låg 26 utredningar i kö, alla från de två larmen, och 82 larmärenden var öppna eller pågående (70 från `merge_vakt`, 12 från `ddl_vakt`).

## Vad 284 gör

1. `zeus_utredning_undantagen(kalla)`: sant för `merge_vakt` och `ddl_vakt`. Hårdkodad, så att en ändring kräver en granskad migrering.
2. `zeus_utredning_starta` får ett tillägg direkt efter sin första kontroll. Ett öppet ärende från en undantagen källa får ingen utredning och inget uppdrag. Det blir en öppen loggrad (klass `info`) och väljs därmed inte av svepet igen.
3. Engångsstädning: köade utredningar för de två källorna avbryts (bara uppdrag som väntar eller har fallit), och deras öppna ärenden stängs. Ärenden hos ägaren, ärenden med en utredning som körs och ärenden som en order väntar på lämnas orörda. Inget raderas.

Orört: larmen själva (`zeus_merge_vakt`, `zeus_ddl_vakt`), svepet (`zeus_utredning_svep`) med sin billiga stängning av godkända mergeärenden, och utredningen av alla andra källor.

## Varför tillägget sätts in och funktionen inte skrivs om

261 är i drift. 269 är mergad men inte installerad, och den skriver om både `zeus_utredning_starta` och `zeus_utredning_svep`. En migrering som ersatte hela funktionen med en kopia av 261 skulle skriva över 269 i testkedjan, och 269 skulle skriva över 284 i drift. Därför:

- 284 rör inte svepet alls.
- 284 sätter in sitt tillägg i den definition som är installerad, efter en rad som finns exakt en gång i både 261:s och 269:s text. Finns raden inte exakt en gång stannar migreringen utan ändring.
- Installeras 269 efter 284 utan tillägget försvinner undantaget. Driftflödet kör bara de självtester som den installerade filen själv skapar, så 284:s självtest stoppar inte det. Därför har 269 fått en spärr överst: den stannar, innan något ändras, om 284 är installerad. 269 behöver få samma tillägg innan den installeras. Det är en ändring i en fil som Codex äger och ska granskas av Codex.

## Prov

Lokalt mot PostgreSQL 16 med repots stubbar (`tests/db/selftest.sh`), på main `8c3d221` plus 284. Hela kedjan på slutversionen körs av CI på PR:en; det är det bindande beviset.

| Prov | Utfall |
|---|---|
| Självtestet `zeus_selftest_larm_utreds_inte_284`, sex fall, på 269:s definition | 6 av 6 |
| Samma självtest på 261:s definition, som i drift (md5 `5823a033…` före, `6004b1d8…` efter) | 6 av 6 |
| Engångsstädningen på fixturer: köad utredning avbryts med sitt uppdrag, larmärenden stängs, ärende hos ägaren och ärende från annan källa orörda | grönt |
| Svepets fönster: elva gamla larmärenden och ett ärende från en annan källa. Efter två svep är alla elva loggrader utan utredning och det tolfte har nåtts | grönt |
| Omkörning ändrar ingen definition, och 284 lägger bara till: texten före och efter tillägget är oförändrad | grönt |
| Återställningen ger exakt samma text som före 284, och 284 går att lägga på igen | grönt |
| Sex medvetna försvagningar (mutationsprov) | 6 av 6 fångas |
| Tre spärrar i en kastbar kopia: 269 stannar när 284 är installerad, och 284 stannar på två sorters okänd källtext | 3 av 3 |
| Hela databaskedjan (`tests/db/selftest.sh`), kört på versionen före spärren i 269 och före sista justeringen av återställningen | grön, slutkod 0 |
| Slutversionens filer på en kopia av provdatabasen: återställning, fixturer, migrering och hela prov284 | grönt |
| Hela Python-sviten (`python3 -m unittest discover -s tests`) | 1 273 OK, 78 överhoppade |

## Risk

Kvalitetsklass enligt `scripts/kvalitet.py`: kritisk, eftersom en SQL-migrering ingår. Mandat: C-listad, eftersom ändringen rör vad som följer på larmen i 217, 253 och 277. Ägarens uttryckliga ja krävs före installation.

1. **Larm som ingen läser.** Ett larm som inte utreds blir en öppen loggrad. Läser ingen den har larmet i praktiken tystnat. Köägaren ska gå igenom loggraderna i sitt pass, och lägesraden i åtgärdsplanens steg Ä1 ska visa hur många som står öppna.
2. **Klumpstängningen läser inte ärendena.** Finns ett verkligt obehörigt merge bland de cirka 80 ärendena stängs det oläst. Ägaren har godkänt klumpstängningen. Ärendena raderas inte och är sökbara på texten "Stängt i klump enligt ägarbeslut 2026-11-11 (284)", och mergerapporterna i `zeus_merge_rapport` finns kvar.
3. **269 kan ta bort tillägget.** Se ovan. Spärren ligger överst i 269 och provas i `tests/db/selftest.sh` (prov284).
4. **Hela den resulterande funktionen står inte i filen.** Granskaren ser tillägget och raden det sätts in efter. Provet "vägen som i drift" visar den exakta md5 som driften ska få.

## Väntat utfall i drift

Med läget kl. 08:55 UTC den 11 november: 26 köade utredningar avbryts och 81 ärenden stängs. Ett mergeärende som ligger hos ägaren lämnas öppet. Siffrorna kan ha ändrats när installationen görs; migreringen skriver ut de faktiska antalen.

Kontrolleras före installation: att inga ordrar väntar på ett merge- eller installationsärende (`zeus_utredning_hall` med `slappt_at` tomt). Sådana ärenden stängs inte.

## Införande

1. PR, fyra gröna kontroller på exakt version, Codex kvalitetsgranskning.
2. Riktig provning i en tillfällig Supabase-gren: fixturer, migrering, prov och återställning. Kräver ägarens ja till kostnaden.
3. Ägarens ja i beslutskön för installation av 284.
4. Installation genom driftflödet (`zeus-drift-godkand.yml`), med torrkörning och självtester.
5. Efterkontroll: självtestet 6 av 6 i drift, antalet avbrutna utredningar och stängda ärenden, och inga nya utredningar av de två larmen under 24 timmar.
6. Därefter installeras 270. 269 väntar tills den har fått tillägget.

## Återställning

`supabase/rollback/284_larm_utreds_inte_automatiskt.sql` tar bort tillägget ur den installerade funktionen, gör öppna loggrader till incidentärenden igen och tar bort 284:s två funktioner. Stängda ärenden och avbrutna utredningar ligger kvar som historik. Provad lokalt, se tabellen.

## Inte gjort

Provning i Supabase-gren och installation. Ingenting är ändrat i drift.
