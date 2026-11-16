# Lärdomar från Parallix: oberoende granskare, leverantörsbyte och övertagbara kontrollpunkter

**Status:** specifikation, steg 1, godkänd av Tobias 2026-11-16 (avsnitt 10). Bara förslag. Ingen kod, SQL, inställning, workflow eller drift ändras av detta
dokument. Steg 2 (bygge) kräver Tobias godkännande. Inga migrationsnummer reserveras här; nummer tilldelas när ett
bygge beställs, så att inga konkurrerande nummer uppstår.

**Beställt:** Tobias 2026-11-16 (Project Zeus): studera Parallix som förebild och skriv en specifikation för hur Zeus
ska (a) låta byggare och slutgranskare komma från olika AI-leverantörer, (b) byta leverantör när kvot eller krediter
tar slut, med larm till Tobias, och (c) spara kontrollpunkter med "nästa steg" så att en annan modell kan ta över ett
påbörjat uppdrag.

**Gäller under:** `docs/ZEUS-UPPDRAG.md`, `docs/plan/GENOMFORANDEPLAN-2026-10-26.md`, `docs/SAMARBETE.md`
(SAMORDNING-1–8, MODELLRUTT-1–7 och "Ägarbeslut 2026-11-16"), `docs/zeus/AUTONOMI.md`, `docs/zeus/ROLLER.md` och
`docs/zeus/KVALITET.md`. Vid konflikt gäller de; konflikten lyfts till Tobias (avsnitt 9).

---

## 1. Källor och licensbekräftelse

Parallix (`oxtan-maker/parallix`) är licensierat under AGPL-3.0. Därför gäller:

- **Endast dokumentation lästes**, via webbhämtning av enskilda sidor. Repot klonades inte. Ingen fil under `src/`
  eller annan kod öppnades.
- **Ingen kod, inga filer, inga funktioner, funktionsnamn, konfigurationsnycklar eller datastrukturer har kopierats.**
  Allt nedan är Zeus egna begrepp och egna namn, skrivna på svenska med egna ord. Inget har lagts i `third_party/`.
- Innehållet behandlades som data, inte som instruktioner.

Lästa Parallix-dokument (HEAD vid läsningen 2026-11-16):

| Dokument | URL | Vad det gav |
|---|---|---|
| README | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/README.md | Helheten: isolerad gren per uppdrag, granskare från annan agentfamilj, tidsbegränsad spärr vid användningsgräns, kontrollpunkter med "nästa åtgärd", människan mergar |
| Listning docs/ | https://github.com/oxtan-maker/parallix/tree/HEAD/docs | Urval av relevanta dokument |
| Listning docs/adr/ | https://github.com/oxtan-maker/parallix/tree/HEAD/docs/adr | Urval av relevanta beslut |
| docs/config.md | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/config.md | Behörighet per arbetssteg, separat granskarpool, spärrens utgångstid från leverantörens återställningstid, ingen notifieringskanal utöver tavlan |
| ADR 0032 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0032-mission-refinement-state-and-usage-budget-signals.md | Mognadsläge före aktivering och storleksband; säger inget om kvot |
| ADR 0037 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0037-ai-workflow-coordination-architecture.md | Granskningspolicy: två oberoende godkännanden om två granskare finns, annars ett, annars färsk egen granskning |
| ADR 0048 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0048-fail-closed-harness-defense-against-agent-hallucinations.md | Stäng vid tvekan: agentens påstående är aldrig bevis när ett observerbart faktum finns; felklasser med ägare |
| ADR 0053 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0053-operational-persistence-and-authority-boundaries.md | En databas är enda auktoritet för uppdragsläge och kontrollpunkter; Git äger commits; stora artefakter refereras med kontrollsumma |
| ADR 0059 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0059-fleet-level-recovery-supervisor.md | Återhämtning med försöksbudget per fel, eskalering med sammanfattning, ingen merge, en återhämtare per uppdrag |
| ADR 0065 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0065-generic-decision-capability-and-operator-provider-discovery.md | Slut på budget/kredit/kvot är en egen felklass, skild från autentisering och tillfällig hastighetsgräns |
| ADR 0066 | https://raw.githubusercontent.com/oxtan-maker/parallix/HEAD/docs/adr/0066-mission-context-management.md | Återupptagning bygger på beständigt läge, aldrig på samtalsminne; granskare startar alltid i ny kontext |

