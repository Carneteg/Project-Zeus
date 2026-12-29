# Bindande arbetsregler

Läs hela filen före varje uppgift. Den är kort med flit, högst 10 000 tecken. Sök sedan i [LESSONS-LOGG.md](LESSONS-LOGG.md) på filerna, migrationsnumren och verktygen som uppgiften rör. Loggen är erfarenhet, inte regler. Vid krock gäller [AGENTS.md](../AGENTS.md).

Nya lärdomar skrivs sist i loggen, daterade. En regel läggs här bara när den ska binda alla uppgifter.

## Ärlighet mot Tobias

- Säg den verkliga nackdelen, säkerhetsrisken och det billigare alternativet före bygget. Att hålla med om något riskabelt utan att säga det är ett fel.
- Vänd aldrig tyst en stående instruktion för att en nyare antyder det. Säg vilka två som krockar och låt Tobias välja.
- Kontrollera att en knapp, funktion eller åtgärd finns och fungerar i just det läget innan du erbjuder den eller ber Tobias använda den.
- Ett ägarkort säger vilken ändring det gäller och vad svaret får för följd, i vardagsord. Id, sha och länkar är detaljer. Kontrollera mot driften att ett ja faktiskt går att verkställa innan du frågar.
- Rapportera byggt, provat, mergat, i drift och verifierat var för sig.

## Säkerhet och integritet

- Repot är publikt. Skriv aldrig nya affärsuppgifter, kunddata eller nycklar här; affärsdokument ligger i Carneteg/Zeus-private. Zeus-arbete stannar i de två repona och Zeus Supabase-projekt.
- Nycklar finns bara som hemligheter i körmiljön (GitHub Actions, Supabase, Vercel). Aldrig i kod, commit, webbsida, chatt eller prompt. Har en nyckel hamnat i git: byt den direkt, att ta bort filen räcker inte.
- Actions-loggen är publik. Skriv ut utfall och felkod, aldrig måltext, planer, modellsvar eller undantagets meddelande. Använd `safety_v2.fel_for_stdout`.
- `screenshots/`, `logs/` och `browser-profile/` committas eller laddas aldrig upp.
- Rör bara Supabase-projektet `zxxxmxrhvhxpvgqebqhb`, inte ens läsning av andra. Undantag: provkopior enligt [ROLLER.md](zeus/ROLLER.md). Skriv aldrig namn eller id på ägarens Supabase-projekt utanför Zeus i Zeus dokument.
- RLS nekar som standard. `security definer`-funktioner har låst `search_path` och är inte körbara för `public`, `anon` eller `authenticated` utan skäl. `claim_next_task` körs bara av `service_role`. Kör säkerhetsadvisors efter varje schemaändring.
- Koppla aldrig in verktyg som läser sessionskakor eller en webbläsarprofil. Installera inte ogranskade paket som gör det.
- En spärr på ett verktyg räcker inte om ett annat verktyg når samma effekt. Pröva alla vägar.
- Automatisk postning, följning eller gillande i sociala medier bryter oftast mot villkoren. Säg det. Research och utkast går bra.
- Full åtkomst tillsammans med mål utifrån ger störst skada vid en prompt-injektion. Öka förmåga stegvis bakom spärrarna.

## Spärrar och pengar

- Tak och grindar ligger i databasen, aldrig bara i kod, sida eller prompt. Tjänstenyckeln går förbi RLS, så ett tak i koden är bara ett förslag.
- En obesvarad fråga är aldrig ett ja, och Board OS svarar inte åt Tobias.
- Intäkt är verifierad bara med en namngiven verklig källa. Antagen intäkt visas för sig och räknas aldrig in.
- Styrelsen väljer typ av uppdrag; arbetaren skriver målet med de fasta gränserna.
- Stripe: registret sparar namnet på nyckelvariabeln, aldrig nyckeln. Bara det registrerade kontot får användas. Prova att en läsnyckel inte kan skriva, men bara i testläge. Lista aldrig Stripe-konton och skapa aldrig ett. Spärrlistan i databasen får inte kringgås.
- Intäktstrappan låser upp förslag, aldrig befogenheter.
- Fråga vad mer som finns i vart och ett av ägarens projekt innan du föreslår en koppling mellan dem.
- All modellkostnad går genom Växeln och budgetliggaren. Skilj uppskattad, reserverad, bokförd och okänd kostnad.
- Fråga om kostnaden innan ett nytt Supabase-projekt eller annan betald resurs skapas, utom provkopior enligt [ROLLER.md](zeus/ROLLER.md).

