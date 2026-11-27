> Införd i repot 2026-11-25 ur Claudes plan samma kväll (cirka 20:15 CET). Planen är ingen ändring av mandatet i sig; mandatet står i [`docs/zeus/AUTONOMI.md`](../zeus/AUTONOMI.md), avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra", och Tobias ord står i [`docs/zeus/AGARBESLUT.md`](../zeus/AGARBESLUT.md).

> Rättelser vid införandet: (1) `bygge.planera_auto` är på i drift (läst med SELECT 2026-11-25). Det som stoppar planeringen är att varje planversion ändå kräver ägarens godkännande. (2) Det gemensamma månadstaket `budget.manadstak_totalt_sek` är 5 000 kr i drift. Tobias val 2 500 kr gäller Zeus modellkostnad under piloten och blir en egen gräns, se "Öppna punkter".

# Zeus ända till ända, version 2 (25/11 cirka 20:15 CET)

Den här delen ersätter tidigare planer där de säger emot varandra. Den ändrar inga spärrar för pengar, nycklar eller nödstopp.

## Varför det skaver (kartlagt i kod, repo och drift 25/11)
1. **Ingen driver projektet.** Kedjan knuffas fram av cirka 15 fristående svep. Ingen funktion svarar på "projekt X: nästa steg, vem gör det, varför står det". `zeus_projektens_lage` (313) läser bara läget för skärmen. När något fastnar går ärendet till en assistent (Claude eller Codex), inte till Zeus.
2. **Kedjan är fysiskt bruten.**
   - Efter merge händer ingenting: enda anroparen av `publicera` är den avstängda datorarbetaren (`worker_v1_2.py:1847`). Därför finns ingen adress, inga besök, inga erbjudanden.
   - Importerade repon (Mingle, Polymorphic) har `automerge=False` (`cloud/projektpr.py:465`), så varje byggdel väntar på Tobias.
   - En order utan granskare står kvar i `granskas` för alltid. En stoppad order fryser hela planen.
   - Varje planversion kräver ägarens godkännande. `bygge.planera_auto` är på i drift (läst med SELECT 2026-11-25), men det hjälper inte så länge varje ny planversion ändå väntar på ägarens ja.
   - Planering görs av billigaste modellen. Växeln svarar "ingen_modell" 14 gånger på 7 dygn.
   - Erbjudande, support och slingan från mätning till nästa mål saknas helt.
3. **Arbetssättet äter kapaciteten.**
   - 135 av 141 commits den senaste veckan ändrar samma tre filer (RESERVATIONER, AGARBESLUT, STATUS). Varje merge får de andra PR:erna att krocka, granskningen blir ogiltig och databasjobbet på upp till 120 minuter körs om.
   - Tobias får cirka 18 frågor per dygn. 65 % gäller procedur (merge-ja, drift-ja med sha, roller), 14 % gäller affären.
   - Av 1 161 commits på 30 dagar är 38 % styrning och kvitton, 39 % plattform, 12,5 % projekt och under 0,5 % marknad och sälj. Inget projekt har nått publicering.

## Princip
Zeus driver projekten. Assistenterna (Claude, Codex, Cursor) lagar Zeus när Zeus fastnar, och bygger aldrig projektens kod för hand. Framsteg mäts i hur långt piloterna har kommit i kedjan, inte i antal migrationer.

## Mandatet (Tobias svar under "Underlag", läst så här)
- **Zeus beslutar själv det som går att ångra, och bara det som räknas upp här:** merge och publicering i projektens repon (även importerade), första publiceringen, migrationer med provad återställning som inte tar bort eller skriver över data, radering av data och Zeus egna ändringar som går att ångra (egna migrationer på samma villkor, och publicering av Växeln när den föregående versionen finns kvar). Radering görs alltid med säkerhetskopia först och provad återläsning, så att den går att ångra, och gäller inte personuppgifter. En migration som tar bort eller skriver över data följer villkoren för radering, annars är den BK-C. *Säkerhetskopian och att Zeus egna ändringar ingår är Claudes läsning av "går att ångra inklusive radering", som Tobias kan ändra.* Hela texten står i `docs/zeus/AUTONOMI.md`, avsnittet "Ändring 2026-11-25".
- **Kvar hos Tobias:** pengar utöver budget, konton, nycklar och hemligheter, avtal och juridik, riktning, radering av personuppgifter, och ändringar av själva mandatet, budgettaken, nödstoppet, skyddet mot loopar och larmet om takten. BK-B kategori 2–8 och C-listan går före mandatet.
- Mandatet förs in i `docs/zeus/AUTONOMI.md` som ett nytt avsnitt, som flyttar dessa beslut till BK-A. Någon ny klass införs inte. Filen står på C-listan, så Tobias mergar just den PR:en. Utöver den har planen ett procedurbeslut till: "publicera Växeln" i fas 0.