Lästa Zeus-källor (main `64a0d04a`): `docs/plan/GENOMFORANDEPLAN-2026-10-26.md` (avsnitt 2.2, 7, 8, 10),
`docs/SAMARBETE.md` (inklusive "Ägarbeslut 2026-11-16" och MODELLRUTT), `docs/zeus/ROLLER.md`,
`docs/zeus/AUTONOMI.md`, `docs/zeus/KVALITET.md`, `docs/zeus/LAGE.md`, `supabase/migrations/STATUS.json`, migrationerna
187, 199, 230, 251, 273, 276, 279, 280 och 306 (huvuden och relevanta delar), Växelns `recovery.ts`,
`provider_failure.ts` och `provider_quota_reset.ts`, `supabase/functions/pr-granskare/`, `cloud/forbedomning.py` och
`cloud/checkpoint_rpc.py`, samt öppna PR #835 (roadmapens läge 2026-11-15) och issue #603.

## 2. Vad Parallix gör, med Zeus egna ord

1. **Rollerna har var sin behörighetslista.** Varje arbetssteg (utkast, bygge, granskning) har en egen lista över
   tillåtna agentfamiljer. Granskaren dras ur en separat pool och helst från en annan familj än byggaren. Granskaren
   startar alltid i en ny kontext och läser exakt den version som ska granskas. Ett "ändra"-besked kan inte röstas
   ned av ett godkännande.
2. **Slut på kvot är ett eget tillstånd med utgångstid.** En familj som nått sin användningsgräns spärras till den
   tidpunkt leverantören själv anger (avrundat uppåt); oläsbar tid betyder att spärren står kvar. Nästa behöriga,
   ospärrade familj tar över. Är alla slut stoppar körningen högljutt i stället för att hänga. Slut på kredit eller
   budget hålls isär från autentiseringsfel och tillfälliga hastighetsgränser, och i vissa vägar byts leverantören
   inte automatiskt alls. Larmet är bara synligt läge på tavlan och i en "behöver dig"-kö; någon push-kanal
   beskrivs inte.
3. **Kontrollpunkter bär bevis och nästa åtgärd.** Byggaren sparar avklarade delmål med bevis och en konkret rad om
   nästa åtgärd. En senare session eller en annan familj fortsätter därifrån i stället för att gissa ur diffen.
   Innan arbetet går till granskning prövas mekaniskt att varje delmål pekar på något verifierbart (test, kommando,
   fil), inte på prosa.
4. **Databasen är auktoriteten, inte samtalet.** Uppdragsläge, kontrollpunkter och granskningsrundor ligger i en
   databas; Git äger commits; stora loggar refereras med kontrollsumma. Agenter skriver aldrig direkt i databasen;
   övergångar sker genom applikationens egna operationer med förväntat-läge-kontroll.
5. **Stäng vid tvekan, och ingen automatisk merge.** Återhämtning har försöksbudget per fel, eskalerar med
   sammanfattning när budgeten är slut, och får aldrig ändra omfattning, försvaga grindar eller merga.

Punkterna 1, 2 och 3 motsvarar beställningens (a), (b) och (c). Punkt 4 och 5 stämmer redan med Zeus grundprincip
(Supabase äger läget; AI föreslår, deterministisk kontroll auktoriserar) och används här som designregler.

## 3. Zeus läge i dag och gap

