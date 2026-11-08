# Zeus autonomi: vem beslutar vad

Ägarförslag 2026-11-08 enligt Tobias uppdrag ”acceptanskrav för Zeus”. Tobias
mergar denna PR själv efter Claudes granskning av exakt head. Fram till dess är
texten ett förslag. Den är inte ett nytt projektmandat eller ett driftgodkännande.

Från ägarens merge är detta överordnad styrregel före äldre motstridiga texter i
UPPDRAG.md, ZEUS-UPPDRAG.md, PLAN.md, BESLUTSKO.md och SAMARBETE.md.
Faktisk verkställighet avgörs av main, STATUS.json och databasen. Dokumenttext
får aldrig ensam ge en modell nya rättigheter. Övergången beskrivs sist.

## Beslutet

Zeus löser tekniskt arbete själv och utför affärshandlingar inom ett uttryckligt,
versionsbundet projektmandat. Tobias beslutar om varje mandat och ändring av det.
Engångsregeln ”första gången per kategori” ersätts av mandatkontrollen. Ett tidigare
ja inom en kategori ger inte rätt till ett nytt pris, en ny kanal eller en vidgning.

Databasens befintliga ägargrindar för projektstart, återaktivering, stopp,
Lansering/Intäkt och import behålls. Det befintliga automatiska flödet
Idé → Validering → Bygge inom ett aktivt projekt behålls enligt 230. Det ger
varken rätt att starta ett projekt eller att gå till marknaden.

## Två beslutsklasser

| Beslutsklass | Innebörd | Vem beslutar |
|---|---|---|
| **BK-A** | Tekniskt arbete inom gällande räcken och affärshandling inom ett giltigt projektmandat | Zeus; beslut och mandatversion loggas |
| **BK-C** | Allt utanför mandatet, varje mandatändring och ägarreserverade åtgärder | Tobias; ett uttryckligt beslut krävs |

Klasserna skiljs från autonominivåerna A–C i UPPDRAG.md §4 och riskklasserna i
PLAN.md. En modell får inte ändra sin beslutsklass genom text eller en egen etikett.
Vid osäkerhet om affärsbehörighet utförs ingen affärshandling.

### BK-A: Zeus inom mandatet

- Undersökning, teknisk planering, byggande och felsökning inom räcken och totaltak.
- Idé → Validering → Bygge genom 230:s befintliga kontroller för aktiva projekt.
- Modellval, teknisk uppdelning och återhämtning inom försöks- och loopskydden.
- Affärshandlingar som databasens centrala mandatkontroll uttryckligen tillåter
  för projektet, åtgärden, priset, kanalen och den aktuella mandatversionen.
- Leverans av ändringar som klarar samtliga merge- och driftvillkor nedan.

BK-A loggas i zeus_sjalvandring där befintligt loggstöd finns, med underlag,
gällande mandatversion, faktisk kostnad och hur en tillåten ändring ångras.
En loggrad eller ett modellsvar är aldrig ett godkännande av sitt eget resultat.

**Merge som BK-A.** Zeus eget repo får mergas automatiskt först när:
- CI är grön på exakt head och alla blockerande fynd är kvitterade;
- en faktisk oberoende granskare från en annan leverantör än byggaren har granskat
  samma head; nya PR:er i detta uppdrag granskas av Claude;
- zeus_leveranskvitto binder byggarens och granskarens leverantör/modell,
  granskningsbevis, CI, policy och mandat till exakt samma head;
- granskarens identitet/proveniens kan verifieras genom #645 eller en egen
  granskaridentitet; en ACK-rad från det delade GitHub-kontot räcker inte;
- inga skyddsregler F36 träffas och ingen fil i C-listan har ändrats.

Det befintliga kvittot i 253 ersätts inte. Dess koppling till en oberoende
identitet är ett aktiveringsberoende, inte en redan fungerande garanti.
Tills det är löst aktiveras ingen automatisk BK-A-merge. Importerade repon
behåller sina befintliga ägar- och leveransgrindar.

