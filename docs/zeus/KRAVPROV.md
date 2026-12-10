# Kravprov: kvaliteten mäts mot ägarens krav, inte byggarens egna tester

Tobias 2026-12-08 17:48, på frågan "Vilka förbättringar ska jag bygga?": "Förslag 1–3". Underlaget står i projekttråden "Stärka Zeus för komplexa produkter".

## Varför (avläst 2026-12-08, main 411e5b4 och G0)

- Produktordrar mergas när CI är grön. Granskningen från en annan familj är bara ett råd (ägarbeslut 2026-11-28, `granskning_rad` i `cloud/projektpr.py`). Under de senaste 15 dagarna har ingen granskning av en produktorder sparats i `zeus_granskningar`.
- Testerna som gör CI grön skriver byggaren själv, i samma diff som koden.
- Av de 5 stoppade ordrarna i Vatten, Elpriskollen och Pant beror 4 på planen: två har ett klart-när som byggaren inte kan uppfylla (en exakt commit-SHA, text som inte går att ta fram) och två planer ersattes. Den femte stoppades av granskningsinfrastrukturen.
- 400 provar redan den publicerade sidan efter varje merge: text, tal, formulär och API-svar. Det saknas prov av flöden, alltså att en användare kan göra något på sidan och får rätt resultat.

## Vad som byggs

Byggordning: 436 (i drift 2026-12-08, spärren av), sedan 435 och 437.

| Nr | Migration | Vad | Klart när |
|---|---|---|---|
| 1 | 435 | **Låsta kravprov.** Kraven (mandatets acceptanskriterier; efter 433 förslagets högst 5 krav) blir körbara prov i `tests/krav/`. Molnet skriver saknade prov (`tests/krav/K<n>.krav.mjs`, utanför `npm test`) med en modell i en annan familj än orderns byggare, innan byggaren startar, i samma PR. Byggare får aldrig ändra `tests/krav/`. Proven körs med `node --test` före och efter bygget. En byggorder är klar när kraven den anger går igenom och inget krav som gått igenom tidigare har slutat gå igenom. | 435 i drift bakom spärren, och ett sandlådeprov visar att en byggare som ändrar `tests/krav/` stoppas |
| 2 | 436 | **Byggbarhetskontroll.** En order läggs bara om klart-när går att uppfylla: filerna den nämner står i orderns sökvägar, och den kräver ingen commit-SHA, extern status eller något svar från ägaren. Alla fel listas på en gång och går tillbaka till planeraren. Bara regler, ingen AI. | 436 i drift bakom spärren; självtestet visar att Vattens och Pants stoppade ordrar hade nekats |
| 3 | 437 | **Flödesprov.** 400 får en ny kravtyp, flöde (gå till, klicka, fyll i, vänta på text). Flödena härleds ur samma krav som i 435 och körs i Chrome mot projektets Vercel-adress efter varje merge. | 437 i drift bakom spärren; ett riktigt flöde går igenom och ett trasigt underkänns |

## Gränser

