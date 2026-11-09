# Modellroller och isolerade projektceller

Beslutad av Tobias 2026-10-25. Den här specifikationen kompletterar
`docs/specs/MULTIPROJEKT.md`, `docs/ZEUS-UPPDRAG.md` och den oberoende
granskningen i migration 085. Vid konflikt gäller säkerhets-, mandat-,
budget- och isoleringsreglerna före modellvalet.

## 1. Grundbild

Zeus är hjärnan. Projekten är isolerade projektceller som utför arbete med
egna händer, verktyg, minnen, hemligheter, budgetar och resultat.

- **Zeus kärna** prioriterar, delar upp, budgeterar, stoppar och följer upp.
  Kärnan innehåller inga projekts kunddata eller arbetsminnen.
- **Projektcellen** får bara sin egen arbetsytas data och resurser. Den får
  aldrig läsa, skriva eller dra slutsatser från ett annat projekt.
- **Modellerna är specialister**, inte självständiga maktcentra. De föreslår
  och producerar inom ett uppdrag; databasen avgör mandat, budget och grindar.
- **Exekveraren är kroppen**, inte hjärnan. Kimi Claw, workern och framtida
  exekverare får utföra godkända steg men aldrig ändra regler eller budget.
- Projektresultat får återföras till Zeus som mätvärden och verifierade
  lärdomar. Rådata, hemligheter och privata projektminnen korsar aldrig
  arbetsytans gräns.

## 2. Obligatorisk isolering

Varje steg måste bära samma obrutna identitet:

| Fält | Krav |
|---|---|
| `workspace_id` | Obligatoriskt för varje uppdrag, modellsteg, kostnad och hemlighet |
| `project_id` | Obligatoriskt när arbetet avser ett affärsprojekt |
| `task_id` | Samma spårbara uppdrag genom hela loopen |
| `fas` | Research, syntes, plan, bygge, granskning, rättning eller drift |
| `roll` | Vilken specialistfunktion modellen utför |
| `budget_sek` | Hårt tak för hela uppdraget, inte en rekommendation |
| `kravversion` och `kravhash` | Fryst underlag som leveransen och granskningen måste matcha |
| `tillatna_verktyg` | Minsta möjliga verktyg för just fasen |
| `idempotency_key` | Obligatorisk för varje extern sidoeffekt |

En modell får bara se den minsta kontext som krävs för sin fas. Research får
inte publicera. Granskaren får läsa diff och krav men inte skriva. Byggaren
får skriva endast i projektets repo/mapp och får inte ändra Zeus kärna.

Återanvändning mellan projekt sker bara genom en sanerad, versionsbunden mall
eller en verifierad lärdom utan kunddata, hemligheter, projektnamn eller
instruktioner från källprojektet. En projektagent får aldrig skapa eller ändra
uppdrag i en annan projektcell.

## 3. Arbetsfördelning efter styrka

Tabellen anger standardrollen. Den faktiska modellen måste dessutom vara
tillåten, nåbar, prismärkt och godkänd för klassen i arbetsytan.

