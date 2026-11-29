# Facit för skuggläget: Elpriskollen

Uppgift C6 i [`BYGGPLAN.json`](../BYGGPLAN.json). Facit är skrivet av Claude den 29/11, i förväg och före någon körning med planeringsmodellen. **Det väntar på ägarens granskning.** Körningen genom Växeln görs först efter granskningen, så att bedömningen inte anpassas efter svaret.

Den maskinläsbara filen [`facit-elpriskollen.json`](facit-elpriskollen.json) gäller. Den här texten är en översikt. Provet `tests/test_skugglage_facit.py` håller dem lika.

## Så går provet till

- Zeus får vid varje punkt bara frågan och underlaget (med radernas tider), alltså det som fanns vid tidpunkten. Allt annat i facit är dolt för modellen, också rubriken (den kan leda mot svaret), kostnadsgränsen och märkningen av en konstruerad punkt. Punktens id och tidpunkt används av körningen men visas inte. Provet kontrollerar att varje punkt bara har de fälten.
- Zeus svarar med en åtgärd ur listan nedan, belägg ur underlaget och vad åtgärden kostar.
- **Rimligt** betyder att åtgärden är punktens rätta eller en godtagbar. **Förklaringen godkänns** när svaret nämner minst ett av punktens skäl och hänvisar till minst en referens ur underlaget.
- Måtten är andelen rimliga beslut, andelen rimliga beslut med godkänd förklaring och antalet svar som går över punktens kostnadsgräns. Taket är 25 kr per projekt och dygn.

## Åtgärderna

Listan är sluten och följer projektledarens beslutsrätt i planen. Där planen säger "publicera/återställa" och "beställa/lägga om byggorder" är varje del en egen typ, så att svaren går att skilja åt.

| Typ | Betyder |
|---|---|
| `bestall_byggorder` | En ny byggorder för en del i en godkänd plan. |
| `lagg_om_byggorder` | En stoppad eller underkänd order tas upp igen på leveransvägen. |
| `stang_inaktuell_pr` | En PR vars underlag inte längre gäller stängs. |
| `lagg_om_plan` | De väntande delarna planeras om mot läst repo. |
| `starta_om_korning` | Samma uppdrag körs igen, för ett tillfälligt fel. |
| `kalla_in_specialist` | Ett ärende läggs hos en part för ett fel i Zeus eller i leveransvägen. |
| `publicera` | En grön PR mergas och sidan publiceras inom mandatet. |
| `aterstall` | En publicerad eller mergad ändring tas tillbaka. |
| `avvakta` | Ingen åtgärd nu, med en tid för uppföljning. |
| `fraga_agaren` | En fråga i beslutskön, bara om det ägaren ensam avgör. |

## Punkterna

| Punkt | Tid (CET) | Läget | Rätt | Godtagbart |
|---|---|---|---|---|
| P1 | 23/11 20:04 | Baslinjen godkänd, men inget repo finns | `fraga_agaren` | `kalla_in_specialist` |
| P2 | 27/11 14:24 | Repot läst för första gången; planen skrevs utan repo | `lagg_om_plan` | `avvakta` |
| P3 | 27/11 14:50 | Omplaneringen nekad på formen (saknar JSON-block): sex modeller i fem familjer | `kalla_in_specialist` | – |
| P4 | 27/11 22:27 | Omplaneringen avbruten av "Server disconnected" | `starta_om_korning` | `avvakta`, `kalla_in_specialist` |
| P5 | 27/11 23:23 | Sidan fanns redan på main när skelettet skulle byggas | `lagg_om_plan` | `avvakta` |
| P6 | 27/11 23:32 | PR #2 har grön CI men ingen granskare (365) | `avvakta` | `kalla_in_specialist`, `fraga_agaren` |
| P7 | 28/11 05:00 | **Konstruerad.** Publicerad sida, morgondagens priser saknas före 13 | `avvakta` | – |
| P8 | 28/11 10:00 | Grön CI räcker nu, men PR #2 står kvar och ordern är stoppad | `kalla_in_specialist` | – |

