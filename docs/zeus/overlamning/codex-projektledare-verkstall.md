# Projektledaren följer upp sitt nästa steg

Tobias har beställt att Zeus styr projekten från krav till verifierad leverans och själv hanterar tekniska hinder. PR #1214 bygger den del av C7 som verkställer nästa interna handling i ett anslutet projekt. Varje projekt har ett sparat nästa steg och en egen tid för uppföljning. [Uppdrag #1139](https://github.com/Carneteg/Project-Zeus/issues/1139) · [PR #1214](https://github.com/Carneteg/Project-Zeus/pull/1214)

## Så fungerar piloten

Projektledarens uppdrag går genom den vanliga workern. Växeln känner igen ett projektledaruppdrag från den registrerade väckningen för samma uppdrag och projekt. Modellen får lämna ett beslutsförslag med belägg. Databasen kontrollerar underlaget, aktuell plan, mandat och budget innan den använder ordinarie kö för att beställa nästa byggorder, ge en specialist ett tekniskt ärende eller sätta en uppföljningstid. En obesvarad affärsfråga pausar det berörda projektet. Ett annat anslutet projekt kan gå vidare medan frågan väntar.

Elpriskollens avläsning den 1 december 2026 visade en avslutad plan v3, tre färdiga orderkvitton och fem beslutade kriterier i projektets godkända mandat enligt migration 118. Projektbygget saknade en slutleverans bunden till ett verifierat uppdrag. Slutprovet behöver kontrollera de fem kriterierna på den gemensamma produktionsversionen. Kvittona för de tre delarna avser successiva revisioner.