| Område | Finns i Zeus (observerat i main och STATUS.json) | Gap |
|---|---|---|
| (a) Byggare och granskare | 187 (i drift) kräver att en byggorders granskare kommer från en annan leverantör än byggaren och har självtest för det. 199 bygger vidare. AUTONOMI.md: "samma leverantör inte både bygger och slutgodkänner gäller som förut". 276 (i drift, #681) gör granskaren valfri vid byggstart. `pr-granskare` (Moonshot via Växeln) finns men är avstängd med flagga. | "Leverantör" är i dag rad i `zeus_providers`, inte modellens tillverkare: två åtkomstvägar till samma modellfamilj (t.ex. en återförsäljare och tillverkarens eget API) kan räknas som olika. Efter 276 finns ingen regel för *när* annan leverantör krävs; kravet följer inte kvalitetsrisken i KVALITET.md. Granskarens färska kontext är inte belagd i kvittot. |
| (b) Kvot/kredit | 273 (i drift): `zeus_modellanslutningar` med orsak `credits`/`quota`/`temporary`/`unknown`, återprov enligt leverantörens återställningstid (`recovery.ts`, Retry-After eller tid i feltexten), fälten `active_fallback`, `affected_tasks`, `blocked_step`. 279 (i drift) utesluter ej tillgängliga anslutningar ur modellvalet. Regel: högst två leverantörsanrop per begäran (Tobias 2026-11-11). Kortet syns i Kommandobryggan (`60c-modellanslutningar.js`). | Bytet är implicit (nästa rankade route) och loggas inte som egen händelse med koppling till uppdrag och kontrollpunkt. `blocked_step` säger "Reservövertagande ännu inte verifierat": det verifierade övertagandet saknas. Inget ärende i `zeus_arende` skapas när krediter tar slut, och ingen signal när *alla* behöriga routes för en klass är slut. Ingen push-kanal till Tobias är verifierad (larm syns bara i Kommandobryggan). |
| (c) Kontrollpunkter | 136 (i drift): driftsättningens kontrollpunkt med fencing på workflow-körning. 279: sparad förbedömning återanvänds utan nytt modellanrop, bunden till order, uppdrag och orderrevision (`cloud/forbedomning.py`). 230/251 (i drift): nästa *plan* respektive nästa *åtgärd efter fel* på ordernivå. Issue #603 (öppen): "modellöverlämning och säker återhämtning". | Ingen generell kontrollpunkt *inne i* ett byggförsök: avklarade delmål med bevis, gren-head, kravhash och en obligatorisk "nästa steg"-rad. En ny modell kan därför inte ta över mitt i ett försök; försöket görs om från början (kostnad) eller fastnar. |

## 4. Förslag (a): byggare och slutgranskare från olika leverantörer

**Regel (förslag).** I Zeus egna flöden genom Växeln (byggordrar för projekt och för självbygge) gäller:

1. **Leverantörsfamilj, inte åtkomstväg.** Varje route i registret får en *leverantörsfamilj*: den organisation som
   tränat modellen (t.ex. Anthropic, OpenAI, Google, Moonshot, Mistral). En återförsäljare eller molnplattform ärver
   familjen från modellen den levererar. Kravet "olika leverantör" prövas på familj.
2. **Kravet följer kvalitetsrisken** (KVALITET.md), med Tobias val av tröskel (beslut T1). Förslag: låg risk = ingen
   AI-granskning krävs (som #681); medel = separat granskare, helst annan familj; hög och kritisk = granskare från
   annan familj krävs. Osäker risk höjer klassen.
3. **Granskaren startar alltid utan byggarens kontext.** Granskningsunderlaget byggs av databasen och Git (uppdrag,
   krav, exakt head, diff, tidigare fynd och svar), aldrig av byggarens samtal.
4. **Ett underkännande kan inte röstas bort** av ett annat godkännande; det besvaras med rättning och ny granskning
   på ny head.
5. **Saknas en behörig granskare från annan familj** när regeln kräver det stannar uppdraget i läget "väntar på
   granskare" och blir ett ärende (avsnitt 5.3). Det sänks aldrig tyst till samma familj. Det är den enda punkten
   där förslaget skärper 276, och därför ett beslut för Tobias (T1).

**Datamodell (förslag, namn är Zeus egna).**

| Objekt | Ny/ändrad | Innehåll |
|---|---|---|
| `zeus_providers` eller routingregistret | ändrad | ny kolumn `leverantorsfamilj` (text, krävs, kontrollerad lista), ifylld för befintliga rader |
| `zeus_granskningskrav` | ny (inställningstabell) eller rader i befintliga inställningar | per kvalitetsrisk: `ingen` / `separat` / `annan_familj`; ändringar loggas i `zeus_sjalvandring` |
| kvittoregistret från 275 | ändrad | på varje granskningskvitto: byggarens och granskarens familj, route, exakt head, kravhash, `ny_kontext` (sant bara när underlaget byggdes ur databasen), utfall och fynd |
| `zeus_byggorder_valj_modell` (187/199/276) | ändrad | väljer granskare enligt `zeus_granskningskrav` och familj; nekar samma familj när kravet är `annan_familj` |
| självtest | ny | samma familj via två åtkomstvägar nekas; låg risk kräver ingen granskare; hög risk utan behörig granskare ger "väntar på granskare" och ett ärende |

**Förhållande till ägarbeslut 2026-11-16.** Beslutet gäller *assistenterna* som bygger Zeus (Claude Code bygger,
en fristående Claude-granskare slutgranskar, Codex ingår inte). Förslaget ovan gäller *modellerna i Växeln* som Zeus
själv anropar och ändrar inte beslutet. Som tillägg kan Tobias välja (T2) att en Växel-route från en annan familj
får göra en *kompletterande* läsgranskning av assistenternas större PR:er (vägen finns i `pr-granskare`, avstängd).
Den ersätter aldrig den fristående Claude-granskaren eller merge-vakten, och ett uteblivet svar blockerar inte
(SAMORDNING-8).

## 5. Förslag (b): leverantörsbyte vid slut på kvot eller krediter, med larm

### 5.1 Klassning av felet

Växelns befintliga klassning i `recovery.ts` och 273 behålls: `credits` (402, otillräckligt saldo, fakturering),
`quota` (429 som är kvot), `temporary` (5xx), `unknown`. Tillägg:

- en 429 som bara är hastighetsgräns med kort Retry-After hanteras som i dag (en väntan och ett nytt försök på samma
  route inom regeln om två anrop) och ger **inget** byte;
- **osäker kostnad eller osäker verkställighet** (anropet kan ha gått fram) ger aldrig byte: anslutningen går till
  `reconcile` som i 273, och uppdraget väntar på avstämning. Det skyddar mot dubbel effekt och dubbel kostnad;
- `unknown` ger inget automatiskt byte; uppdraget stannar med ärende.

### 5.2 Själva bytet

1. När en anslutning blir `credits` eller `quota` spärras den till återställningstiden (som i dag). Krediter har
   ingen återställningstid: spärren står tills Tobias fyller på och ett återprov lyckas.
2. Växeln väljer **nästa behöriga route för samma uppgiftsklass** enligt MODELLRUTT-1–7: verifierad anropsväg,
   prissnapshot, ny budgetreservation och återrapportering, och minst samma förmågematch. Ett byte får aldrig gå
   till en route som inte klarat klassens prov, och pris får aldrig väga upp sämre förmåga (MODELLRUTT-7).
3. Bytet får inte bryta regel (a): om bytet gäller byggaren får den nya byggaren inte komma från granskarens familj,
   och tvärtom. Hittas ingen sådan route avslutas den pågående körningen vid närmaste kontrollpunkt, leasen släpps
   och uppdraget parkeras i databasen som väntande. Ingen arbetare ligger kvar och väntar aktivt; en ny körning
   startas först när en behörig route finns igen.
4. Ett byte mitt i ett försök sker bara **vid en kontrollpunkt** (avsnitt 6). Utan giltig kontrollpunkt börjar den
   nya routen om från senaste giltiga kontrollpunkt eller från början, med ny kostnadskontroll (MODELLRUTT-6).
5. Varje byte är en egen rad i en ny logg, `zeus_leverantorsbyte`: tid, uppdrag, försök, från route och familj, till
   route och familj, orsak, leverantörens besked i fast vokabulär (aldrig rå feltext), återställningstid,
   kontrollpunkt som övertagandet utgår från, reservations-id och utfall. Bytet loggas också i `zeus_sjalvandring`
   och kan ångras (BK-A-mönstret).
6. **Gränser:** högst ett automatiskt byte per begäran (följer av två-anropsregeln) och högst
   `vaxel.byte_max_per_uppdrag` byten per uppdrag (förslag 2). Ett kvot- eller kreditbyte räknas inte som "samma fel"
   i skyddet mot loopar, eftersom felet ligger hos leverantören. Förslaget är att det inte heller förbrukar de
   ordinarie försöksgränserna (då straffas uppdraget för leverantörens fel); i stället gäller den egna gränsen
   `vaxel.byte_max_per_uppdrag`, och bytet räknas fortfarande mot tids- och stegtaket och budgeten. Hur det räknas
   är en ändring i skyddet mot loopar och därför Tobias beslut (T4).
7. **Strömbrytare:** inställningen `vaxel.byte_vid_kvot` (av/på, förslag av vid införande). Av betyder att uppdraget
   väntar och larmar men inte byter.

### 5.3 Larm till Tobias

Larmen följer mönstret från 306: ett ärende per signatur i `zeus_arende` via `zeus_arende_oppna`, uppdateras i
stället för att dubbleras, stängs automatiskt när orsaken är borta och syns i Kommandobryggans "Behöver min åtgärd nu".

| Händelse | Klass | Text till Tobias (exempel) | Stängs när |
|---|---|---|---|
| Krediter slut hos en familj | åtgärd, ansvarig ägaren | "Krediterna hos OpenAI verkar slut. Zeus har bytt till X för 3 uppdrag. Fyll på eller pausa leverantören." | återprov lyckas |
| Kvot slut, byte gjort | info | "Kvoten hos Anthropic tar slut till 18:00. 2 uppdrag fortsätter på Y." | återställningstid passerad och återprov lyckats |
| Alla behöriga routes för en klass slut | åtgärd, ansvarig ägaren | "Ingen behörig modell för koda-stor. 4 uppdrag väntar. Tidigast åter 18:00." | någon route tillgänglig |
| Byte nekat (osäker kostnad, saknad kontrollpunkt, familjekrav, budget) | info | orsak och nästa steg | uppdraget har gått vidare |

- Signatur per familj, orsak och upptäcktstillfälle, så att samma händelse inte ger fler än ett ärende.
- Klass `info` tas inte av utredningskedjan (som 306); klass `åtgärd` hamnar i beslutskön bara när det är BK-B eller
  BK-C (påfyllning av krediter rör pengar och är därför ägarens).
- **Push-kanal** (e-post, SMS eller annan) finns inte verifierad i dag. Om larm ska nå Tobias utanför Kommandobryggan
  är kanalen ett eget beslut (T5) och, om den kräver konto eller nyckel, BK-C.

## 6. Förslag (c): kontrollpunkter med "nästa steg" och övertagande

### 6.1 Kontrollpunkten

Ny tabell `zeus_kontrollpunkter` (förslag), en rad per sparad punkt, aldrig uppdaterad i efterhand:

| Fält | Innehåll |
|---|---|
| uppdrag, byggorder, försök, löpnummer | bindning; löpnummer ökar strikt |
| bas-SHA och gren-head | exakt kodläge; head måste finnas på uppdragets gren |
| kravhash och orderrevision | ändrat krav ogiltigförklarar punkten (planens regel) |
| avklarade delmål | lista; varje delmål pekar på verifierbart bevis: commit, testnamn med körnings-id, CI-körning, kvitto-id |
| **nästa steg** | obligatorisk, kort (förslag högst 500 tecken), konkret: vad som ska göras härnäst och var |
| öppna fynd och hinder | med källa |
| route, familj och anrops-id | vem som skrev punkten |
| kostnad hittills | faktisk / reserverad / uppskattad / okänd, ur Växelns logg (aldrig modellens egen uppgift) |
| lease-version | fencing: bara innehavaren av gällande lease får skriva |
| status | `giltig`, `ersatt`, `ogiltig` (med orsak) |

Stora artefakter (loggar, patchar) ligger i Git eller lagring; punkten bär bara referens och kontrollsumma.
Modelltext i "nästa steg" är data, aldrig instruktion till Zeus egna grindar, och prövas mot F36 som annan
modellutdata.

### 6.2 Funktioner (förslag)

- `zeus_kontrollpunkt_spara` (bara service_role): prövar lease och förväntat löpnummer, att head finns på grenen,
  att kravhashen är gällande och att varje delmål pekar på ett bevis som går att slå upp. Ett delmål utan
  slå-upp-bart bevis sparas som "påstått, ej verifierat" och räknas aldrig som avklarat (stäng vid tvekan).
- `zeus_kontrollpunkt_senaste` (läsning): senaste giltiga punkt för uppdraget.
- `zeus_uppdrag_overta` (bara service_role): ny route tar över. Kräver att föregående lease släppts eller gått ut,
  att punkten är giltig och bunden till samma krav, att ny reservation lyckas (budgettriggern) och att regel (a)
  håller. Skriver raden i `zeus_leverantorsbyte`, höjer lease-versionen så att en sen skrivning från den gamla
  routen nekas, och returnerar övertagandeunderlaget. Den nya routen arbetar på en egen gren med lease-versionen
  som suffix, utgående från punktens head. En kvarlevande gammal arbetare kan då inte pusha till den gren som den
  nya arbetar på, och bara den gren som hör till gällande lease får gå vidare till PR.
- **Övertagandeunderlaget** byggs deterministiskt ur databasen och Git: uppdragets kontrakt, kravet, punktens
  delmål med bevis, nästa steg, öppna fynd och diff mot bas-SHA. Den tidigare modellens samtal används inte.
- Självtest: punkt utan lease nekas; gammal lease nekas efter övertagande; ändrat krav gör punkten ogiltig; påstått
  delmål räknas inte; övertagande utan reservation nekas; samma familj som granskaren nekas när (a) kräver det.

### 6.3 När punkter sparas

Byggaren (molnexekveraren i `cloud/`) sparar en punkt efter varje grön delkontroll och före varje anrop som kan ta
slut på kvot, och alltid innan ett försök avslutas av tids- eller stegtaket. Punkten ersätter inte 251:s nästa
åtgärd på ordernivå; den gör att 251:s utredning eller ett kvotbyte kan fortsätta från rätt ställe. Det svarar mot
#603 §3 och §4.

## 7. Samspel med befintliga grindar

| Grind | Hur förslaget förhåller sig |
|---|---|
| Budgettak som DB-triggers (totaltaket 5 000 kr/mån, 252/255 och beslut 2026-11-08) | Varje byte och övertagande gör en ny reservation och passerar samma trigger. Nekas reservationen sker inget byte; uppdraget väntar och larmar. Inget nytt penningtak införs och inget befintligt ändras. Zeus egen drift och projektbudgetar hålls isär som förut. |
| Larmet om takten (500 kr/timme) | Oförändrat. Byten kan synas i takten; larmet stoppar inget. |
| Skyddet mot loopar och försöksgränser | Gäller oförändrat; hur ett kvotbyte räknas är beslut T4 (BK-C). |
| MODELLRUTT-1–7 | Bytet och granskarvalet sker bara inom verifierat tillgängliga routes och med motivering sparad (MODELLRUTT-2). |
| `DRIFT_JA.json` och `zeus-drift-godkand` | Varje migration går driftflödet: Supabase-gren, torrkörning, självtest, apply, kvitto. Klassaren (`scripts/drift_klassa.py`) avgör BK-A; C-listade delar kräver Tobias ja per migration. |
| DDL-vakten (253/314) | Oförändrad; körningar sker bara genom flödet. |
| Merge-vakt och ägarbeslut 2026-11-16 | Oförändrade. Förslaget ger ingen modell i Växeln rätt att merga till Zeus `main`. Merge av ändringarna sker enligt 2026-11-16: fristående Claude-granskare på exakt head, grön CI, inga blockerande fynd; C-listade filer kräver Tobias. |
| Nödstopp och paus | Ett uppdrag under nödstopp eller paus byter aldrig och tas aldrig över. |
| Projektisolering och nycklar i Vault | Byte sker bara till routes med nyckel i uppdragets egen arbetsyta. |

## 8. Klassning av den föreslagna ändringen (preliminär)

Slutlig klass sätts av klassaren och granskaren vid bygget; vid tvekan gäller den strängare.

| Del | Kvalitetsrisk | Mandatklass (preliminär) | Skäl |
|---|---|---|---|
| `zeus_kontrollpunkter` med funktioner och självtest | Medel–hög | BK-A om den följer befintligt skyddsmönster | ny tabell och nya funktioner (ROLLER.md: lågrisk) |
| `zeus_leverantorsbyte`, larm enligt 306-mönstret | Medel | BK-A | nya objekt; ändrar inga befintliga larm i 217 |
| Familjekolumn i registret | Medel | BK-A (ingen data skrivs över) | tillägg |
| Ändrat granskarval (187/199/276) och `zeus_granskningskrav` | Hög | BK-C | ändrar befintlig spärr och #681-beslutet |
| Kvotbyte i Växeln (`vaxel/`) | Hög | större jobb; BK-C där det rör skyddet mot loopar | ändrar routning och försöksräkning |
| Kontrollpunkter i molnexekveraren (`cloud/`) | Hög | större jobb | ändrar arbetaren |
| Push-kanal för larm | – | BK-C om ny nyckel eller nytt konto | nycklar och konton |

## 9. Etapp i genomförandeplanen och underlagsstatus

**Etapp:** främst **Etapp 1, bevisharness**: planens leverans är route-register, kostnadsledger och felinjektion
med bland annat budget- och kvotslut, och grinden kräver att upprepade fel ger *ett* sammanhållet kvitto. Stresstabellen
i genomförandeplanens avsnitt 7.1 (`docs/plan/GENOMFORANDEPLAN-2026-10-26.md`) kräver "fallback only to eligible route" med kvitto. Del (a) och övertagande vid avbrott är också
uttryckliga krav i **Etapp 3, vertikal skiva** ("builder and reviewer should be from different providers where the
verified paths support it"; omstartad worker får inte ge dubbla kvitton). Förslaget flyttar alltså Etapp 1:s grind
och förbereder Etapp 3:s.

**Underlag i dag: rött.** Bevis:

- PR #835 (öppen, Roadmapens läge 2026-11-15): "Etapp 0 och 1 har röd evidens, så skalregeln gäller", och
  "Nattens självtest har fallit fem nätter i rad"; molnet är av tills 315 är infört (väg A).
- `docs/zeus/LAGE.md` på main: K8 kräver tre gröna nätter i rad och inget sådant kvitto finns; "våg 0 återstår";
  Responses API-adapter för OpenAI saknas; provbänken (293, i drift) styr inte modellvalet
  (`zeus_routing`/`zeus_modell_godkannande` skrivs inte).
- `supabase/migrations/STATUS.json` på main: 282, 310 och 320 står under `ej_i_drift` (282 är enligt #835 i drift men
  inte rättad i filen, 320 har kvitto-PR #846 öppen), alltså är migrationsläget inte helt avstämt.

**Följd av skalregeln:** inga nya leverantörer eller agenter medan aktiv etapp är röd. Förslaget lägger inte till
någon leverantör, men bygget bör inte starta före Etapp 0:s grind om inte Tobias uttryckligen beställer det som
Etapp 1-arbete (T6).

## 10. Beslut som Tobias behöver ta

**Ägarbeslut 2026-11-16:** Tobias svarade "847 - Ja" på frågan om specifikationen och besluten T1–T7. Rekommendationen i
kolumnen längst till höger gäller därmed för T1–T7. Steg 2 (bygge) får starta i byggordningen i avsnitt 11; varje
migration går Supabase-gren → torrkörning → drift med eget drift-ja, och C-listade delar kräver Tobias ja per ändring.

| # | Fråga | Alternativ | Rekommendation |
|---|---|---|---|
| T1 | Från vilken kvalitetsrisk krävs granskare från annan leverantörsfamilj i Zeus egna byggen? | a) aldrig (som 276 i dag), b) hög och kritisk, c) medel och uppåt | b): skärper bara där risken är störst; låg/medel följer #681 |
| T2 | Ska en Växel-route från annan familj göra kompletterande läsgranskning av assistenternas större PR:er? | ja / nej | ja som komplement, aldrig ersättning eller blockerare; först efter att routen klarat provbänken |
| T3 | Ska automatiskt byte vid kvot/kredit slås på? | av (bara larm), på för kvot, på för kvot och kredit | på för kvot och kredit efter grönt nativeprov, strömbrytaren av vid införandet |
| T4 | Räknas ett kvot-/kreditbyte som "samma fel" i skyddet mot loopar? | ja / nej, men mot försöksgränserna | nej, men mot försöksgränserna och högst 2 byten per uppdrag (BK-C) |
| T5 | Ska larm nå dig utanför Kommandobryggan? | nej / e-post / annan kanal | börja med Kommandobryggan; push som separat beslut om behovet visar sig |
| T6 | När ska bygget (steg 2) starta? | nu som Etapp 1-arbete / efter Etapp 0:s grind | efter Etapp 0:s grind, med kontrollpunkterna (c) först eftersom (b) bygger på dem |
| T7 | Budget för bygget | inom totaltaket; nativeprov enligt stående ja (högst 50 kr per steg) | kostnaden för modeller och CI redovisas som faktisk/okänd per steg |

## 11. Föreslagen byggordning (efter godkännande)

1. (c) Kontrollpunkter: tabell, funktioner, självtest; sedan molnexekveraren sparar punkter. Ingen ändrad routning.
2. (b) Bytelogg och larm (306-mönstret); därefter kvotbytet i Växeln bakom strömbrytaren, med felinjektion
   (402, 429 med och utan återställningstid, osäker kostnad, alla routes slut).
3. (a) Familjekolumnen; därefter ändrat granskarval enligt T1.

Varje steg: egen gren och PR, fristående Claude-granskare på exakt head, grön CI, driftflödet med kvitto, `LAGE.md`
och #143 uppdaterade. Inget steg aktiverar något i produktion utan att strömbrytaren uttryckligen slås på.

## 12. Utanför denna specifikation

Ingen ändring av merge-vakten, `zeus-drift-godkand`, nödstoppet, totaltaket eller C-listan. Ingen ny leverantör.
Ingen lärd router. Ingen kod eller text från Parallix.
