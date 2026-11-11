# 287: startväg för kvittona

Prov, risk och införande. Skrivet av byggaren (Claude Code) 2026-11-11. Intern verifiering; Codex kvalitetsgranskar ändringen som större jobb enligt `docs/zeus/ROLLER.md`.

Numret: K3 byggdes som 286. Det numret togs samma dag av PR 556, så migreringen heter 287 sedan kl. 16 UTC. Bara namnen är ändrade: filnamn, funktionsnamn, cronjobbets namn och låsnyckeln. Hela provomgången är körd om på 287 ovanpå main `7a52886`.

## Beslut och omfattning

Ägarbeslut Tobias 2026-11-11, steg K3 i `docs/granskning/ZEUS_ATGARDSPLAN.md`: kvittona ska få en startväg. Kravet på ett färskt kvitto behålls.

Bakgrund (FAKTA ur drift, `docs/granskning/ZEUS_GRANSKNING.md` B02): sedan 279 väljs en byggare bara om vägen har ett klart anrop som är högst 24 timmar gammalt för samma arbetsyta, leverantör, modell och klass. Ett kvitto uppstår bara ur ett anrop, och ett anrop görs bara till en väg som har kvitto. Det senaste bygganropet gjordes 7 november. Sedan dess är ingen byggare valbar, och inget i systemet ändrar på det. Zeus eget bygge och projektbyggen går samma väg, så det gäller båda.

## Vad 287 gör

1. `zeus_kvitto_startvag_kandidater_287(arbetsyta, klocka)` listar de byggvägar som får ett prov: vägar i `koda-liten` eller `koda-stor` vars enda hinder i rankningen är `fresh_role_receipt_missing`, och som dessutom
   - inte är valbara i någon byggklass,
   - har minst ett lyckat anrop i arbetsytan de senaste 30 dygnen,
   - inte har något anrop alls i arbetsytan de senaste 24 timmarna,
   - inte har något osäkert eller reserverat anrop i arbetsytan.
2. `zeus_kvitto_startvag_287(arbetsyta, klocka)` lägger ett kontrollprov (273) för högst tre kandidater per körning, i rankningens ordning, med den byggklass där vägen står högst. Finns redan ett tillgängligt kort för paret väcks det i stället.
3. Ett cronjobb kör funktionen var femtonde minut för arbetsytan `projekt`.

Resten gör det som redan finns: 273:s återprov tar provet, Växeln gör ett litet anrop med tvingat verktygsanrop, och det klara anropet är kvittot. Vägen är då valbar i 24 timmar. Följer byggtrafik hålls kvittot färskt av den. Annars läggs ett nytt prov nästa dygn.

Klockan är en parameter, som i 273:s `zeus_modellanslutning_nasta`. I drift är den nu. Självtestet ställer fram den, eftersom en loggrad inte kan skapas bakåt i tiden.

## Varför villkoren ser ut som de gör

Ett kontrollprov spärrar parets vanliga anrop i arbetsytan tills provet är klart (273:599–624). Därför läggs ett prov bara när det inte finns något att spärra:

- **Inte valbar i någon byggklass.** Byggarvalet godtar en modell som är valbar i någon av de två byggklasserna (279:600 med flera). En väg utan kvitto kan alltså inte bli vald, och har ingen byggtrafik att störa.
- **Inget anrop det senaste dygnet.** Skyddar par som används på annat sätt i arbetsytan.
- **Ett lyckat anrop de senaste 30 dygnen.** Vägar som aldrig har fungerat får inget prov. De behöver en nyckel eller ett saldo först.
- **Inget osäkert eller reserverat anrop.** 273 ställer då kortet i avstämning i stället för att prova det (273:372–376), och ett kort i avstämning spärrar leverantörens alla modeller i arbetsytan (279:13–15). Osäkra anrop stäms bara av av ägaren. De elva som fanns bokfördes 11 november på ägarens beslut.

## Vad som inte ändras

273:s kort, prov, grindar och återprov. 279:s rankning och kravet på färskt kvitto. Växeln. Inga spärrar, tak, behörigheter eller larm.

## Prov

Lokalt mot PostgreSQL 16 med repots stubbar. Hela kedjan på slutversionen körs av CI på PR:en; det är det bindande beviset.

De fem första raderna är körda om på den här versionen (287, efter ändringen nedan) den 11 november kl. 15:46 UTC, i en kopia av en provdatabas där 273, 279 och 284 är installerade. Samma prov ingår i databaskedjan.

| Prov | Utfall |
|---|---|
| Självtestet `zeus_selftest_kvitto_startvag_287`, sju fall, i en isolerad testarbetsyta. Fall 3 kör 273:s riktiga provflöde: molnet tar provet, anropet reserveras och blir klart, provet avslutas, och vägen blir valbar i rankningen | 7 av 7 |
| Tidsgränserna med den riktiga klockan, på loggrader lagda bakåt i tiden: 29 dygn räcker och 31 räcker inte; 23 timmar hindrar och 25 hindrar inte | grönt |
| Omkörning ändrar ingen definition | grönt |
| Återställningen tar bort funktionerna, och 287 går att lägga på igen | grönt |
| Tio medvetna försvagningar (mutationsprov), var och en fångad på väntat fall | 10 av 10 |
| Hela databaskedjan (`tests/db/selftest.sh`), som 286 ovanpå `c67e233` | grön, slutkod 0, på andra körningen. Den första föll i ett orelaterat prov (`tests/db/modellval_279.sql` rad 175), på ett tabellås utan väntan som är tidsberoende; anmält till köägaren |
| Hela databaskedjan på den här versionen (efter ändringen nedan, med main `32fbc21` inmergad) | grön, slutkod 0, på första körningen. `mutationsprov 287: 10/10`. Proven för 284 är orörda: `varianter 284: 4/4`, `mutationsprov 284: 6/6`, `kapplöpning 284: ok`, `spärrar 284: 3/3` |
| Hela Python-sviten (`python3 -m unittest discover -s tests`) på den här versionen | 1 275 OK, 78 överhoppade |

