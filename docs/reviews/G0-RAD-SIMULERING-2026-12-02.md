# G0 · Simulering av rådets roller den 2 december 2026

## Underlag och avgränsning

Utgångsversion `01a4f349b8924dc3fb287752353730a7fdcb6f8a` i PR #1280. De tre ändrade kod- och testfilernas Git-objekt kontrollerades mot GitHubs träd före körning. De 154 befintliga berörda testen passerade.

Simuleringen använder verklig agentloop, Växelklient, rådets filpolicy och förberedelse av nästa rolls underlag. Alla modellsvar och HTTP-svar är syntetiska. Filskrivningar sker i en tillfällig katalog. Produktionsdatabas och modeller anropas aldrig. Inga pengar används för modellkörningar i provet.

## Körda scenarier

Tre roller prövas var för sig med 17 scenarier per roll.

- Komplett svar, en avklippning med lyckad rättning samt två avklippningar.
- Budgetnej, avbrott, sista tillåtna steg samt ett lägre klasstak på 1 250 tokens.
- Komplett verifieringsavslag samt verifierarsvar med avklippning, fel, verktygsstatus, vägran eller saknad status.
- Nekad filsökväg samt arbetssvar med felstatus, vägran eller saknad status.

Därutöver körs en sammanhängande expert–Domare–Styrelse-sekvens med riktiga filskrivningar. Nästa roll måste få tidigare rollens faktiska sammanfattning. Ett fjärde överlämningsprov kontrollerar att en misslyckad expert visas som saknad.

## Upptäckt fel

På utgångsversionen passerade 42 av 51 rollscenarier. Nio negativa fall misslyckades, vilket motsvarar ett fel i tre svarstyper hos tre roller. Arbetssvar med fel, vägran eller saknad slutstatus kunde fortfarande utlösa ett verktyg. Provet visade en faktisk filskrivning. Den syntetiska verifieraren kunde därefter godkänna körningen.

Orsaken var att agenten bara prövade `max_tokens` före verktygsvalet. Övriga ofullständiga svar passerade vidare.

## Rättning och omkörning

Agenten stoppar nu före verktygsval om arbetssvaret saknar en godkänd slutstatus. Inget block ur det svaret körs eller lämnas till verifieraren. Ingen automatisk ny modellkörning görs för dessa fel.

Efter rättningen passerade 55 av 55 scenarier och överlämningsprov. Provskriptets slutkod kontrollerades också. Den felaktiga basversionen ger kod 1, medan den rättade ger kod 0. De 155 berörda regressionstesten passerade. Det nya regressionstestet prövar fem ofullständiga statustyper mot både filskrivning och avslut.

Kodens SHA-256 vid provet är `4cc75d899b023d5b288d8ac0a1851d0f06ab9fece34be5889d70774676438a8b`.

## Upprepning

Kör `python scripts/prov/g0_rad_simulering.py` från repots rot. Utfallet skrivs till `g0-rad-simulation-results.json`. Kör därefter `PYTHONPATH=tests python -m unittest discover -s tests` för regressionstesten. Här användes en kopia med de sju berörda testmodulerna, så uppgiften 155 gäller det urvalet.

## Kvarvarande bevis

Modellernas verkliga sakbedömning och förmåga att producera ett komplett memo inom 4 000 tokens behöver ett separat körkvitto. Inget i de syntetiska svaren visar att rekommendationen är affärsmässigt korrekt. Detta prov omfattar rådets analyskedja. Bygge, publicering och leveranskvitto ingår i det separata G0-provet.

## Kompatibilitetsprov efter granskning

Sju befintliga avbrottsprov utanför urvalet kördes separat. Fyra använde testdata utan slutstatus även för ett komplett svar. Dessa testdata är uppdaterade med end_turn för kompletta textsvar och tool_use för kompletta verktygsval. Alla sju prov passerade efter uppdateringen. Kontrollen som underkänner genuint saknad slutstatus behålls.
