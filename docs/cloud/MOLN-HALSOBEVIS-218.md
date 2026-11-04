# Molnets driftmätning (218, #470)

**Byggd kandidat, inte installerad eller aktiverad.** Codex bygger; Claude granskar exakt sluthead. Diagnosen kontrollerades oberoende av båda. Inga nya modellprov ingår.

## Beteende

Den gamla pulsen förutsatte en PC som alltid är på. Molnet startar på begäran och släpper arbetslåsets puls efter körning. 218 skiljer det från hälsobevis:

- Vilande moln utan aktiv körning visas som konfigurerat/vilande i driftstatusen. Det är ingen påstådd verifierad stabilitet.
- Ett dygn behöver minst en verklig molnkörning. Varje begärd körning under dygnet ska starta inom 10 minuter, avslutas lyckat och ha ett versionsbundet hälsokvitto från samma GitHub-run före starten.
- Ett väntande uppdrag äldre än 10 minuter utan startbevis stoppar grinden. Misslyckade, avbrutna, ofärdiga och övertida körningar gör den också röd. Ett senare lyckat försök raderar inte dagens tidigare fel.
- Dygngränser räknas i Europe/Stockholm, även över sommartid. Ett tomt dygn är aldrig grönt.
- Hälsokvittot visar betrodd main-checkout och kontakt med kontrollplanet. Det är inte produktacceptans och godkänner inte någon leverans.

## Körning och kostnad

`scripts/moln_halsoprov.py` läser GitHubs aktuella main och jämför med det betrodda jobbets checkout. Därefter anropar det bara `zeus_moln_halsa_rapportera`. Den tar serverns klocka och binder kvittot till den redan befintliga molnbegäran, run, attempt och commit. Om samma identitet används igen återlämnas den ursprungliga tiden. Annat innehåll nekas. Ingen historik fylls i i efterhand.

Steget läggs i de tre befintliga budgeterade jobbens tidsgränser, efter deras förkontroller. Ingen ny scheduler, agent, runner eller återkommande körning skapas. Det hämtar inget verksamhetsuppdrag, kör ingen modell, förnyar inget arbetslås och ändrar ingen reservation. Transportfel återförsöks inte automatiskt och råa felmeddelanden skrivs inte ut. Redirects och andra ursprung nekas.

Nya Zeus API-modellprov: 0 kr. Chatt, CI och faktisk GitHub-fakturering: okänd. Tidsstegets overhead ingår i samma befintliga runnerjobb; ingen ny kostnadsväg eller budgethöjning införs.

## Historik och 14 dygn

Vid installation sparas de befintliga dygnen före installationsdagen i en ägaravgränsad historiktabell. Övergångsdagen ändras inte vid återinstallation. Dessa dygn läses oförändrade; ingen gammal röd dag blir grön med det nya måttet. Framtida hälsobevis får serverns verkliga mottagningstid och kan inte bakdateras genom RPC:n.

`zeus_dygn_i_rad` och kravet på 14 dygn ändras inte. Självtester, Växeln, budget och felkö måste fortfarande vara gröna. Ett tomt eller okänt dygn uppfyller inte stabilitetskravet. Det behövs alltså fortfarande verkliga stabila utfall över tid.

## Rättigheter

Alla nya tabeller har RLS och ägarens läspolicy. API-roller får inte skriva direkt; endast den service-role-låsta kvittofunktionen skriver tidsbeviset. Nya refererande nycklar är indexerade. Täckningsfunktionen körs med anroparens rättigheter och omfattas av samma RLS. Inga hemligheter lagras i kvittot eller exponeras i sidan.

Den befintliga driftstatusens JSON-format och rättigheter är oförändrade. Sentinelvärdet 1970 slutar ge nya pulsrader, men gamla rader tas inte bort.

## Prov och införande

- Nätverksfria Pythonprov: kontext, versionsbyte, saknade nycklar, kvittobindning, inga omförsök, maskerade fel och redirectskydd.
- `zeus_selftest_molnhalsa_218`: rollgränser, idempotens, ändrad commit, vilande, verklig körning/startfel/misslyckande över Stockholmsdygn och DST, sentinel och historik.
- `tests/db/moln_halsa_acl_218.sql`: verkliga authenticated-, service_role- och anon-roller. Hela fixturen rullas tillbaka.
- Full CI och oberoende granskning krävs på exakt sluthead. Lokala Pythonprov ersätter inte PostgreSQL-proven eller en Supabase-torrkörning.

Ordning: granskad merge → Tobias ja till installation av **218** → återställd torrkörning och självtest → exakt `apply_migration` med driftmarkör → hash, ACL, självtest och advisors → driftkvitto med STATUS/KARTA. Därefter separat ägaraktivering av GitHub-variabeln `ZEUS_HEALTHCHECK_ENABLED=true`. Den är av som standard; inget arbetsflöde eller självbygge startas genom installationen.

Vid fel: inaktivera hälsosteget och behåll saknade hälsobevis som rött/okänt. Fabricera inte kvitton, ändra inte historik och återställ inte en lease-puls för att få en grön vy. En databasåterställning behöver en separat granskad framåtriktad migration.
