# 284: merge- och installationslarm utreds inte automatiskt

Prov, risk och införande. Skrivet av byggaren (Claude Code) 2026-11-11. Intern verifiering. Codex kvalitetsgranskar ändringen som större jobb enligt `docs/zeus/ROLLER.md`; första granskningen gällde version `416e8f6` och gav ett fynd som är rättat, se "Ändrat efter Codex granskning". Den rättade versionen är inte omgranskad när detta skrivs.

## Beslut och omfattning

Ägarbeslut Tobias 2026-11-11, steg K1 i `docs/granskning/ZEUS_ATGARDSPLAN.md`: automatiska utredningar av merge- och installationslarm stängs av, de köade avfärdas och de öppna larmärendena stängs i klump. Larmen finns kvar som loggrader.

Bakgrund (FAKTA ur drift, `docs/granskning/ZEUS_GRANSKNING.md` B07 och B08): sedan 7 november har svepet lagt ett betalt utredningsuppdrag per larm. 161 utredningar, 102 misslyckade. Den 11 november kl. 08:55 UTC låg 26 utredningar i kö, alla från de två larmen, och 82 larmärenden var öppna eller pågående (70 från `merge_vakt`, 12 från `ddl_vakt`).

## Vad 284 gör

1. `zeus_utredning_undantagen(kalla)`: sant för `merge_vakt` och `ddl_vakt`. Hårdkodad, så att en ändring kräver en granskad migrering.
2. `zeus_utredning_starta` får ett tillägg direkt efter sin första kontroll. Ett öppet ärende från en undantagen källa får ingen utredning och inget uppdrag. Det blir en öppen loggrad (klass `info`) och väljs därmed inte av svepet igen.
3. Engångsstädning i två steg. Inget raderas.
   - Utredningar för de två källorna avbryts tillsammans med sitt uppdrag, men bara när uppdraget inte har börjat: det väntar, eller det har fallit och väntar på ett nytt försök. Uppdragsraden, utredningsraden och ärenderaden låses först, villkoret prövas på de låsta raderna, och utredningen märks som avbruten bara när hjälparen i 261 svarar att den avbröt uppdraget. Ärendet ställs då tillbaka som öppet, på samma sätt som när ägaren ångrar en utredning i 261.
   - Öppna incidentärenden från de två källorna stängs, ett i taget under ärenderadens lås. Stängs inte: ärenden hos ägaren, ärenden som en order väntar på och ärenden vars utredning inte är avslutad. Ligger ärendet hos ägaren avbryts alltså en köad utredning, men ärendet står kvar öppet hos ägaren.
   - Loggrader (klass `info`) stängs inte. Det är larm som har kommit efter 284 och som köägaren ska läsa. En omkörning av migreringen stänger dem därför inte.
   - Ett uppdrag som har tagits, körs eller väntar på godkännande får gå klart. Ett uppdrag som redan har slutat (klart, fallet för gott eller avbrutet av någon annan) avslutas av ordinarie svep i 261, som läser resultatet och räknar kostnaden. Städningen rör varken utredningen eller ärendet i de fallen.
   - Städningen väntar aldrig på en rad som en annan session håller. Den hoppar över raden. Det som då blir kvar syns i efterkontrollen.

Orört: larmen själva (`zeus_merge_vakt`, `zeus_ddl_vakt`), svepet (`zeus_utredning_svep`) med sin billiga stängning av godkända mergeärenden, och utredningen av alla andra källor.

## Varför tillägget sätts in och funktionen inte skrivs om

261 är i drift. 269 är mergad men inte installerad, och den skriver om både `zeus_utredning_starta` och `zeus_utredning_svep`. En migrering som ersatte hela funktionen med en kopia av 261 skulle skriva över 269 i testkedjan, och 269 skulle skriva över 284 i drift. Därför:

- 284 rör inte svepet alls.
- 284 sätter in sitt tillägg i den definition som är installerad, efter en rad som finns exakt en gång i både 261:s och 269:s text. Finns raden inte exakt en gång stannar migreringen utan ändring.
- Installeras 269 efter 284 utan tillägget försvinner undantaget. Driftflödet kör bara de självtester som den installerade filen själv skapar, så 284:s självtest stoppar inte det. Därför har 269 fått en spärr överst: den stannar, innan något ändras, om 284 är installerad. 269 behöver få samma tillägg innan den installeras. Det är en ändring i en fil som Codex äger och ska granskas av Codex.