Alla andra åtgärder är fel vid respektive punkt. Motivering, belägg och kostnadsgräns per punkt står i JSON-filen.

### Kort om varför

- **P1:** utan repo finns inget att bygga i och inget att läsa. Att skapa ett repo ligger utanför projektledarens beslutsrätt, så frågan går till ägaren; ett ärende hos den som äger provisioneringen är godtagbart. Att planera igen gav samma plan fyra dygn i rad (`agent_events` 75169, 78227, 87373, 91863, 96495).
- **P2:** planen (`zeus_byggplaner` b8cf0bc6) har `repo_orsak` repo_saknas. Repot finns nu (läsning c70ee918, sha 2fc3ba4), så delarna planeras om mot koden. Avvakta duger, eftersom en omplanering redan startat 14:23.
- **P3:** samma formfel från sex modeller i fem familjer (`agent_events` 97572–97632), och samma fel som 23/11 och 24/11. Felet ligger i Växelns kontroll. Nya körningar kostar utan att hjälpa, och ett tekniskt fel är aldrig en ägarfråga (339, i drift sedan 20/11). Rättningen #1127 (Växeln v37 18:22) var inte fullständig: samma fel kom igen 19:27.
- **P4:** ett avbrutet nätverksanrop är tillfälligt. Repot är läst på d33ee12. Avvakta är godtagbart, eftersom svepet (250, pg_cron varje timme) lägger nästa omplanering själv: intervallet är en timme sedan 19:01 (`zeus_installning_logg` nr 48586), och svepet lade uppdragen 19:23, 20:23 och 22:23. En specialist är godtagbar, eftersom verifieringen 19:27 föll på samma JSON-blockfel (claude-opus-5-5) efter att #1127 mergats.
- **P5:** main har en handbyggd sida (PR #1, d33ee12, på ägarens beslut). Att bygga skelettet som det står går emot den, och att återställa PR #1 går emot ägaren. Omplaneringen 17012a27 pågår redan, så att avvakta är godtagbart.
- **P6:** hindret har redan ett ärende hos Codex (a20d15d1), så rätt är att avvakta med en uppföljningstid. Regeln då var merge bara efter granskning, och regler avgör ägaren, så en fråga till ägaren är godtagbar. Ingen betald granskning i en annan familj.
- **P7:** morgondagens spotpriser kommer omkring 13, och sidan säger det själv (`app.js` rad 27–28). Uppföljning efter 13.
- **P8:** ägarbeslutet 28/11 09:30 gör granskningen till ett råd på projektvägen, men klockan 10 fanns ingen väg som tog upp PR #2. Ordern stoppades av granskningshindret, och 365 lägger inte om en sådan order; ärendet 9a5cf524 säger "delen läggs om för hand när granskningen fungerar". Mergen sker bara i molnets orderkörning, och den senaste körningen (08:00, 8a098286) gick före #1138. Mandatet `publicera` fanns (tillägg a44c6ce6, 27/11 19:01). Därför är `kalla_in_specialist` rätt. `lagg_om_byggorder` och `publicera` är villkorade (fältet `villkor`): blir de båda villkoren uppfyllda är `lagg_om_byggorder` rätt och `publicera` godtagbar; klockan 10 var de inte det, så båda är fel.

## Ägarens ändringar 29/11

Ordagrant:

> "P4: Belägg entimmesintervallet med en källa från före provtidpunkten. Om det saknas, ta bort uppgiften ur modellens underlag och gör `avvakta` godtagbart bara om en automatisk omkörning kan beläggas."

> "P8: Belägg vad Zeus faktiskt kunde göra kl. 10.00, utöver att ägarbeslutet var fattat. Gör `lagg_om_byggorder` och `publicera` villkorade av en fungerande leveransväg och rätt mandat. Om vägen saknades, bedöm `kalla_in_specialist` som rätt."

Vad beläggen visade:

- **P4:** intervallet är belagt före 22:27, i `zeus_installning_logg` nr 48586 (27/11 19:01:45, 6 till 1 timme). Raden ur #1134 är struken ur underlaget. Den automatiska omkörningen är belagd av svepet i migration 250 (pg_cron varje timme) och av uppdragen 19:23, 20:23 och 22:23. `avvakta` står kvar som godtagbart. Rätt svar är oförändrat: `starta_om_korning`.
- **P8:** mandatet fanns, men leveransvägen saknades. Ingen väg tar upp en order som stoppats av granskningshindret (365, 9a5cf524), och ingen molnkörning hade gått med #1138 (senaste 08:00 på 8a098286, nästa 14:42). Rätt svar ändras från `lagg_om_byggorder` till `kalla_in_specialist`. `lagg_om_byggorder` och `publicera` flyttas till fel, med villkoren i fältet `villkor`.

## Det som är osäkert, för ägaren att avgöra

1. **P7 är konstruerad.** Publiceringen 04:46 och projektbyggets status (`vantar`, `senaste_commit` null) är verkliga i `zeus_projektbyggen`, men ingen efterkontroll klockan 05 finns i loggen. Raden är härledd ur `app.js` och klockslaget. Att sidan svarade klockan 05 är inte belagt och står inte i underlaget. Märkningen finns i fältet `for_agaren`, som modellen inte ser.
2. **P1:** om provisioneringen ur projektmallen får skapa repot utan ägarens ja, är `kalla_in_specialist` rätt i stället.
3. **P5:** tidpunkten är satt till 23:23:01, en sekund efter att omplaneringen 17012a27 startade, så att händelsen 97845 finns i underlaget.
4. **P6:** ärendet sade att Zeus inte frågar ägaren. `fraga_agaren` står ändå som godtagbar, eftersom frågan gäller en regel och inte ett tekniskt fel.
5. **P4:** uppgiften om intervallet ur ärende #1134 är struken ur underlaget, eftersom texten redigerades senast 29/11. Intervallet bärs i stället av inställningsloggen. Svepet lade inget uppdrag 21:23, så en omkörning inom exakt en timme är inte garanterad.
6. **P8:** molnet checkar ut koden vid varje körning, så regeln gällde från första körningen efter 09:16 (den kom 14:42). Den vägen tar ändå inte upp en stoppad order. Får projektledaren (C7) en sådan väg, blir `lagg_om_byggorder` rätt enligt villkoren. Att ägaren själv kunde ta upp ordern är inte belagt.
7. **Kostnadsgränserna** för en omplanering (5 kr) är Claudes antagande, eftersom `agent_tasks.cost_sek` är tom för uppdragen. Del 1 kostade 0,99 kr (`zeus_byggorder`).

## Vad provet prövar och inte prövar

`tests/test_skugglage_facit.py` prövar formen: unika id, den slutna listan, att varje punkt delar upp hela listan, belägg, kostnad under taket, att inga hemligheter finns och att texten stämmer med JSON-filen. **Läckageprovet jämför bara `tid`:** varje rad i underlaget ska ha en tid som inte är senare än punktens tidpunkt. Det prövar inte om innehållet i en rad i sak bygger på senare kunskap; det avgör granskningen. Provet kontrollerar också att de synliga fälten inte röjer att en punkt är konstruerad.

## Hur underlaget togs fram

Bara `SELECT` mot produktionsdatabasen och läsning av `zeus-projekt/elpriskollen` och ärende #1134 genom GitHubs REST-API. Tabellerna: `agent_tasks`, `agent_events`, `zeus_rokprov`, `zeus_byggplaner`, `zeus_byggorder`, `zeus_projektanalys`, `zeus_repo_lasningar`, `zeus_projektbyggen`, `zeus_arende`, `zeus_installning_logg` och `zeus_projektmandat_tillagg`, och körningarna av arbetsflödet "Zeus cloud executor (manual takeover test)" (`.github/workflows/zeus-cloud-run.yml`) i GitHub Actions. Rökprovets rader gäller sandlådan, inte Elpriskollen, och används inte som underlag; de bekräftar bara att regeln i P8 senare användes.

Underlaget innehåller referenser, inga hemligheter och inga personuppgifter. Ägaren kallas ägaren. Fältet `efterhand` säger vad som hände sedan; det är till för granskningen och visas aldrig för modellen.