## Fas 0: töm kön (pågår, klart 26/11)
- Merge och drift: #1093 (358), #1049 (356), #1068, #1076, #1084, Cursors mergeklara PR:er och kvittona.
- 363 (starkaste modellen planerar) och 364 (arbetsfördelare och mått) byggs nu av två byggare.
- Växeln publiceras när #1076 och #1084 är inne. Det kräver Tobias "publicera Växeln" tills mekanismen för publicering av Växeln (föregående version sparad, återställning provad) finns och mandat-PR:en är mergad.

## Fas 1: mandat och arbetssätt (1–2 dagar, tar bort väntan)
| # | Åtgärd | Filer | Vem |
|---|---|---|---|
| 1.1 | Nytt avsnitt "går att ångra" i AUTONOMI, med listan ovan (flyttar besluten till BK-A) | `docs/zeus/AUTONOMI.md`, `AGENTS.md` | Claude skriver, Tobias mergar |
| 1.2 | Drift-ja per klass: en migration med återställning som CI har provat, och som inte tar bort eller skriver över data, godkänns av klassaren. En migration som tar bort eller skriver över data följer 1.6, annars är den BK-C. Sha binds automatiskt av driftflödet | `scripts/zeus_drift_godkand.py`, `docs/zeus/DRIFT.md` | Claude |
| 1.3 | En fil per post i stället för tre delade filer: `docs/zeus/uppdrag/<id>.json`, `docs/zeus/agarbeslut/<datum>-<namn>.md`, `supabase/migrations/drift_ja/<nr>.json`, `status/<nr>.json`. Samlade vyer byggs i CI | `scripts/reservationer.py`, `scripts/zeus_drift_godkand.py`, proven som läser filerna | Claude |
| 1.4 | Granskningen gäller PR:ens egen diff (patch-id), inte head. Merge-kö i GitHub. Kvittot committas av driftflödet utan egen PR. Databasjobbet körs bara när `supabase/` eller `tests/db/` ändras, och hela kedjan körs varje natt | `.github/workflows/kontrakt.yml`, `.github/workflows/zeus-drift-godkand.yml`, `scripts/ci_databas_behovs.py` | Claude, Codex granskar |
| 1.5 | Ett beslutspaket per dygn till Tobias på fliken "Väntar på dig", i stället för frågor i chatten | `sites-admin/v3/src/js/41c-vantar.js` | Cursor |
| 1.6 | Radering med säkerhetskopia först och provad återläsning, med angiven plats och sparperiod för kopian (Claudes förslag: 30 dagar). Inte personuppgifter, inte hela projekt eller repon. Mekanismen byggs i en egen PR. Tills den är mergad är radering av data BK-C | en ny migration med återställning och prov | Claude |

Mål: Tobias får högst 3 frågor per vecka, alla om pengar, konton eller riktning.

## Fas 2: projektmotorn (3–5 dagar, kärnan)
En enda slinga som äger varje projekts nästa steg.
- **`zeus_projekt_nasta_steg(projekt)`** svarar med: steg i kedjan (1–11), nästa åtgärd, vem som agerar (Zeus eller ägaren) och hinder. Den bygger på `zeus_projektens_lage` (313/354), `zeus_nasta_plan_hinder` (332) och `zeus_halsa` (341).
- **`zeus_projektmotor_svep`** körs var 10:e minut från stoppvakten (270). För varje aktivt projekt:
  - Är nästa åtgärd Zeus egen görs den direkt, och beslutet loggas i `zeus_sjalvandring` så att det går att ångra.
  - Är den ägarens läggs en enda fråga i dygnets beslutspaket, och Zeus fortsätter med nästa projekt.
  - Fastnar något startar Zeus en egen utredning med starkaste modellen. Först efter två misslyckade försök blir det ett ärende hos en assistent.
