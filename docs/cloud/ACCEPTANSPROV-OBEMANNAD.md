# Acceptansprov: obemannad projektleverans
Ägarbeställning: Tobias, 2026-10-19. Tillägg till utvecklingsplanen i PR #63.
Status: krav och arbetsorder; inte ett påstående om implementerad förmåga.

## Slutmål
Zeus slutför ett av Tobias godkänt projekt utan hans dator, inom dess låsta omfattning, mandat och budget. En fungerande preview är en delmilstolpe. Projektet är klart först när samtliga låsta acceptanskriterier och nödvändiga integrationer har verifierats i leveransmiljön. Nya projekt godkänns fortfarande av Tobias.

## Beständig kö och övertagande
Varje uppgift har projekt, prioritet, beroenden, mål, tillåtna filer, en skrivande ägare, granskare, budget, lease med tidsgräns och monoton låsversion. Samtliga skrivningar kontrollerar aktuell version. En utgången eller återkallad körning får inte skriva efter övertagande.
Checkpoint sparar bas/commit, artefakthash, testbevis, gjorda steg, återstående arbete, kostnadsreservation och nästa handling. Inga hemligheter eller blandad projekthistorik.
Token-/kontextstopp delar kvarvarande arbete; kvot-/saldofel väljer en faktiskt verifierad reserv; tillfälliga fel har begränsade återförsök. Förbrukning följer uppgiften över modellbyten. Inga alternativ inom budget ger blockerad status, aldrig en obegränsad loop.
Jev/TypeSafe får uppdrag först efter verifierad anropsväg och tillgänglighet. En modell i katalogen eller en chattprenumeration räcker inte.

## Integrationer och säkra platshållare
Zeus inventerar projektets API:er, MCP:er, konton, åtkomst, konfiguration och webhookar när projektplanen skapas och före berört bygg-/leveranssteg. Återanvänd redan verifierad åtkomst inom rätt projekt och mandat. Fråga inte efter sparade nycklar igen.

Varje behov har ett beständigt ID och följande metadata:
- projekt, miljö (test/produktion), leverantör, typ (API/MCP/OAuth/konfiguration), syfte och blockerade steg;
- obligatoriskt/valfritt, minsta behörigheter och förväntat konto/projekt;
- status: saknas, inväntar ägaren, sparad men ej verifierad, verifierad, nekad, utgången eller okänd;
- betrodd registrerad anslutning eller hemlighetsreferens, senaste kontroll, maskinläsbar felkod och nästa åtgärd;
- ägare och versionsbindning till projektets aktuella krav.

Zeus skapar behovsposten och en tom platshållare automatiskt, idempotent per projekt/miljö/behov. Platshållaren är metadata och säkert inmatningsfält, aldrig en falsk nyckel i Vault. Riktig nyckel sparas via befintlig write-only-hemlighetsväg; UI läser aldrig tillbaka värdet. OAuth visar Anslut, annan konfiguration får rätt fälttyp. Befintliga hemligheter skrivs aldrig över av upptäckten.

Projektets vy visar tjänst, varför den behövs, berört steg, status och exakt nästa handling med länk till officiell nyckel-/anslutningssida. Hemliga värden visas inte i projektet, modellen, loggar, artefakter, Git eller tester. Ange inte en godtycklig MCP-URL från genererad kod som betrodd anslutning. Använd registrerade godkända verktyg med projektbunden åtkomst och verifiera verklig körmiljö; ChatGPT:s anslutningar överförs inte automatiskt till Zeus.

Sparad är inte verifierad. Kontrollera åtkomst, rätt konto/projekt och nödvändiga scopes genom ett ofarligt funktionsprov; okänd status stänger det beroende steget. En saknad obligatorisk integration blockerar bara beroende steg, låter oberoende arbete fortsätta och hindrar slutstatus klar. Testattrapper får användas för utveckling men räknas inte som driftbevis. När nyckel/anslutning verifierats återupptas rätt checkpoint utan ny projektstart eller dubbla externa effekter.
Konton, avtal, domäner och utökade budgetar följer befintliga ägarbeslut. Skapa inte konton eller nya kostnader som bieffekt av en platshållare.

## Bevis som krävs
| Prov | Godkänt när |
|---|---|
| Normal leverans | Ett uttryckligen godkänt projekt byggs, testas och oberoende granskas i molnet. Alla låsta krav fungerar på verifierad adress med rätt projekt och commit. |
| Dator avstängd | Körningar och checkpoint finns i molnet; inga lokala filer, browser-sessioner eller Tobias dator krävs. |
| Framtvingat avbrott | Körningen avbryts efter sparat delarbete. Samma checkpoint återupptas eller övertas av annan verifierad AI. Gamla låsversionen nekas skrivning. |
| Kvotfel och budget | Simulerat kvotfel leder till begränsat byte; delkostnader och reservationer bevaras. Saknad budget stoppar före nytt betalt anrop. |
| Saknad integration | Testprojektet kräver en avsiktligt saknad integration. Exakt behov och tom platshållare syns en gång; berörda steg väntar medan oberoende steg fortsätter. |
| Anslut och återuppta | Ägaren sparar via säker väg. Fel nyckel, fel konto/scope och okänd kontroll blockerar. Rätt verifierad åtkomst återupptar samma projekt och checkpoint utan dubbla sidoeffekter. |
| Hemlighetsisolering | Inga nycklar i modellunderlag, UI-svar, loggar, bundle, Git eller hemlighetsfria testjobb. |
| Leveranskvitto | Krav för krav kopplas till bevis, rätt commit, integrationsstatus och faktisk kostnad. Ingen completed medan obligatorisk integration saknas. |

Körningsbeviset sparar uppdrags-/projekt-ID, godkännandeversion, run/attempt, bas/commit, granskare, provresultat, verifierad URL och kostnad utan hemligheter.

## Arbetsfördelning och prioritet
1. Slutför korsgranskning och integration av befintlig molnbyggkedja före nya modellkopplingar.
2. Codex: betrodda publicerings-/previewadaptrar, workflowkoppling och helhetsprov.
3. Claude: agentcheckpoint, databaslease/fencing och projektbundna behovsposter/RPC-kontrakt; därefter säker platshållare och blockerarvy i Kommandobryggan. Codex granskar. Återanvänd befintlig nyckelsida, blockerarvy och leveranssteg.
4. Codex kopplar verifierad integrationsstatus till berörda molnsteg efter granskat kontrakt. Claude korsgranskar.
5. Genomför hela acceptansprovet ovan. Stoppa utvecklingsautomationen först efter verifierat slutmål; bevara produktens avtalade drift och andra scheman. Lämna slutrapport med kvarstående begränsningar.

Varje oblockerat utvecklingspass lämnar kod, granskning eller löst hinder med verifierbara GitHub-resultat. Rapportera leveranser, nya blockerare och nödvändiga ägarbeslut. Ett skickat uppdrag är inte bevis att Claude börjat arbeta; en sparad beställning är inte en implementerad funktion.