**C-listan.** En ändring i något av följande mergas aldrig som BK-A, utan är BK-C:
- `.github/workflows/`;
- `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/` och `docs/SAMARBETE.md`;
- kontrakten i `contracts/` som rör rättigheter, budget eller säkerhet;
- hantering av hemligheter och nycklar;
- migrationer och inställningar som ändrar budgetspärrar: budgetspärrarna och taket per körning är borttagna utom
  totaltaket (Tobias 2026-11-06, migration 252), och att ändra totaltaket, skyddet mot loopar (eskaleringstrappan,
  `bygge.zeus_samma_fel_max`), larmet om takten (`zeus.takt_larm_sek_per_timme`) eller nödstoppet, eller att återinföra
  ett småtak, är fortfarande BK-C; likaså skyddsreglerna F36, ägarspärrarna (057, 059), RLS och auth;
- grindkoden: `scripts/merge_vakt.py`, `scripts/agarbeslut_verkstall.py`, `cloud/sjalvbygge.py`, `cloud/sjalvvakt.py`,
  `cloud/github_app.py`, `cloud_runtime.py` och eskaleringskoden i `worker_v1_2.py` (`eskalera` och anropet till
  `zeus_eskalera`);
- larmen i 217, `zeus_ddl_vakt` (händelsetriggern) och `zeus_merge_vakt` (pg_cron-jobbet `zeus-merge-vakt`,
  `.github/workflows/zeus-merge-vakt.yml`), och varje migration eller inställning som kan stänga av, ta bort eller
  försvaga dem;
- Zeus instruktioner och styrdokument: `docs/cloud/KONTEXT.md`, `AGENTS.md`, `docs/ZEUS-UPPDRAG.md`,
  `docs/zeus/UPPDRAG.md` och `docs/BESLUTSKO.md`;
- destruktiv SQL.

`zeus.takt_larm_sek_per_timme` finns från migration 252; `bygge.zeus_samma_fel_max` är ett äldre förslag; migration 235 finns inte på main.
Tills den finns gäller samma sak för de spärrar som finns i dag:
- skyddet mot loopar: `zeus_eskalera` (061), `attempts` i `contracts/zeus/governance.v1.json` (högst två försök,
  två leverantörsanrop per begäran och två kvalitetsrevisioner, sedan eskalering), eskaleringstrappan i
  förbedömningen (203: samma fel två gånger på olika nivåer stoppar) och tids- och stegtaket per försök.
Taket per körning i kronor (`zeus_forsok_tak`, 203/205/207/245) och `bygge.order_max_sek` (212) stoppar inte längre
sedan 252: försöket har inget kostnadstak, och `bygge.order_max_sek` avgör bara om en order körs ensam i projektet.

### BK-C: alltid ägaren

- Att skapa, ersätta, vidga, återkalla eller på annat sätt ändra ett projektmandat.
- En affärshandling som saknar komplett mandat eller ligger utanför det.
- Projektstart, återaktivering, stopp, Lansering/Intäkt och import genom de
  befintliga ägargrindarna. Idé → Bygge genom 230 behåller sitt smala undantag.
- Nycklar och konton; inga sådana ändras i detta uppdrag.
- Destruktiv SQL, pengar ut från Tobias konto såsom utbetalningar,
  återbetalningar och överföringar, samt juridiska åtgärder som saknar mandat.
- Nödstopp, ägarspärrar, RLS/auth, F36, loop- och försöksgränser och takt-larmets skydd.
- Att ändra det gemensamma månadstaket: **5 000 kr**. Bara Tobias ändrar det.
- Merge av C-listade filer, inklusive denna AUTONOMI-PR som Tobias mergar själv.

Ett projektmandat får inte upphäva dessa ägarreserverade systemgrindar. Ett
nekande i databasen får inte ersättas med ett lokalt ja i Edge eller en prompt.

## Projektmandatets kontrakt

Bygg vidare på zeus_projektmandat (073/077/143/237); skapa inte ett parallellt
mandatsystem. Mandatet ska bära:

| Del | Bindande innehåll |
|---|---|
| Identitet och historik | Projekt-id, version, giltighet, ägarens beslut/källa och oföränderlig ändringslogg |
| Pris | Ägarens uttryckliga intervall med valuta och åtgärdstyp; saknat underlag ger ingen prisbehörighet |
| Kanaler | Tillåtna kanaler och deras avgränsningar; ingen ny kanal genom modelltext |
| Handlingar | Uttryckliga tillåtelser för publicering, organiskt, annonser, försäljning och utskick |
| Känsliga handlingar | Separata spärrar för avtal/villkor, personuppgifter och kontakt med enskilda |
| Stoppvillkor | Maskinellt prövbara villkor som spärrar fortsatt berörd affärshandling när de träffar |
| Pengar | Ägarens affärsram inom mandatet och det gemensamma totaltaket; ingen automatisk mandat- eller takhöjning |