- Spärrar: `kravprov.aktiv`, `byggbarhet.aktiv` och `flodesprov.aktiv` är av tills leveransprovet 11/12 är klart. En order som redan är lagd påverkas inte.
- Rör inte 430 (granskningsroller), 431–433 (produktförslaget), 434 (stillestånd) eller Codex C7-kedja (392–398, 402, PR #1233/#1257/#1275/#1287/#1297). 435 läser kraven i det godkända produktförslaget (431/433); ett projekt utan godkänt förslag har inga kravprov. 435 har inga nya tabeller (RLS är C-listad): utfallet står i försökets historik.
- Varje del levereras som en egen PR med fristående granskning på exakt head, grön CI och G0-simulering. Driften sker enligt den stående drift-ja:n. En del som lägger till RLS är C-listad och behöver Tobias summabundna ja.
- Kostnad: ett skribentanrop per projekt när proven saknas (klassen skriva), uppskattningsvis 1–3 kr. 436 och 437 gör inga modellanrop.

## Före aktivering (granskningen av #1447, 2026-12-08)

- Bara 436:s regel om filer utanför delen får bli hård spärr på egen hand. Raderna om commitens SHA och om drift eller produktion avgörs av ett typat bevisfält per krav (bygg, CI eller release) när det finns; otypade äldre rader är diagnostik i hindret.
- Prov som ska finnas när fälten införs: "API-testet jämför en känd commit-SHA som fixtur" släpps; "E2E-test verifierar att startsidan kan öppnas i produktion" hör till releasefasen (437), inte bygget.
- Geminis fynd på #1447: filnamnsregexen tar `index.html` ur `index.html.bak` (gör bara kontrollen mildare); rättas samtidigt.

### 435, före `kravprov.aktiv` = true (granskningen av #1462, 2026-12-09)

- **Felaktigt låst prov:** ett prov som är fel kan stoppa en del för alltid, eftersom byggaren inte får ändra det. Före aktivering krävs en väg ut: antingen att ägaren kan underkänna ett prov (det skrivs då om av en annan familj) eller ett tak, t.ex. två stopp på samma prov, varefter ordern går till ägaren i stället för att byggas om.
- **Familjer:** listan över tillgängliga familjer hämtas i dag via granskningens routning. Kontrollera att klassen `skriva` faktiskt har minst en familj skild från byggarens i Växeln innan spärren slås på; annars stoppar varje order före bygget.
- **Kostnad:** skribentens anrop räknas inte in i orderns kostnad. Lägg till det i orderns kostnadsrad (eller visa det separat) före aktivering.
- **Beroenden:** proven körs innan byggaren installerat något, så ett prov som importerar ett paket är rött före bygget även om kravet redan är uppfyllt. Skribenten ombeds bara använda `node:`-moduler; följ upp i första riktiga körningen.
- Proven körs med `node --test-reporter=tap <fil>` (utan `--test`, som annars räknar själva filen som ett godkänt test). Grönt kräver minst ett godkänt och inget underkänt test.
- **Falsk summering:** om ett prov kör byggarens kod (import eller anrop) kan den koden skriva en egen TAP-summering och avsluta med `process.exit(0)`, och då räknas provet som grönt. I dag skyddar bara skribentens instruktion att läsa filer med `node:fs`. Före aktivering: läs summeringen från en reporterfil utanför arbetskatalogen (`--test-reporter-destination`) eller kör provet i en process som byggarens kod inte kan avsluta.

## 437: flödesprov (byggt 2026-12-09)

- **Var flödena kommer ifrån:** orderns klart-när, på samma sätt som 387:s WEBBPROV. Raden skrivs `FLÖDE: <id> | gå till /sökväg; fyll i "fält" = "värde"; klicka "text"; vänta på "text"`. Högst 5 flöden och 8 steg per flöde, och sista steget ska vara `vänta på`. En ogiltig rad gör kvittot ofullständigt ("orderns FLÖDE-rader är ogiltiga"). Planen sade att flödena skulle härledas ur 435:s krav. Det går inte utan ett modellanrop, så den som skriver ordern (planeraren) skriver flödena.
- **Databasen (437):** när `flodesprov.aktiv` är på lägger `zeus_order_provkrav_400` till flödeskraven. `zeus_projekt_innehallsprov_moln_400` sparar molnets utfall (`flode`, `flode_orsak`), och `zeus_leveranskvitto_innehall_400` gör ett flöde som inte gick igenom till en brist i kvittot. Spärren av: inga flödeskrav, inget ändras.
- **Molnet (`cloud/flodesprov.py`):** efter 400:s innehållsprov, bara när databasen gav flöden. Chrome via Playwright i en egen process med tom miljö och en hård tidsgräns runt processgruppen (60 s per flöde). Ett steg har 10 s. Ett flöde som lämnar projektets värd underkänns.
- **Före `flodesprov.aktiv` = true:** planerarens instruktion (`zeus_provkrav_styrtext_400`) nämner bara WEBBPROV. Den måste också beskriva FLÖDE-raderna, annars skrivs inga flöden. Det är en egen ändring i styrtexten.