- **I motorn ingår:**
  - 363: byggplan, omplanering och utredning går till Opus, med tak 15 kr per dygn.
  - 364: platserna hålls fulla, omförsök sker med en annan modellfamilj, och uppdrag som legat i kö över 30 minuter blir ärende.
  - Framförhållning (nästa lediga migrationsnummer när den byggs; planen skrev först 365, som sedan 2026-11-26 är rökprovets inlämning med PR och SHA, ärende #1096): motorn prövar de tre kommande stegens förutsättningar (baslinje, repo, mandat, nycklar, budget) och frågar Tobias i förväg med datum för när projektet annars stannar.
- **Regler som ändras i samma fas:**
  - `bygge.planera_auto` är redan på. Det som ändras är godkännandet: ägaren godkänner bara projektets första plan och ändrad budget. Övriga planversioner granskas av en modell från en annan familj.
  - En order utan granskare får en automatiskt. En stoppad order hoppas över eller planeras om, och fryser inte resten av planen.

## Fas 3: laga de brutna länkarna (parallellt med fas 2)
| Länk | Åtgärd | Vem |
|---|---|---|
| Merge → publicering | Molnets leveranssteg anropar `publicera` efter merge till main och sätter `zeus_projektbyggen.url` och status klar (#1035 görs färdig) | Codex |
| Automerge i importerade repon | `cloud/projektpr.py:465` följer det nya mandatet. Kräver grön CI i projektrepot | Codex |
| Besök | Mallen skickar besök till `besok` (#1030), och motorn kontrollerar att besök registreras | Cursor |
| Erbjudande | Motorn skapar erbjudandeuppdrag när adress och intäktsväg finns. Stripe i skarpt läge är Tobias beslut | Claude |
| Support | Kontaktformulär → tabell → ärende → utkast till svar (#1077/#1080 är början) | Cursor, Claude |
| Mätning → nästa mål | Veckans besök och intäkter skrivs till `zeus_byggplan_planeringsmal` | Claude |
| Parkerade PR:er på kedjan | 359 (#1043), #1056, #1034, #1036 mergas | respektive part |

## Fas 4: piloterna Elpriskollen och Polymorphic
- **Elpriskollen:** Zeus tar den från godkänd idé till publicerad sida med registrerade besök. Mål: inom 7 dagar efter att motorn är i drift, inom 300 kr.
- **Polymorphic:** baslinje (kräver Tobias svar på rapporten), plan av Opus, byggordrar med automerge, publicerad testsida.
- Varje stopp blir en rättning i Zeus med orsak, aldrig handarbete i projektet.

## Roller (låsta till 15/12)
- **Claude:** projektmotorn, databasen, drift och merge, mandat och arbetssätt.
- **Codex:** `cloud/` (publicering, automerge, granskare).
- **Cursor:** Växeln, Kommandobryggan (beslutspaketet, projektsidorna #1091, kortet för självständighet) och projektmallen.
- Varje part får sina uppdrag ur den här planen, och jag går igenom alla öppna PR:er vid varje kontroll.

## Stoppregel
Inga nya plattformsfunktioner utanför den här planen förrän Elpriskollen har registrerade besök.

## Det Tobias behöver göra
1. Merga mandat-PR:en (1.1) när den är granskad.
2. Svara på baslinjerapporten för Polymorphic i Kommandobryggan.
3. Säga "publicera Växeln" när #1076 och #1084 är mergade.
4. Senare: Stripe i skarpt läge när en pilot når erbjudandet.

## Verifiering (läses med SELECT och står först i veckorapporten)
| Mått | I dag | Mål |
|---|---|---|
| Kedjesteg, Elpriskollen | 3 (plan föll) | 8 (besök) |
| Kedjesteg, Polymorphic | 3 (ingen baslinje) | 7 (publicerad testsida) |
| Byggordrar klara | 0 av 31 | minst 1 per dygn |
| Rökprovet | når PR, sedan sluttid | merge och publicering varje natt |
| Uppdrag per dygn och andel fel | 17 och 33 % | över 50 och under 15 % |
| Procedurfrågor till Tobias | cirka 55 per vecka | högst 3 per vecka |
| Andel commits som rör projekt och marknad | 13 % | över 50 % |
| Zeus modellkostnad under piloten | – | under 2 500 kr per månad (egen gräns, se öppna punkter) |

Varje migration går som förut: prov i PG16, fristående granskning, grön CI, driftflödet och avläsning med DO och raise.

## Öppna punkter
- **Taket för Zeus modellkostnad under piloten.** Tobias valde "2 500 kr per månad (Rekommenderas)". Det är en egen gräns för Zeus modellkostnad under piloten. Den ersätter inte det gemensamma månadstaket `budget.manadstak_totalt_sek`, som är 5 000 kr i drift. Gränsen finns inte i databasen i dag. Gränsen införs i 363 eller i en egen liten migration som varnar när 80 % av gränsen är förbrukad. Ändringen av budgettak är Tobias beslut enligt `docs/zeus/AUTONOMI.md`. Ingen inställning ändras av den här planen.

## Underlag
Tobias, ordagrant: "läs igenom chatten och problematiken med zeus, läs igenom github och uppdragsfilerna och du förstår att det skaver. Skapa en plan som gör att zeus klarar av att driva ända till ända uppdrag".

Tobias svar i frågeformuläret, ordagrant:
- Mandat: "Allt som går att ångra inklusive radering av data och första publicering"
- Pilotprojekt: "jag tycker elpriskollen och polymorphic"
- Kostnadstak: "2 500 kr per månad (Rekommenderas)"

Mätt i drift 25/11:
- Ingen av 31 byggordrar har blivit klar (11 stoppade, 11 underkända, 8 godkända som inte rör sig, 1 planerad).
- Rökprovet når steget PR tre nätter i rad och slutar sedan på sluttid. Kedjan bryts alltså mellan PR och merge.
- Vanligaste felet de senaste 7 dygnen är "ingen_modell" (14 gånger): Växeln hittar ingen modell att anropa.
- 17 uppdrag per dygn, och en tredjedel faller.