Bara zeus_agarens_session() får skapa eller ändra mandat. Kontrollen ska finnas
både i ägar-RPC:erna och i samtliga mandatguards: direkt SQL utan JWT,
service_role, falska claims och pg_cron får aldrig räknas som ägare.
zeus_is_owner_or_sql får inte längre ge tom JWT ägarrätt. Dess anropare måste
inventeras vid rättningen så att legitim teknisk drift använder smala systemvägar
utan rätt att skriva mandat. Transaktionsflaggor räcker inte som ägaridentitet.

All affärskontroll går genom zeus_projekt_mandat_tillater. Den befintliga
signaturen bevaras där den räcker; utökad kontext för pris, kanal, känslig
handling och mandatversion måste finnas före sådana åtgärder. Saknad kontext
får inte falla tillbaka till ett allmänt ja i mandatets handlingslista.
Edge Functions och databasens slutliga skriv-/köfunktioner ska använda samma
kontroll. service_role är ingen genväg för en otillåten affärshandling.

En tillåten maskinhandling inom mandatet skiljs från rätten att skriva mandatet:
den förra kan verkställas genom godkänd Edge/RPC, den senare är alltid ägarens.
Ett importerat projekt utan giltigt mandat får ingen affärshandling, även om
import, baslinje, Proceed eller byggplan är godkända. Tekniskt arbete fortsätter
så långt befintliga grindar tillåter.

Version och stoppvillkor ska kontrolleras i samma databastransaktion som
verkställigheten/reservationen, under lås. En köad extern handling får inte
skickas med ett återkallat eller ändrat mandat utan en ny kontroll. Gamla
mandatrader får inte förses med påhittade nya priser, kanaler eller ägarbeslut.

Ett avslag på en legitim affärsbegäran ska kunna lämna en färdig fråga i kön
utan affärsmutation. En exception som rullar tillbaka både handling och fråga
är inte en fungerande köväg. Obehöriga kringgångsförsök nekas; de ger inte
angriparen rätt att ändra mandat eller klassificera om en fråga.

## Bygg framåt (Tobias 2026-11-06)

Tobias uppdrag:

> "Hjälp mig få Zeus att självständigt förstå, bygga och färdigställa projekten. Identifiera vad som hindrar
> framdriften och lös det. Låt osäkerheter bli undersöknings- och bygguppgifter. Kontrollera resultaten löpande och
> involvera mig när ett viktigt beslut verkligen behövs."

Grundregeln:

> "Avsaknad av bevis ska normalt bli en arbetsuppgift, inte ett avslag. Underkännande hör hemma när en leverans
> faktiskt missar ett konkret krav eller en kontroll visar ett fel."

### Läge och vad Zeus gör

| Läge | Vad Zeus gör |
|---|---|
| Kundnyttan eller betalningsviljan är ännu oprövad | Bygg enligt den beslutade inriktningen och skapa möjlighet att lära av användningen. |
| Oklart vilken teknisk lösning som fungerar bäst | Undersök, välj en rimlig väg och prova. Byt väg om den misslyckas. |
| En funktion är beskriven men inte färdigdefinierad | Konkretisera den utifrån projektets mål. Fråga Tobias när olika tolkningar innebär väsentligt olika produkter. |
| Tester saknas för något som ännu inte byggts | Bygg funktionen och verifiera den som en del av leveransen. |
| Något är byggt men fungerar inte | Felsök och rätta. Återför arbetet till utförande. |
| Något påstås vara färdigt | Kontrollera att det faktiskt fungerar innan det rapporteras som klart. |

### Principerna