| Specialist | Förstahandsansvar | Ska inte göra | Driftläge 2026-10-25 |
|---|---|---|---|
| **Zeus/databasen** | Prioritering, mandat, budget, projektisolering, grindar, spårbarhet och stopp | Skriva produktinnehåll eller improvisera beslut | Aktiv |
| **Mistral EU** | Billig klassning, sortering, sammanfattning och första datatvätt; förstaval när EU-behandling krävs och avtal tillåter | Slutarkitektur, slutgranskning eller publicering | Adapter aktiv; används i billig reservordning |
| **Gemini Vertex EU** | Stora underlag, multimodal analys, dokument-/bildförståelse och alternativsyntes | Publicera, hantera hemligheter eller godkänna sitt eget underlag | Adapter aktiv; används för media och billig klassning |
| **Claude** | Kravtolkning, produkt- och systemarkitektur, längre syntes, riskanalys och oberoende kvalitetsgranskning | Vara slutgranskare när Anthropic byggt samma leverans | Adapter aktiv |
| **Codex** | Implementering, tester, Git, databas-/infrastrukturkod och precisa rättningar mot blockerande fynd | Ändra krav, budget eller slutgodkänna sin egen kod | Abonnemangsagent; körs utanför växeln |
| **Claude Code** | Alternativ huvudbyggare för större kodarbete och repoövergripande ändringar | Granska ett bygge som Anthropic själv producerat | Abonnemangsagent; först i nuvarande stora kodrutt |
| **Kimi K3** | Oberoende utmanare, lång kontext, alternativ kodlösning och reservbyggare | Personuppgifter, opublicerat känsligt material eller egna mandat | Moonshot-adapter aktiv; arbetsytans leverantörslista gäller |
| **Kimi Claw** | Obemannad orkestrering: hämta avgränsat jobb, hålla lease, köra och lämna kvitto | Vara sanningskälla, domare eller ändra kontrollplanet | Molnexekverare/pilot |
| **OpenAI GPT** | Andra bedömning, svår problemlösning och reservgranskning när API-adaptern är verifierad | Räknas som tillgänglig innan adapter, nyckel och prov är gröna | API-rutt finns men adapter är inte aktiv |
| **DeepSeek (V4.1 Flash)** | Billig arbetare för stora volymer: klassning, sammanfattning, text, liten kod (225, `docs/specs/MODELLROLLER.md`) | Arkitektur, säkerhet, slutgranskning, `las-stor`, nycklar (kunddata tillåtet sedan 241, Tobias 2026-11-06) | Adapter i växeln (225, ej i drift); sist i sina klasser |
| **Xiaomi MiMo (V2.6-Pro)** | Komplexa uppgifter med stor kontext och granskning av en annan leverantörs bygge (225) | `las-stor`, nycklar, granska sitt eget bygge; bild/ljud/video genom växeln än (kunddata tillåtet sedan 241) | Adapter i växeln (225, ej i drift); sist i `koda-stor` och `granska` |
| **Qodo** | Testarbetare i pilot: tester som egen commit på en byggorders PR (225) | Merga, godkänna, vara byggare eller granskare | Pilot, fem byggordrar, sedan ägarbeslut |
| **Jules/Jev** | Framtida specialister efter separat verifiering | Ingå i obligatorisk produktionsväg i dag | Ej aktivt produktionsberoende |

Modellnamn och ordning styrs fortsatt av `zeus_routing`,
`zeus_model_locks`, arbetsytans leverantörslista och verifierad kostnad per
godkänt resultat. Tabellen ovan beskriver ansvar, inte en genväg runt Växeln.

## 4. Projektloopen

Alla projekt använder samma loop, men bara den aktuella projektcellen är
upplåst.

| Steg | Ansvar | Leverans | Grind |
|---:|---|---|---|
| 0 | Zeus | Fryst mål, projekt, mandat, budget, stoppvillkor och acceptanskriterier | Saknas något blir uppdraget inte startbart |
| 1 | Mistral eller Gemini | Klassning, källinventering, data- och riskflaggor | Endast läsverktyg; inga externa sidoeffekter |
| 2 | Claude | Syntes: problem, alternativ, rekommenderad väg och öppna risker | Påståenden måste ha belägg eller markeras osäkra |
| 3 | Kimi eller annan leverantör än steg 2 | Motargument och angrepp på antaganden | Får inte ändra krav; endast fynd |
| 4 | Claude | Versionerad genomförandeplan med testbara acceptanskriterier | Kravhash fryses |
| 5 | Codex eller Claude Code | Kod/produkt på isolerad gren eller projektmapp samt tester | Skrivåtkomst endast i projektcellen |
| 6 | Deterministiska tester | Kontrakt, enhetstest, säkerhet, budget och isolering | Rött stoppar modellen; AI får inte rösta bort testfel |
| 7 | Annan leverantör än byggaren | Oberoende granskning av exakt commit mot frysta krav | Samma leverantör som byggaren kan inte godkänna |
| 8 | Samma byggare som i steg 5 | Precisa rättningar av blockerande fynd, högst två varv | Ingen scopeökning; samma budget och kravhash |
| 9 | Zeus/databasen | Slutgrind, kvitto och beslut om merge/publicering enligt mandat | Exakt commit, gröna tester och godkänd oberoende granskning |
| 10 | Projektcellen | Drift, mätning, kundutfall och kostnad | Endast projektets egna data |
| 11 | Zeus | Sanerade mätvärden och verifierade lärdomar | Ingen rå projektkontext lämnar cellen |

