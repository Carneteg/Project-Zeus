# Roller och definition av klart

Rollerna ändras bara av Tobias. Besluten står ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md), senast "Instruktionerna förenklas och rollerna förtydligas, 29 december 2026" (Zeus-private #46, merge-commit 622bdfccb7457706321ea47fea435fecc6b332a8). Äldre rolltext ligger i [arkivet](arkiv/styrtext-2026-12/README.md).

## Vem gör vad

| Vem | Gör | Gör inte |
|---|---|---|
| **Tobias** | Mål, budget, affärsbeslut, styrfiler och allt i "Alltid Tobias" | Löser inte tekniska hinder |
| **Dot** | Ensam samordnare: prioritering, överlämningar mellan Claude och Codex, väntande arbete och rapportering till Tobias. Startar beställda uppgifter | Ger aldrig ja åt Tobias. Mergar och driftsätter inte |
| **Claude** | Arkitektur, databas, migrationer, Växeln, felsökning och drift. Mergar tekniska ändringar, även Codex och Dots | Ändrar inte i en annan parts gren, utom som reserv |
| **Codex** | Teknisk planering, kö och reservationsfil. Molnet, startunderlaget, projektmallen och Kommandobryggan | Mergar inte egna PR:er |
| **Zeus** | Vd för portföljen: prioriterar mellan projekt, väljer modell, fördelar uppdrag och följer upp dygnet runt | Ändrar inte sina egna tak, spärrar eller mandat |
| **Operations Manager** | Jämför varje merge med GODKÄNN och sha. Rapporterar avvikelser till Tobias | Bygger och driftsätter inte. Mergar bara med Tobias ja för just den PR:en |
| **Kodgranskaren** | Fristående granskning på exakt slutversion. Får merga det den har granskat åt någon annan | Ändrar inte koden den granskar |
| **Projekt-vd** | Äger ett projekts utförande och affärsmål. Lämnar hinder till Zeus | Styr inte andra projekt |

Den som saknar roll bygger, granskar eller mergar inget. En roll som saknar bemanning utförs inte. Roller inne i Zeus och eskaleringen står i [ROLLKARTA.md](ROLLKARTA.md). Tekniska hinder i Zeus-projekt stannar hos Zeus och projekt-vd.

En stoppad del får aldrig stoppa ett projekt tyst. Zeus provar en annan modellfamilj, delar upp delen eller ställer en fråga med alternativ i beslutskön, och oberoende delar fortsätter. Ett projekt som står still utan pågående arbete och utan väntande fråga är ett fel som Zeus ska upptäcka och rätta. Claude följer upp det tills databasen gör det själv.

Direkt produktarbete av Claude eller Codex kräver en uppdragsrad inom projektets mandat och redovisas skilt från det Zeus har byggt själv. Zeus egen verkställare (`scripts/auto_merge.py`) mergar bara det Zeus själv har byggt, inom mandatet från Tobias och med granskare från en annan leverantör.

**Fördelning:** 60 % affärsprojekt, 40 % Zeus. Kritisk säkerhet och drift går först. En avvikelse anges med orsak, ansvarig och återgångstid.

## Dot startar beställda uppgifter

Gäller från 2026-12-29, inklistrat av Tobias ([kvittens på #1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8176560695)), ordagrant:

> Dot får starta redan beställda, körklara och reversibla uppgifter inom sitt mandat utan förhandsgranskning eller klartecken från Claude. En ansvarig per uppgift och en skrivare per fil. Samordna när arbetet berör samma filer, testkö eller driftsättning. Oberoende granskning sker när resultatet finns och inför merge eller drift där gällande regler kräver det. Befintliga krav på tester, ägarbeslut, budget och driftgodkännande är oförändrade. Dot godkänner inte åt Tobias.

Tobias svarade "ja" samma dag på frågan "Får Dot själv skriva in sina uppgifter i uppdragslistan när Codex inte är igång?".

*Claudes tolkning, som Tobias kan ändra:*

- Beställda uppgifter är sådana som Tobias redan har sagt ja till. Uppdragsraden krävs fortfarande.
- Dot skriver uppgift, ansvarig och filer på [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243) vid start. Databaskedja, merge och drift tas en i taget och samordnas där.
- Codex lägger raden. Har Codex inte pushat eller kommenterat på fyra timmar lägger Dot den själv i sin egen PR, efter kontroll av uppdragsraderna, öppna PR:er och #1243.
- Dot bygger på en `codex/`-gren med `"byggare": "codex"` och skriver i `lage` att det är Dot. Codex regler för granskning och reserv gäller.

## Idékön

Codex och Dot tar rader i [IDEKO.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md) som Tobias har sagt ja till. Claude tar en rad bara när Tobias har gett den till Claude, eller när felet stoppar bygge, kedja eller drift. Claude skriver då det på raden. Den som har en pågående rad slutför den.

## Reserv och överlämning

- Claude och Codex är tekniska reserver för varandra. En uppdragsrad kan ange en annan fördelning.
- Har ordinarie part inte pushat eller uppdaterat överlämningen på **fyra timmar** medan uppdraget är öppet tar reserven över utan att fråga: samma gren, bara det uppdraget, med bytet infört i uppdragsraden. Reserven stänger eller öppnar aldrig ordinarie parts PR.
- Varje pågående uppdrag har en fil i [overlamning/](overlamning/README.md) som uppdateras vid varje push. Den som tar över läser filen, inte chatten.
- Fyratimmarsregeln gäller tilldelade bygguppdrag, inte ärenden hos Zeus eller projekt-vd.
- I övrigt lämnas ett uppdrag över bara uttryckligen, med mottagarens bekräftelse.

## Öppna PR:er

Det finns inget tak. En PR utan aktivitet i två dygn tas upp med Tobias med ett förslag: slutför eller stäng. En PR som stängs utan merge får först en rad i IDEKO.md med länk, gren, vad som återstod och skäl, status `parkerad`. Den återupptas bara med Tobias ja, på den gamla grenen.

## Stående ja från Tobias

- **Lågrisk:** det som AUTONOMI.md kallar BK-A mergas och driftsätts utan fråga till Tobias, med grindarna i AGENTS.md. Nya tabeller och funktioner enligt befintligt skyddsmönster är lågrisk. Ändringar i spärrar, behörigheter eller larm är det inte.
- **Provkopior:** tillfälliga Supabase-grenar får skapas för högst 50 kr per steg. De tas bort efter provet, och kostnaden redovisas i kvittot. Andra kostnader kräver fråga.

## Kontrollera i början

Kontrollera att du har det som krävs hela vägen: merge, workflows, Supabase och kostnad. Säg direkt om något saknas.

## Definition av klart

Grön CI eller en öppen PR är inte klart. För en förmåga i Zeus anges alltid nivån i [KAPACITETSREGISTER.md](../KAPACITETSREGISTER.md): beskriven, kodad, testad lokalt, i drift eller verifierad i drift. Klart är när allt detta stämmer:

1. Ändringen är mergad, eller PR:en är stängd med skäl.
2. En migration är i drift via driftflödet och efterprovet är grönt.
3. Provgrenar, arbetskopior och testdata är borttagna. Tillfälliga regler och behörigheter är redovisade.
4. Automationer, rapporter och instruktioner stämmer med det som är i drift. Kontrollera `zeus_driftstatus()`.
5. Kvitto finns i #143, och KEDJELAGE.md är uppdaterad.
