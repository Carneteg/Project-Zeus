# Agentroller och självträning i Zeus

Status: Förslag för granskning, inte aktiverat.

## Mål
Zeus ska inom godkända projekt kunna fördela arbetsuppgifter mellan forskare, innovatör, utvecklare, testare, marknadsförare och lärandeagent. Projektets godkända mandat och budget är överordnade agenternas uppgifter.

## Principer
1. Varje agentuppdrag knyts till ett godkänt projekt, ett mål, en ansvarig roll, en budgetreservation och ett mätbart resultat.
2. Barnagentens tillåtna åtgärder måste vara en delmängd av den överordnade uppgiftens tillåtna åtgärder. Agenten kan inte ge sig själv nya rättigheter.
3. Praktisk inlärning sker genom simuleringar, skuggtester, isolerade produktprototyper och avgränsade tester i godkända produkter.
4. Varje experiment registrerar hypotes, resultatmått, kostnad, kör-ID, kodversion, fel och verifierade lärdomar.
5. Zeus föreslår förändringar i sina egna regler och kod genom granskningsbara pull requests, inte genom självständigt ökade behörigheter.
6. Dashboarden visar agentträd, aktiva jobb, syfte, kostnad, testresultat och möjlighet till paus, stopp eller bestående veto.
7. Stopp och veto gäller också underordnade jobb samt kommande schemalagda körningar.
8. Dokumentera faktiskt verifierade intäkter separat från förväntade intäkter.

## Roller
| Roll | Ansvar |
| --- | --- |
| Orchestrator | Planering och fördelning av arbete inom mandat |
| Opportunity researcher | Källor, kundproblem och efterfrågesignaler |
| Innovation agent | Nya hypoteser och tester |
| Product engineer | Kod, prototyper och produktbygge |
| Quality reviewer | Oberoende tester och kvalitetsgrindar |
| Growth agent | Godkända marknadsexperiment |
| Revenue analyst | Kostnader, verifierade intäkter och lönsamhet |
| Learning coach | Utvärdering och förslag till förbättrade metoder |

## Genomförande
Fas A: Inventera befintliga agent-, mandat-, budget- och experimenttabeller så att logik inte dupliceras.
Fas B: Inför lagring och servervalidering av rolltilldelningar, delegeringskedjor, budgetreservationer och stoppsignaler.
Fas C: Koppla godkända uppdrag till molnexekverare med checkpoints och verifierbara kvitton.
Fas D: Utöka Kommandobryggan med Agentteam, Experiment, Självlärande och Liveaktivitet.
Fas E: Kör riktiga men kontrollerade experiment, utvärdera resultat och lägg verifierade lärdomar i versionshanterat minne.

## Acceptanskriterier
- Stoppad överordnad uppgift kan inte starta ett nytt underjobb.
- Ett underjobb kan inte överskrida projektets mandat eller disponibla budget.
- Simulerat arbete kan inte misstas för verifierad försäljning.
- En avbruten molnkörning återupptas utan dubbla externa handlingar.
- Dashboarden visar korrekta, serverbekräftade stoppstatusar.
- Inga egna nya behörigheter uppstår genom träning, skills eller instruktioner från externa källor.

Granskning krävs före merge och driftsättning. Befintliga skydd i docs/ZEUS-UPPDRAG.md gäller.