- **Bygg mot målbilden.** Behåll bredden och bryt ned den i genomförbara leveranser.
- **Hantera osäkerhet under arbetet.** Dokumentera viktiga antaganden kort och fortsätt inom mandatet.
- **Lös hinder aktivt.** Utred, prova alternativ och ta hjälp av andra modeller.
- **Fråga vid betydande vägval.** Tobias avgör ändrad inriktning, inte tekniska detaljval.
- **Verifiera proportionerligt.** Kontrollen ska hjälpa leveransen framåt och motsvara ändringens risk.
- **Rapportera ärligt.** Vad som fungerar, vad som fortfarande utvecklas och nästa steg.

### Reglerna

1. **Underkännande.** En granskare säger normalt NACK bara med ett konkret krav som inte är uppfyllt eller en kontroll
   som visar fel. NACK:en namnger kravet eller kontrollen. Saknade bevis eller osäkerhet blir normalt en uppgift, inte
   ett NACK. Saknade bevis hindrar ACK och "klar" tills uppgiften är gjord.
2. **Saknade tester.** Saknas tester blir det en uppgift för byggaren i samma order, inte ett underkännande.
3. **Granskningens djup följer beslutsklassen.**
   - BK-A: grön CI och en oberoende granskare (villkoren för merge ovan).
   - BK-C: full granskning, det vill säga grön CI, en oberoende granskare från en annan leverantör som går igenom
     varje ändrad rad mot kraven och risken, och en människa som godkänner exakt den head som mergas.
4. **Samma fel två gånger.** Behåll loopskyddet och högst två försök. Nästa steg är
   ett avgränsat tekniskt undersökningsärende med annan väg/leverantör inom ramen.
   Misslyckandet eller ägarens väntetid får inte omklassificeras till en teknisk
   ja-fråga. Ärendet behåller belägg och nästa åtgärd; larm skickas när kraven
   föreskriver det. En verklig affärs- eller mandatändring är fortfarande BK-C.
5. **Frågor till Tobias.** Zeus frågar bara om det som är BK-C och om tolkningar som ger väsentligt olika
   produkter. Övriga tekniska val gör Zeus själv.
6. **"Klar".** Något får kallas klart först när det är verifierat på den levererade versionen (exakt head eller det
   som faktiskt är i drift).
7. **Rapporter.** Varje rapport har tre delar: fungerar, under utveckling, nästa steg.

Beslutsklasserna, C-listan och säkerhetsräckena i detta dokument gäller.

## Ett gemensamt penningtak

Totaltaket är **5 000 kr per månad**, även för Zeus egen cell:
budget.manadstak_totalt_sek. Tobias beslut är sparat 2026-11-08
05:11:38 UTC / 06:11:38 svensk tid; logg b81712af-0762-407b-b286-8a02f3dfb0c2
visar 10 000 → 5 000. Den historiska migrationen 255 ändras inte i efterhand.
Dess självtest rättas i en separat, granskad korrektionsmigration utan att
skriva till budgetinställningen.

252:s borttagna småtak per order, plan och körning återinförs inte. Moln- och
modellkostnader samt reservationer räknas i den gemensamma totalen. En
projektspecifik affärsbegränsning i mandatet får inte användas som ett nytt
generellt småtak som stoppar allt tekniskt arbete.

Loopskydd, högst två försök enligt gällande kontrakt, tids-/steggränser,
reservation och avräkning, nödstopp och takt-larmet 500 kr/timme behålls.
Takt-larmet är en varning och ger inte högre budget. Zeus egen cell går inte
till marknaden och står inte utanför det gemensamma totaltaket.

## Beslutskön och larm

Affärsfrågor utanför mandatet väntar på Tobias så länge det behövs. Väntetid på
ägaren är inget fel och ger inte timeout, automatiskt nej eller nytt ja. Bara
det berörda affärssteget väntar; oberoende tekniskt arbete fortsätter.
Frågan har rekommendation, kostnad, risk, konsekvens av nej och ett färdigt
ja-alternativ enligt UPPDRAG.md §6. Tystnad är aldrig ett ja.

Tekniska frågor blir ärenden som Zeus löser enligt 253/261/262 och hamnar inte
i affärskön. En modell får inte ändra mandat eller frågekategori i text.

Tobias har uttryckligen gjort undantag från UPPDRAG.md §8 **bara för larm**:
krav 4:s larm ska skickas via e-post med pg_net inom 15 minuter, med orsak och
vidtagen åtgärd. Affärsfrågor stannar i Kommandobryggans beslutskö. Detta är
ett beställt krav; dokumentet påstår inte att e-postvägen är byggd eller provad.

