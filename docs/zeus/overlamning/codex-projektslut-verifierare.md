# Projektslutets verifieringsarbetare

Arbetaren kopplar ett befintligt verifieringsärende från projektledaren i 390 till Elpriskollens fem produktprov i #1218. Databasen återläser den aktiva piloten, senaste beslutade plan, formella krav eller äldre mandat enligt 118, projektets repo och kvitton från 376. Vid avvikelse binds inget nytt prov till ärendet.

## Kö och förutsättningar

Kör kommandot på verifieringsvärden för ett projekt där ordinarie projektledare redan öppnat ett verifieringsärende. Använd befintlig tjänstkonfiguration för Supabase, lästoken för Vercel och en ren checkout av registrerat projektrepo på kvittokedjans slutliga SHA. Värden behöver produktprovets Node-, Docker- och Chromium-miljö inklusive fungerande processandbox. Databasen läser team-ID från projektets låsta infrastrukturrad och binder det till samma anspråk. En valfri parameter på kommandoraden kontrollerar att förväntat team överensstämmer. Observeraren kontrollerar att det faktiska teamet, projekt-ID, repo-ID, produktionsalias och revision stämmer. Arbetaren startar ingen pilot eller schemaläggning.

```sh
python3 scripts/projektslut_verifierare.py \
  --projekt 34892b56-244f-4bb0-b2f0-b39827af8644 \
  --checkout /srv/zeus/checkouts/elpriskollen
```

Om standardprofilen saknar sidans selektorer, ange en betrodd DOM-profil med `--profile`. Produktprovet kontrollerar att profilens Git-revision stämmer med releaseobservationen.

Varje anrop tar högst ett ärende. Databasen lämnar en lease på tio minuter, knuten till exakt ärendesignatur och fryst underlag. Under pågående prov ber arbetaren om en förlängning var 45:e sekund. När processen avslutas kan en annan värd fortsätta efter utgången lease. En förlorad lease avbryter den lokala processgruppen och arbetaren städar upp provets Docker-behållare. Om svaret på sista sparandet försvinner kan samma rapport och lease skickas igen utan dubbla omtag. Gammal lease, ändrade krav, annan release och paus kan aldrig skapa ett nytt godkänt resultat.

## Vad ett utfall betyder

En lyckad före- och efteravläsning omger själva provet och binder alias, deployment-ID, team/projekt och repo till samma SHA. Den tokenfria fasen kör den existerande prövningen. Ett tillhörande rapportutfall återför fem ordnade kriterier med status och observation. SQL kontrollerar återigen underlagets identitet, tidsfönster, publiceringsrevision och utfallsregler vid sparandet. Tillfälligt tekniskt hinder ger ett skäl och en ny tid, med fem minuter per försök och högst en timmes väntetid.

Verifierat produktfel och uteblivet mottagarkvitto ger ett separat tekniskt ärende hos Codex i den befintliga ärendekön. Upprepade lika tekniska hinder får också en sådan ägare. Ett specialistärende länkar tillbaka till föräldern och innehåller den förväntade releasen, konkreta kriterier och nästa åtgärd. Produktfel behöver en korrigerad release. Ett mottagarkvitto behöver en faktiskt mottagen rad på det kanoniska aliaset enligt instruktionen i produktprovet. Att fullfölja den uppgiften är specialistens separata steg. Den avlyssnade beaconen, de isolerade testdata och en stängd uppgift uppfyller aldrig själva K4. Det godkända slutbeviset måste fortfarande passera den registrerade 143- och 390-vägen.

## Isolerat prov och återställning

Ordinarie `Kontrakt` kör `tests/db/projektslut_verifierare_392.sh` i PostgreSQL 16, del `slut-3`. Provet tar en kopia av en kastbar `zeus_selftest*`-databas. Det kör riktiga 390 och 392, använder två separata tjänstesessioner, tappar ett transportsvar efter commit och kontrollerar kvarvarande arbete efter rollback. Release- och produkttrafik är fixturer. Migration 390 och provfixturen läses från samma arbetskopia. Synken efter #1187 bevarar 383, 392, huvudgrenens driftkvitton och 391:s G0-prov.

Efter #1292 och #1294 är grenen samkörd med huvudgrenen på `bf4972e5`. Slutproven för 399 och 400 körs i `slut-1`, medan 392 körs i `slut-3`. I samma lokala PostgreSQL 16-databas gav 392:s självtest 2/2, 399:s 5/5 och 400:s 5/5. Verifieraren läste det numeriska krav-id:t från 140 via 390 och rapporterade fyra godkända prov och ett saknat mottagarkvitto för K4.

Efter G0-stapeln (#1236) är grenen synkad med `main` på `aa17722895d87d4d4c2642dfad00d1328f99ba5a`. Körschemat innehåller även huvudgrenens 401 i `slut-2`. Migration 392, dess återställning och dess prov har samma innehåll som på den granskade revisionen `dc2b3e77359a9d8873223a0189efefaa48756c6c`. Den nya revisionen följs upp med fristående granskning och ordinarie CI på #1222.

Den 3 december synkades #1222 med `main` på `bca0fa4a110786331c46f50043fd66645ccc708a` efter driftsättningen av 399, 400 och 401. `STATUS.json` bevarar huvudgrenens tre driftkvitton och anger fortfarande 392 som ej i drift. SQL, återställning och prov för 392 kommer från `60c8a5913cbd30bf30911bb130b0e450b4667212`. Nästa steg är fristående granskning och ordinarie CI för den synkade revisionen.

Efter #1307 och #1305 ingår `abecfc3f348c4784196914d13ff47dd70c8abea4`. Migrationsregistret behåller huvudgrenens driftuppgifter för 399–401 och 403. 392 och 403 ligger båda i `slut-3`, med varsin ordinarie provkörare och återställning.

```sh
python3 -m unittest cloud.test_projektslut_verifierare cloud.test_projektslut_prov
sh tests/db/projektslut_verifierare_392.sh zeus_selftest
```

Återställ `supabase/rollback/392_projektslut_verifierare.sql` i en transaktion när arbetaren är stoppad. Den arkiverar arbetsstatus utan lease-token och bevarar redan öppnade verifierings- och specialistärenden samt sparade händelser.

Paketet är C-listat och ej installerat i drift. Prov mot den registrerade Elpriskollen-releasen och dess mottagarkvitto är separata från databastestet.

Den 4 december integrerades huvudgrenen `472c44b34e36056ffbd3a6beabc08ca7d37eac06`. STATUS bevarar samtliga driftmetadata för 399–404 och lägger bara tillbaka 392 som ej i drift. Slutprovens fördelning behåller huvudgrenens 358:2, 363:1 och 404:4 samt lägger till 392:3. 392:s SQL, återställning, prov och arbetare är oförändrade från `8e8cd1a177df7c00c672bd244a4d068179915273`. Fristående granskning och ordinarie CI följs på den nya exakta revisionen före merge. Ingen drift eller aktivering ingår.