## Ändrat efter Codex granskning

Codex granskade version `416e8f6` och fann ett fel i engångsstädningen (allvarlighet hög): utredningen märktes som avbruten också när uppdraget inte hade avbrutits. Urvalet läste uppdragets läge utan lås, och hjälparens svar användes inte. Två vägar ledde fel:

1. Ett väntande uppdrag som togs av en annan session mellan urvalet och avbrottet. Återskapat lokalt med två sessioner: uppdraget blev taget, utredningen märktes ändå som avbruten och ärendet stängdes.
2. Ett uppdrag som redan var klart men vars resultat svepet inte hade läst. Utredningen märktes som avbruten och ärendet stängdes innan resultatet lästs.

Under rättningen hittade jag ett tredje fall av samma slag, i stängningen av ärendena: en annan session som lade en utredning på ett öppet larmärende medan städningen körde. Den gamla stängningen var en enda uppdatering, som stängde ärendet fast den nya utredningen stod kvar. Återskapat lokalt med två sessioner.

Två saker till ändrades i samma del, båda egna fynd. Ett ärende vars utredning avbryts ställs tillbaka som öppet i samma steg, så att det inte kan bli stående som "pågår" utan utredning när det inte stängs (ärenden hos ägaren). Och städningen stänger bara incidentärenden, inte loggrader, så att en omkörning av migreringen inte stänger larm som har kommit efter 284.

Rättningen är beskriven under "Vad 284 gör", punkt 3. Tillägget i `zeus_utredning_starta`, återställningen och spärren i 269 är oförändrade.

## Prov

Lokalt mot PostgreSQL 16 med repots stubbar (`tests/db/selftest.sh`), på main `e9bf5ef` plus 284. Hela kedjan på slutversionen körs av CI på PR:en; det är det bindande beviset.

| Prov | Utfall |
|---|---|
| Självtestet `zeus_selftest_larm_utreds_inte_284`, sex fall, på 269:s definition | 6 av 6 |
| Samma självtest på 261:s definition, som i drift (md5 `5823a033…` före, `6004b1d8…` efter) | 6 av 6 |
| Engångsstädningen på tretton fixturer, minst en för varje läge ett uppdrag kan ha. Väntande uppdrag och uppdrag som väntar på nytt försök avbryts med sin utredning, och ärendet stängs. Ligger ärendet hos ägaren avbryts utredningen och ärendet står kvar öppet hos ägaren. Taget, körande, väntande på godkännande, klart, fallet för gott och avbrutet lämnas med utredning och ärende. Ärende hos ägaren utan utredning och ärende från annan källa orörda | grönt |
| Ordinarie svep efter städningen: det klara resultatet läses och ärendet stängs av 261. Fallet och avbrutet uppdrag räknas som misslyckat försök, och ärendet blir en loggrad utan ny utredning. Körande uppdrag lämnas | grönt |
| Fyra försvagade varianter av städningen, var och en i en egen kopia. Städningens första steg som det var i `416e8f6` (brett urval, inget lås, svaret oanvänt), bara breddat urval, och hjälparen som svarar nej med och utan att svaret används. Provet ska bli rött med just det läge varianten ger | 4 av 4 |
| Kapplöpning med två sessioner: en annan session håller ett uppdrag den just har tagit och ett ärende den just lägger en utredning på. Städningen får inte vänta på låsen och inte röra något av dem. En andra körning tar den utredning som lades under den första | grönt |
| Samma kapplöpning mot städningen i `416e8f6` | rött, som väntat: den väntar på uppdragsraden |
| Svepets fönster: elva gamla larmärenden och ett ärende från en annan källa. Efter två svep är alla elva loggrader utan utredning och det tolfte har nåtts | grönt |
| Omkörning ändrar ingen definition och stänger ingen loggrad, och 284 lägger bara till: texten före och efter tillägget är oförändrad | grönt |
| Återställningen ger exakt samma text som före 284, och 284 går att lägga på igen | grönt |
| Sex medvetna försvagningar (mutationsprov) | 6 av 6 fångas |
| Tre spärrar i en kastbar kopia: 269 stannar när 284 är installerad, och 284 stannar på två sorters okänd källtext | 3 av 3 |
| Hela databaskedjan (`tests/db/selftest.sh`) på den rättade versionen | grön, slutkod 0 |
| Hela Python-sviten (`python3 -m unittest discover -s tests`) | 1 273 OK, 78 överhoppade |