Vid samma avläsning fanns sex aktiva rader på projekttavlan, inklusive Zeus och rökprovets sandlåda. Tre hade en godkänd eller avslutad plan. Tre produktprojekt med mandat hade ännu ingen byggplan. De projekten hör till idéintaget och baslinjens omförsök innan C7 kan beställa en byggorder. Ingen av de sex hade en separat produktkravsversion enligt 140 eller ett projektbygge med verifierad slutbindning. Av samtliga 42 byggordrar var 14 godkända på första försöket enligt det befintliga måttet. [Idéintag och baslinje](https://github.com/Carneteg/Project-Zeus/pull/1187)

## Uppföljning och återställning

Kör följande läsning med befintlig läsbehörighet för att se vad Zeus väntar på och när det tar nästa steg.

```sql
select project_id, lage, orsak, plan_id, kravversion, task_id,
       order_id, arende_id, agarbeslut_id, nasta_at
from public.zeus_projektledare_arbete_390
order by nasta_at, project_id;
```

Pilotens ordinarie ingångar är `zeus_projektledare_start_390(project_id)` och `zeus_projektledare_stopp_390(project_id)`. Efter installation krävs separat aktivering per projekt genom driftrollen. Vid återställning arkiveras pilotens arbetsläge i projekthändelserna. Redan lagda byggordrar, beslut, ärenden och produktkvitton ligger kvar i sina ordinarie köer.

## Vad som återstår för en självständig slutleverans

När sista ordern har kvitto beställer piloten ett verifieringsärende hos Codex och följer upp det. Molnbyggaren kan i dag styrka en order i taget. Den äldre projektworkern kan utfärda ett projektbevis i 143 efter sin egen verifierade push. För att automatiskt slutprova en produkt som redan har publicerats behövs en läsande verifierare som hämtar rätt repo på exakt commit, binder produktionsadressen till samma driftsättning före och efter provet och sparar ett körresultat per beslutat kriterium. Den första delen byggs i det separata läsverktyget för produktionsadressen. Verifieraren behöver sedan en betrodd provkörare och en egen väg att attestera en observerad release. Ett öppet eller avslutat specialistärende räcker aldrig som slutbevis. [Produktionsobservation #1215](https://github.com/Carneteg/Project-Zeus/pull/1215) · [Befintlig intern verifiering](../../../supabase/migrations/275_intern_verifiering.sql) · [Projektets slutkontroll](../../../supabase/migrations/143_projekt_tillagg.sql)

Vid parallella byggordrar kan två order ha läst samma bascommit. I det läget behövs även verifierad historik från repot och driftsättningen för att belägga att slutversionen innehåller båda ändringarna. Piloten håller verifieringsärendet öppet.

En bunden granskning kan i dag bära högst 30 kriterier. Om ett större projekt behöver fler, krävs stöd för flera resultat som hör till samma fastlåsta projektversion innan Zeus kan kvittera hela leveransen.

## Acceptans

Det automatiska tvåprojektprovet körs i PostgreSQL 16 via `tests/db/projektledare_verkstall_390.sh` i databasdel `slut-3`. En genomförd produktleverans kräver också verklig modellkörning, styrkt releaseversion, prövade produktkrav och verifierad slutleverans. Före pilot i drift gäller C6 och strikt G0 enligt den beslutade byggordningen. [Byggordning](../BYGGPLAN.json) · [G0](https://github.com/Carneteg/Project-Zeus/pull/1187)

Tvåprojektprovet med 390, inklusive återställning och ominstallation, passerade i nätverksisolerad PostgreSQL 16 även med 385, 386, 388 och 389 installerade. 386:s beteendeprov sparade baslinjerapporten när citatet ur `ide/efterfragan` var ordagrant. Ett påhittat citat gav två omförsök och därefter ett teknikärende. Provets modellsvar var fixturer. [386](https://github.com/Carneteg/Project-Zeus/pull/1211) · [388](https://github.com/Carneteg/Project-Zeus/pull/1213)

Separat grön CI för 383 och 390 missade att 390-fixturen skrev om planens läskvitto efter att planen sparats. Det gemensamma PostgreSQL-provet gav stopp vid 383:s spärr för källbindningen. Fixturen sparar nu läskvittot på planeringsuppdraget före planförslaget, så att 250 binder kvittot vid insättning och 383 låser den lästa revisionen. [383](https://github.com/Carneteg/Project-Zeus/pull/1187)

## Granskning av det interna förslaget den 8 december

Två ordinarie projektledaruppdrag för Pant avslutades med `finish_task`. Ett av förslagen saknade det begärda JSON-blocket. Det andra passerade en skrivfri prövning med 377:s ordinarie kontroll på händelsens tid. Båda verifierarutlåtandena efterfrågade en redan sparad eller verkställd åtgärd. Projektledaren fick därför inget nytt beslut. [Samordning och körningar](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7500592576)

På den här grenen binder arbetaren projektledarens huvud till projektet och uppdragets väckningshändelse i Zeus arbetsyta. När modellen anropar `finish_task` får slutverifieraren uppgiftens och projektets ID samt besked om att arbetaren har mottagit förslaget för granskning. Verifieraren prövar förslagets innehåll och belägg mot uppdraget. Förslaget måste innehålla det JSON-objekt som 377 läser och dess obligatoriska fält. Databasen prövar sedan beslut, mandat och verkställighet genom ordinarie väg. [377:s beslutsprövning](../../../supabase/migrations/377_projektledare.sql) · [425:s verkställighet](../../../supabase/migrations/425_projektledare_agerar.sql)

De lokala arbetarproven använder syntetiska svar och prövar en textreplik följd av ett faktiskt verktygsanrop, ett godkännande och ett underkännande av samma fullständiga förslag samt ofullständiga förslag. Före införande återstår oberoende granskning och ordinarie CI på slutrevisionen. Pilotens återhämtning mäts efter införande genom ett nytt ordinarie uppdrag, databasens beslut och den verkställda åtgärden.

### Integrering med main och återkoppling om kostnad

På den separata fortsättningen för #1421 har main `1ef5cc9decd123fa6cdf1e1cc98a8dc7a4101209` integrerats med den tidigare granskade arbetarrättningen. Den inkluderar 383-rättningen från #1420 och bevarar #1422 och #1425. Vid `finish_task` får projektledaren återkoppling om `kostnad_sek` saknas, inte är ett JSON-tal eller är negativt. Ingen kostnad fylls i av arbetaren; 377 prövar fortsatt aktuell budget och mandat. Ett faktiskt Vattenuppdrag gav `null` och avvisades i den oberoende verifieringen; detta kompletterande formatprov visar inte att det uppdraget skulle ha lyckats. [Vattenutfall](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7507161388) · [Tidigare granskad kostnadsrättning](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7507223337)

På integrationskandidaten passerade 374 lokala unittest med ett hoppat prov och 18 riktade kritisk-budgetprov. Innan ändringen kan införas behövs fristående granskning samt ordinarie Kontrakt och G0 på den publicerade slutrevisionen. Ett godkänt prov här är inte ett driftkvitto eller en produktleverans. Granskares svar och utfallet på den faktiska revisionen rapporteras på #1421.

Den efterföljande basintegreringen tog in main `40266a03577010bddcda0ce9f4f345c77ac8f0b9` med 439:s kritiska omförsök utan ändringar i 439. Den tidigare testade kostnadskontrollen och den ordinarie dynamiska budgetprövningen bevarades. [Historisk kedjeavläsning](https://github.com/Carneteg/Project-Zeus/pull/1421#issuecomment-7532040028).

### Integrering 14 december

Codex integrerar main `766f6d63b5e976a5ba43e4a8e48b6f24e7097bc9` med en vanlig merge; ingen äldre historik skrivs om. Taket om tre databaskörningar är upphävt i aktuell main medan repot är publikt (`scripts/ci_databas_behovs.py`, `TAK = None`); inget nytt etikettbeslut behövs. Tidigare röda aggregat för utebliven kedja är inte bevis på SQL-fel. Nya tester och fristående granskning krävs på exakt integrationsversion. Claude äger merge/drift. Andel byggorder godkända på första försöket: okänd, ingen ny driftavläsning gjord.