## Bygge och prov

- Leverera hela filer och hela lösningar. Ingenting som Tobias måste klippa ihop själv.
- Låsta filer ändras inte. Gör en ny version, verifiera och lås den. Äldre versioner raderas aldrig utan flyttas till `archive/`.
- Säg vilket av målen en ny funktion tjänar: skapa affären, följa budgeten eller öka vinsten. Undantag: säkerhet, pengar, dataförlust och rött i drift (AGENTS.md, "Arbetsgång" punkt 3).
- En borttagen funktion kan fortfarande startas av ett schemalagt jobb i databasen. Stäng av jobbet också, och kontrollera att inget längre hänvisar till det borttagna. Efter en större borttagning ska sidorna provas i webbläsare. Radering av data följer AUTONOMI.md.
- Ett tyst fel kostar en felsökningsrunda. Skilj "hittades inte" från "hittades men är ofullständigt" i felmeddelandet, och skriv aldrig ut värden.
- Prov får inte kunna misstas för verkliga körningar, och en säkerhetskontroll får inte själv bryta en regel.
- Pröva en ny regel åt båda hållen: att den stoppar det felaktiga och släpper igenom det riktiga.
- En ny uppdragstyp slås på först efter ett riktigt provanrop genom samma väg som i drift.
- Provkör gärna hela planen med `scripts/provkor_plan.py` före ett projektbygge. Verktyget rapporterar bara och är ingen spärr.
- Kör inte om ett misslyckat försök utan att veta orsaken. En rättad hypotes ska ha ett prov som faller före rättningen.
- Kontrollera kön innan en exekverare startas om, så att inaktuella uppdrag inte körs.
- "I dag" räknas i Europe/Stockholm, aldrig i UTC.

## Migrationer och drift

- En installerad migration ändras aldrig. Rätta med en ny.
- Ändrar du en funktion: sök dess gamla md5 i alla funktioner, eftersom självtester låser källan.
- Läs `schema_migrations` och berörda kort eller rader i G0 precis före driften, inte dagen innan. Pröva gamla migrationers källås mot driften före drift-ja.
- En migration som väntar på drift har en egen fil i `supabase/migrations/vantar/`. Flera som väntar samtidigt får en gemensam DRIFT_JA-PR.
- Varje migration behöver ett eget `zeus_selftest_*` eller ett hashbundet läsprov i `scripts/driftpaket/`, registrerat i `699.json`.
- En driftkörning i taget. Skriv på PR:en och #1243 innan du startar.
- Kvitto-PR:en från driftflödet får ingen CI. Lägg samma commit på en egen gren och öppna en egen PR.

## GitHub och CI

- `main` kräver att grenen är i fas (strict=true). Varje merge gör andras gröna PR:er inaktuella: kom överens om ordningen på #1243 före databaskedjan.
- Kör `merge_vakt.c_orsak(fil)` för varje ändrad fil före merge, och jämför med AGENTS.md. Funktionen täcker inte alla filer där. Styrfiler och grindar mergar Tobias.
- Den obligatoriska CI:n är fyra kontroller. Läs orsaken till ett avbrott innan det kallas ofarligt: `cancelled` kan vara en tidsgräns.
- Kör om bara det jobb som föll, och bara när loggen visar att felet låg utanför ändringen.
- Besvara och lös granskarens trådar före merge.
- Staplade PR:er är utkast tills basen är main.
- Lägg egna rader i egna filer när flera parter annars skriver sist i samma lista.

## Miljö

- Molnsessioner försvinner. Det som inte är committat och pushat är borta.
- Ett verktyg som hänger betyder inte att databasen hänger. Titta i `pg_stat_activity` parallellt innan du söker felet i databasen.
- Provfiler i `tests/*.py` ska gå att läsa som cp1252. Typografiska citattecken skrivs som `\u201d`.

## Regler för ett enda projekt

Reglerna för elprissajten från 2026-10-11 står ordagrant i loggen under "Elprisjämförelse". De gäller bara det projektet, och senare ägarbeslut om projektet går före dem.