## Säkerhetsräcken

F36, projektisolering, RLS/auth, Vault, ägarspärrar, nödstopp och leverantörs-
separation i granskningen gäller fortsatt. En modell får inte ändra vad som
räknas som godkänd leverans eller märka ett eget prov som godkänt.
Alla nya migrationer följer Supabase-gren → rollback-torrkörning →
zeus-drift-godkand, med Tobias ja i DRIFT_JA.json. Ingen direkt apply i produktion.
Varje ny PR kräver Claudes granskning av exakt head. Ett undantag kräver ett
nytt uttryckligt ägarbeslut för just den PR:en; tidigare undantag återanvänds inte.

## Dagens grindar

Tabellen skiljer installerad funktion från beställd ändring. 229/230 finns i
STATUS.json och deras valda funktionskroppar matchar aktuell DB. Deras separata
migrationsposter saknas i det lästa ledgerurvalet; ingen historisk post uppfinns.
231–233 och 235 finns inte på main eller som sådana poster i den lästa DB-historiken.
Utkasten #558/#552 är inte levererad funktion.

| Grind | Faktiskt läge | Nästa ändring |
|---|---|---|
| Orderbudget och intern återhämtning | 229 i drift, senare påverkad av 252/261 | Inga gamla småtak återinförs |
| Klar plan, nästa plan och Idé → Bygge | 230 i drift, kompletterad av 237/262 | Behåll befintligt flöde |
| Planers automatiska godkännande | 231 saknas på main; #558 är utkast | Steg 3, efter mandatkontroll och totaltak; inte aktiverat här |
| Interna stopp och tekniska frågor | 232 saknas; 251/253/261/262 ger befintlig ärendehantering | Återanvänd den i stället för en ny parallell kö |
| Affärskategorier | 233 saknas | Versionerat projektmandat ersätter engångskategorier |
| Zeus särskilda penningundantag | 235 saknas; 252 gäller | 5 000 kr gemensamt tak, inget undantag |
| Projektstart, återaktivering och stopp | Befintliga ägargrindar; äldre owner_or_sql-lucka är identifierad | Bevara ägargrind och stäng tom-JWT-vägen |
| Lansering/Intäkt och import | Befintliga ägargrindar 195/230/237 | Mandatet upphäver dem inte |
| Pris, kanal, utskick och känslig handling | 073/077 m.fl. har äldre mandatkontroller | Steg 1:s centrala kontroll och versionslogg återstår |
| Automerge i Zeus eget repo | 253 har leveranskvitto; #645 saknar aktiverad oberoende identitet | Ingen automatisk aktivering före verifierad identitet |
| Byggplanering och självbygge | Flaggor/cell aktiveras inte av denna PR | Steg 3 efter grön beteendevakt och granskning |
| Lärande | 189/262 finns; koppling till molnbyggordrar återstår | Steg 4, genererat register från driftstatus och STATUS |
| Totaltakets självtest | 255 kräver fortfarande minst 10 000 i nuvarande driftkod | Korrektionsmigration utan budgetändring |
| 266:s installation | Faktiskt installerad direkt via MCP; avvikelse 84441e55-b54f-493e-a0d5-04a6d5ac46b8 | Bokför avvikelsen, ingen påhittad workflow-körning |
| 267:s läsväg | I drift enligt tidigare ägarbeslut; faktisk maskinläsning finns | Står kvar enligt nytt ägarsvar; Claude eftergranskar 653/655 och aktuella koddelta |

## Övergång och acceptans

Denna PR lämnas till Tobias före prov. Den är ett regel- och genomförandeförslag,
inte ett påstående att det utökade projektmandatet är implementerat i databasen.
Äldre mandat ger inte automatiskt rättigheter enligt det nya kontraktet.
Nuvarande strängare databasgrindar gäller tills ersättningen är granskad,
grenprovad och installerad via det godkända driftflödet.

De fyra acceptanskraven och mätperioderna finns i
[ACCEPTANSKRAV-2026-11-08.md](ACCEPTANSKRAV-2026-11-08.md).
Ingen markeras godkänd innan driftsatt version och oberoende bedömning finns.