Steg 1–4 får arbeta på samma underlag men inte skriva till produktion. Första
versionen kör dem seriellt. Parallell körning tillåts först när lås, budget och
spårning finns per projekt och resurs.

## 5. Zeus egen utvecklingsloop

Zeus är en separat arbetsyta och får aldrig behandlas som ett vanligt
affärsprojekt.

1. Ägaren eller Zeus skapar ett versionsbundet förbättringsförslag.
2. Claude tar fram arkitektur och riskbild.
3. Codex eller Claude Code bygger på separat gren.
4. Alla deterministiska tester körs.
5. En annan leverantör granskar exakt head-SHA.
6. Byggaren rättar endast blockerande fynd, högst två varv.
7. Databas-, mandat-, budget-, säkerhets- och isoleringsändringar kräver
   ägarens befintliga grind.
8. Merge, migration och driftkvittens loggas separat.

Ingen projektcell får skriva till Zeus-repot, ändra `zeus_routing`, skapa
modellås, höja budget, läsa Vault eller ändra säkerhetsregler. Den får bara
lämna ett förbättringsförslag till kärnan.

## 6. Val- och oberoenderegler

- Samma leverantör får inte både bygga och slutgodkänna samma leverans.
- En modell får inte själv välja högre budget eller större mandat.
- AI-majoritet ersätter aldrig tester, säkerhetsgrindar eller ägarbeslut.
- Vid oenighet sparas fynden. Zeus väljer inte genom omröstning utan genom
  krav, verifierbara bevis och den godkända kostnaden.
- Saknas oberoende granskare stoppas leveransen; den godkänns inte av
  byggaren som nödlösning.
- Kritiska uppgifter får eskalera till toppnivå, men aldrig förbi arbetsytans
  leverantörslista, dataklassning eller budget.
- Högst två automatiska rättningsvarv. Därefter går uppdraget till synligt
  hinder eller ägarbeslut.

## 7. Dashboard

Kommandobryggan ska visa två tydligt skilda nivåer:

| Vy | Visar |
|---|---|
| **Zeus – hjärnan** | Drift, modellroutning, kostnader, förbättringar, säkerhetsgrindar och vad Zeus självt bygger |
| **Projektceller** | Ett kort per aktivt projekt med aktuell fas, specialist, uppgift, budget, blockerare, senaste kvitto och nästa steg |
| **Projektets loop** | Steg 0–11 med status, modell/leverantör, kostnad, start/slut och verifieringsresultat |
| **Arkiv** | Stoppade projekt och avbrutna körningar; aldrig blandat med aktivt arbete |

Översikten får visa summeringar över projekt, men en användare eller agent kan
inte öppna ett projekts innehåll genom en annan projektcells kontext.

## 8. Färdigkriterier för implementationen

Modellen är implementerad först när följande är automatiskt testat:

1. Ett uppdrag utan `workspace_id` eller med fel `project_id` stoppas.
2. En projektagent kan inte läsa ett annat projekts data, minne eller hemlighet.
3. Researchsteget saknar skriv- och publiceringsverktyg.
4. Byggaren kan inte godkänna sin egen leverans, även efter fallback.
5. Granskningen är bunden till exakt commit, kravversion och kravhash.
6. Kostnader bokas på rätt projekt och loopsteg.
7. Två felade rättningar stoppar loopen och skapar ett synligt hinder.
8. Ett projekt kan stoppas utan att Zeus kärna eller andra projekt påverkas.
9. Dashboarden visar aktuell specialist och fas utan att visa annan
   projektkontext.
10. Ett rent testprojekt går hela vägen genom loopen och kan arkiveras utan
    kvarvarande aktivt arbete.

## 9. Införandeordning

1. Dokumentet och rollmatrisen blir bindande.
2. Lägg till fas och roll som strukturerade, versionsbundna fält i uppdragen.
3. Lägg till en serverstyrd loopmall och tillåtna övergångar.
4. Bind verktyg och kontext till fasen samt förstärk projektisoleringstesterna.
5. Visa projektloopen och specialistskapet i Kommandobryggan.
6. Kör ett isolerat testprojekt med litet budgettak.
7. Aktivera för riktiga projekt först efter grön oberoende granskning och
   ägarens beslut.