## Risk

Kvalitetsklass enligt `scripts/kvalitet.py`: kritisk, eftersom en SQL-migrering ingår. Mandat: C-listad, eftersom ändringen rör vad som följer på larmen i 217, 253 och 277. Ägarens uttryckliga ja krävs före installation.

1. **Larm som ingen läser.** Ett larm som inte utreds blir en öppen loggrad. Läser ingen den har larmet i praktiken tystnat. Köägaren ska gå igenom loggraderna i sitt pass, och lägesraden i åtgärdsplanens steg Ä1 ska visa hur många som står öppna.
2. **Klumpstängningen läser inte ärendena.** Finns ett verkligt obehörigt merge bland de cirka 80 ärendena stängs det oläst. Ägaren har godkänt klumpstängningen. Ärendena raderas inte och är sökbara på texten "Stängt i klump enligt ägarbeslut 2026-11-11 (284)", och mergerapporterna i `zeus_merge_rapport` finns kvar.
3. **269 kan ta bort tillägget.** Se ovan. Spärren ligger överst i 269 och provas i `tests/db/selftest.sh` (prov284).
4. **Hela den resulterande funktionen står inte i filen.** Granskaren ser tillägget och raden det sätts in efter. Provet "vägen som i drift" visar den exakta md5 som driften ska få.
5. **Något kan bli kvar efter städningen.** Städningen hoppar över rader som en annan session håller, och den ser inte en utredning som läggs medan den körs. En sådan utredning står kvar i kön med sitt ärende öppet. Det är ett rätt men ofärdigt läge, inte ett felaktigt. Migreringen skriver ut hur många utredningar som lämnades, och efterkontrollen nedan listar dem. Med molnet avstängt, som nu, tar ingen uppdrag ur kön under installationen.

## Väntat utfall i drift

Med läget kl. 10:15 UTC den 11 november (läst i drift, bara läsning): 26 utredningar från de två larmen står i kö, alla med ett uppdrag som väntar. De avbryts. 83 larmärenden är öppna eller pågående, varav två ligger hos ägaren. 81 stängs och två lämnas. Ingen order väntar på något av ärendena (`zeus_utredning_hall` har ingen osläppt rad som pekar på dem). Siffrorna kan ha ändrats när installationen görs; migreringen skriver ut de faktiska antalen.

Kontrolleras på nytt före installation: att inga ordrar väntar på ett merge- eller installationsärende. Sådana ärenden stängs inte.

## Införande

1. PR, fyra gröna kontroller på exakt version, Codex kvalitetsgranskning.
2. Riktig provning i en tillfällig Supabase-gren: fixturer, migrering, prov och återställning. Kräver ägarens ja till kostnaden.
3. Ägarens ja i beslutskön för installation av 284.
4. Installation genom driftflödet (`zeus-drift-godkand.yml`), med torrkörning och självtester.
5. Efterkontroll: självtestet 6 av 6 i drift, antalet avbrutna utredningar och stängda ärenden, och inga nya utredningar av de två larmen under 24 timmar. Dessutom, före steg K2 (molnet på): inga pågående utredningar för de två källorna får stå kvar med ett uppdrag som väntar. Frågan är `select u.id, t.status from zeus_utredning u join zeus_arende a on a.id = u.arende_id left join agent_tasks t on t.id = u.task_id where u.status = 'pagar' and a.kalla in ('merge_vakt', 'ddl_vakt')`. Står något kvar redovisas det för ägaren innan molnet slås på.
6. Därefter installeras 270. 269 väntar tills den har fått tillägget.

## Återställning

`supabase/rollback/284_larm_utreds_inte_automatiskt.sql` tar bort tillägget ur den installerade funktionen, gör öppna loggrader till incidentärenden igen och tar bort 284:s två funktioner. Stängda ärenden och avbrutna utredningar ligger kvar som historik. Provad lokalt, se tabellen.

## Inte gjort

Omgranskning av den rättade versionen, provning i Supabase-gren och installation. Ingenting är ändrat i drift.