## Ändrat efter Geminis granskning, 11 november kl. 15:45 UTC

Gemini lämnade två anmärkningar på [PR 734](https://github.com/Carneteg/Project-Zeus/pull/734), båda med prioritet medel.

1. **Tagen.** Kortet läggs nu med `access_path` utskriven (`'vaxel'`) i stället för kolumnens standardvärde. Frågan före och konfliktmålet efter gäller just den vägen. Ändras standardvärdet någon gång hade startvägen annars slutat lägga kort utan att något syntes. I dag är det ingen skillnad: standardvärdet är `'vaxel'`, och 273 lägger sina egna kort på samma sätt (273:242–248).
2. **Inte tagen.** Förslaget var att kortets tider (`next_probe_at`, `detected_at`) ska sättas från klockparametern `p_nu` i stället för `now()`. De ska följa den riktiga klockan: 273 avgör med `now()` om ett kort är förfallet (273:363) och räknar bevis från `detected_at` (273:98). I drift är `p_nu` lika med `now()`, så förslaget ändrar inget där. I självtestet ställs `p_nu` två dygn fram, och då hade kortet aldrig blivit förfallet. `p_nu` styr bara urvalet av kandidater. En kommentar i koden säger det nu.

## Risk

Kvalitetsklass enligt `scripts/kvalitet.py`: kritisk, eftersom en SQL-migrering ingår. Mandat: lågrisk enligt `docs/zeus/ROLLER.md`. Ändringen lägger till funktioner som använder 273 som den är, och rör inga spärrar.

1. **Ett prov som faller spärrar paret.** Kortet står då som otillgängligt. 273 gör tre nya försök (5, 15 och 60 minuter). Därefter står kortet kvar tills ägaren ger en ny signal i Kommandobryggan. Paret var inte valbart före provet heller, så bygget blir inte sämre, men spärren gäller parets alla klasser i arbetsytan.
2. **Varje prov kostar ett litet anrop.** Högst 96 svarstokens per prov, högst tre prov per kvart, och i praktiken ett prov per väg och dygn så länge vägen saknar trafik.
3. **Kvittot visar att vägen svarar, inte att modellen bygger bra.** Provet är ett tvingat verktygsanrop. Vilken modell som bygger bäst visar först utfallen. Provbänken i steg K4 ska ta över som källa.
4. **Bara byggklasserna.** Förbedömningen använder klassen `klassa` i arbetsytan `projekt`. Den driftsatta Växeln kräver inget kvitto där. När huvudversionens Växel driftsätts (K5) behöver också den klassen ett kvitto. Det ingår inte här.
5. **Verkan kräver molnet.** Återprovet körs som molnuppdrag. Med molnet avstängt läggs korten men provas inte, och paren står då spärrade. Installera därför 287 när molnet är på (K2), eller slå på molnet direkt efter installationen. Codex installationer har hittills gjorts med molnet av. Ett kort som läggs under en sådan paus provas när molnet är på igen.
6. **En modell med annan trafik får inget prov.** Dygnsregeln skyddar levande trafik. En modell som används för andra klasser i arbetsytan men inte har byggt på ett dygn får därför inget startprov, och kan stå utan byggkvitto tills provbänken i K4 finns. I dag har byggmodellerna bara byggtrafik i arbetsytan `projekt`; förbedömning och granskning går till andra modeller (läst i drift 11 november). Fallet finns alltså inte nu.

## Väntat utfall i drift

Med läget kl. 11:40 UTC den 11 november (läst i drift, bara läsning): fyra vägar uppfyller villkoren. Läses om före installationen, eftersom villkoren är tidsberoende.

| Ordning | Väg | Klass |
|---|---|---|
| 1 | anthropic/claude-sonnet-5-5 | koda-liten |
| 4 | anthropic/claude-opus-5-5 | koda-stor |
| 4 | moonshot/kimi-k3 | koda-liten |
| 5 | anthropic/claude-fable-5-1 | koda-stor |

Första körningen lägger prov för de tre första, nästa för den fjärde. Tre vägar får inget prov, eftersom de saknar ett lyckat anrop de senaste 30 dygnen: gemini_aistudio/gemini-3.8-flash, deepseek/deepseek-flash och xiaomi_mimo/mimo-v2.6-pro.

## Införande

1. PR, fyra gröna kontroller på exakt version, Codex kvalitetsgranskning.
2. Riktig provning i en tillfällig Supabase-gren, med återställning.
3. Ägarens beslut för installation (kvalitetsklass kritisk).
4. Installation genom driftflödet när molnet är på.
5. Efterkontroll: självtestet 7 av 7 i drift, korten syns i Kommandobryggan, proven blir klara, och `zeus_modell_ranking('projekt', ...)` visar valbara byggare, däribland en som inte är Anthropic.

## Återställning

`supabase/rollback/287_startvag_for_kvitton.sql` tar bort cronjobbet och funktionerna. Kort som redan är lagda ligger kvar och sköts av 273. Provad lokalt, se tabellen.

## Inte gjort

Granskning, provning i Supabase-gren och installation. Ingenting är ändrat i drift.
