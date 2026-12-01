# Board OS — styrelsen driver portföljen

> **Underordnat [`docs/zeus/AUTONOMI.md`](zeus/AUTONOMI.md) från 2026-11-05.** Zeus beslutar själv om interna saker inom taken, även att starta och stoppa interna projekt (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B), och nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av projektens totaltak (2 500 kr/mån) kräver alltid en människa (BK-C). Zeus egen cell har inget penningtak (Tobias 2026-11-05, genomförs i migration 235). Det gäller före stycket nedan och resten av stadgan där de krockar.
>
> **Underordnat `docs/ZEUS-UPPDRAG.md` (2026-10-14, B11, historik där AUTONOMI.md säger annat).** Zeus är ett leveranssystem: uppdrag som Tobias beställt, idéer får föreslås och utredas inom budget, men inga egna projekt- eller byggstarter. Ett bygge kräver rådets utlåtande och Tobias uttryckliga godkännande. Hela Zeus har ett tak på 500 kr/mån. Där texten nedan säger annat är den historik och gäller inte.

*Ägarens kursändring 2026-09-16. Detta dokument är stadgan. Där den
krockar med äldre text i ROADMAP gäller detta, och den äldre texten är
markerad som ändrad — aldrig tyst motsagd.*

## Uppdraget

Bygga så mycket **verifierad** intäkt som möjligt åt ägaren, via Refraim
AB, lagligt och inom plattformarnas villkor.

## Doktrinen, ändrad

Tidigare: *"lär fritt, agera gatat"*.
Nu: **"lär fritt, agera gatat UTÅT"**.

Allt som stannar på maskinen är styrelsens: starta, pausa och döda
projekt, prioritera, dela ut uppdrag till Zeus-agenten, researcha,
bygga, skriva utkast, köra tester, logga beslut. Allt som lämnar
maskinen, binder ägaren eller rör pengar är hans klick.

## Vad styrelsen gör själv

- Genererar initiativ och idéer (Board OS-mötet: sex platser, debatt,
  omröstning, memo).
- Pausar och avslutar projekt. Interna projekt startas och återaktiveras av Zeus (BK-A, [AUTONOMI.md](zeus/AUTONOMI.md)); spärren i 059 tas bort i en migration i fas 1. Tills dess startar bara ägaren eller SQL ett projekt, och styrelsen föreslår med `board_idea`. Max 10 aktiva — databastrigger.
- Prioriterar, delar ut uppdrag (**max 12 per dag** — databastrigger).
- Veckovis portföljgenomgång: BUILD / CHANGE / WAIT / KILL per projekt
  med motivering, röster per plats och ordförandens syntes.

## Vad som kräver ägarens klick

Det som [AUTONOMI.md](zeus/AUTONOMI.md) lägger i BK-B och BK-C (ändrat 2026-11-05):
första gången per projekt och kategori för publicering, meddelanden till
nya mottagare, pris och betalning från kund, annonser, avtal och villkor,
personuppgifter, kontakt med en enskild person och större riktningsändring
av portföljen (BK-B); alltid för nycklar, konton, destruktiv SQL, pengar
ut från hans konto, juridik, nödstopp och projektens totaltak (BK-C).
Läggs i beslutskön med rekommendation, motivering, konsekvens av
tystnad och deadline. Interna utgifter inom taken är BK-A.

**Obesvarat är aldrig godkänt** (gäller frågor i BK-B och BK-C). Databasen vägrar dessutom styrelsen
(service_role) att sätta en begäran till godkänd eller avslagen — bara
en inloggad ägare kan det.

## Pengar — hur det faktiskt ligger till

Zeus samlade månadstak är 500 kr enligt ägarbeslut 2026-10-12 (ZEUS-UPPDRAG v1.1). Projekt-/uppdragsbudget sätts av Tobias och har standard 0 kr; summan får högst vara 500 kr. Det äldre styrelsemandatet ersätts där det krockar med uppdragsnoten.
**Två saker gör att inga pengar rör sig i dag, och det är avsiktligt:**

1. `safety_v2` blockerar kortuppgifter, lösenord och OTP *outright* —
   BLOCKED, inte ens godkännbart på distans.
2. Ett köp kräver konto och villkor, vilket är ägarens grind.

Därför (ägarens beslut 2026-09-16): **liggaren byggs fullt ut, men
styrelsen kan bara FÖRESLÅ köp.** Varje förslag hamnar i beslutskön med
belopp, syfte och leverantör, och bokförs först när ägaren godkänner.
Kortinmatning förblir blockerad även då.

**API-kostnaden räknas i samma tak** (ägarens beslut): det är den enda
utgift styrelsen kan driva upp på egen hand. Räknades den inte vore
taket kosmetiskt. När månadstaket (500 kr för hela Zeus) nås stoppas både köp och styrelsecykler
(`budget_gated` på schemat) till nästa månadsskifte.

## Hårda gränser som inte kan röstas bort

- Lagligt och inom plattformarnas villkor. Skatter och bokföring sköts
  korrekt — men **Zeus kan inte bokföra eller deklarera**; den flaggar
  skyldigheter, ägaren utför dem.
- Ingen spam, inga falska recensioner, ingen vilseledning, ingen
  imitation av personer eller företag. Platserna är roller — styrelsen
  talar aldrig som en verklig människa.
- Moralisk gråzon ⇒ WAIT, och frågan hamnar i ägarens kö.
- Styrelsen kan inte ändra sina egna grindar, budgettak eller
  projekttak. Taken ligger som **databastriggers**, inte som applogik:
  workern kör med service_role och går förbi RLS, så ett tak i Python
  hade varit en rekommendation. Migrationsmappen ligger dessutom i
  `AGENT_CORE_MARKERS` — agenten kan inte skriva till filerna som håller
  taken.
- **Värdena är data (Tobias beslut 2026-10-12, migration 044).** Taken och
  trappans steg ligger i `zeus_installningar` (`boardos.*`, `trappa.*`) och
  ändras bara av ägaren i Kommandobryggan. Varje ändring loggas och kan
  ångras. Spärren `zeus_styrning_guard` stoppar agenter (service_role), så
  styrelsen kan fortfarande inte ändra sina egna tak.
- Styrning är data, inte behörighet (samma regel som i cockpiten).

## Den nya risken, och vad som bär den

Styrelsen skriver sina egna uppdrag. Webbresearch är opålitlig indata,
så en förgiftad premiss blir inte ett dåligt uppdrag utan en styrelse
som fortsätter agera på den. Tre saker bär risken:

1. Styrelsen får **inte** formulera fria mål. Den väljer en typ
   (research, värdering, utkast, bygge, test) och beskriver arbetet;
   workern komponerar målet med de hårda gränserna inbakade.
2. Dagstaket (12 uppdrag från start, `boardos.styrelseuppdrag_per_dygn`) begränsar skadan innan någon hinner titta.
3. Nödstoppen och budgetgrinden stoppar allt, när som helst.

## Intäktstrappan (ägarens tillägg 2026-09-16)

Styrelsen använder trappan för att avgöra vilka förslag den får lämna. Zeus leveransmål står i [uppdraget](zeus/UPPDRAG.md). Trappans mått är **verifierad
nettovinst per kalendermånad** = verifierade intäkter, minus avgifter och
moms som inte är våra, minus alla kostnader (API + godkända köp).
Antagna intäkter räknas aldrig.

| Steg | Krav | Låser upp |
|---|---|---|
| 1 | Första verifierade kronan (ambition: inom 60 dagar efter att betalkontot finns) | Plats 4 i portföljen |
| 2 | 5 000 kr/mån | Styrelsen får FÖRESLÅ mandatnivå 2 (publicera i godkända kanaler) |
| 3 | 25 000 kr/mån | Styrelsen får FÖRESLÅ mandatnivå 3 (återinvestering) |
| 4 | 50 000 kr/mån | Styrelsen får FÖRESLÅ omprövning av budgettaket |
| 5 | 75 000 kr/mån (tröskel för styrelsens förslag) | Styrelsen föreslår kvartalsmål, ägaren godkänner |

Stegen följer planens grindar (Tobias beslut 2026-10-12; steg 4 var
tidigare 100 000 kr). Beloppen ligger i `trappa.steg2_sek` till
`trappa.steg5_sek` och måste öka strikt.

- Ett steg räknas som nått när målet hållit en **hel kalendermånad**.
- Faller nettot under steget **två månader i rad** går trappan ner ett
  steg, och det steget låste upp låses igen. Steg 1 är historiskt och kan
  inte förloras.
- Trappan låser upp **förslag, inte befogenheter**. Mandatnivåer och
  budgettak ändras bara av ägaren, i Kommandobryggan (loggat, kan ångras). Stegkraven läggs
  ovanpå mandattrappans krav — de ersätter dem inte.
- Tiderna är ambitioner, inte prognoser. Inga fasta tidsmål efter steg 1.
- Vid varje nytt steg lämnar styrelsen en prognos (när nästa steg nås,
  vilka projekt bär det, vad det kostar). Den sparas och följs upp i
  träffsäkerheten — det är så ägaren ser om prognoserna går att lita på.

**Platser:** 3 öppna från start. En ny plats öppnas för varje projekt som
får sin första verifierade intäkt, upp till taket 10. Båda talen ligger i
`boardos.platser_fran_start` och `boardos.platser_max`; platslogiken är en
databasfunktion, inte gränssnitt.

**Momsförbehåll:** tills en merchant of record är inkopplad kan Zeus inte
räkna moms rätt. Nettot märks därför "före momsjustering" i dashboarden i
stället för att låtsas att skattesidan är hanterad.

## Betalning — Stripe med flera konton

Stripe kräver separata konton för projekt och webbplatser som drivs
oberoende av varandra, även under samma juridiska person. Intäktsinläsningen
är därför byggd för **flera konton** från början.

- **Registret lagrar aldrig en nyckel.** `board_stripe_accounts` håller
  bara *namnet* på miljövariabeln (t.ex. `STRIPE_KEY_REFRAIM_MAIN`);
  workern läser värdet ur `.env` på PC:n. Ett databasvillkor avvisar
  dessutom allt som ser ut som en nyckel (`rk_`, `sk_`, `pk_`), så en
  klistrad nyckel kan inte hamna där av misstag.
- **Ett oregistrerat konto är oåtkomligt av konstruktion.** Zeus räknar
  aldrig upp konton; finns ingen registrerad nyckel finns ingen väg in.
  Ägarens befintliga, orelaterade konto kan alltså varken läsas eller
  röras.
- Ett projekt kan peka på ett eget konto. Delar flera produkter konto
  gäller projekt-id i Stripe-metadata; otaggade betalningar hamnar i
  "Otilldelat" och flaggas.
- **Styrelsen skapar aldrig ett Stripe-konto.** Behöver ett projekt eget
  konto (eget varumärke, egen webbplats) blir det en "stöd"-punkt i
  ägarens kö — han skapar det.
- Nettot räknas från balance transactions (efter Stripe-avgifter,
  Managed Payments-avgift och innehållen moms), aldrig från listpris.
- **Dispute- och återbetalningsspärr** (ägarens godkända värden, rullande
  30 dagar, per konto OCH per projekt): dispute varning 0,3 % / spärr
  0,6 %; återbetalning varning 5 % / spärr 10 %. Vid spärr pausas
  projektets försäljning och ärendet hamnar i ägarens kö. Kontot delas av
  alla projekt — ett projekt får aldrig riskera de andra.
- Allt byggs mot **sandbox** först. Inget räknas som verifierad intäkt
  förrän ett registrerat konto stämt av.

### Kontona (2026-09-16)

| Konto | Id | Status |
|---|---|---|
| Refraim AB (Refraim) | `acct_1UGN2QJ3BfCmFQCa` | Registrerat, sandbox. Nyckel: `STRIPE_KEY_REFRAIM_MAIN` |
| Buymeacoffee | `acct_1TxqHMJXN4oqaVby` | **SPÄRRAT** i `board_stripe_denylist` — hör till något annat |

Spärren är en trigger, inte en regel: det spärrade kontot kan varken
registreras, uppdateras in i registret, eller nås. Listan ändras bara av
ägaren, i en migration — den har medvetet ingen skrivpolicy i admin.

### Managed Payments

Stripes installationsguide väntar på "första produkt" och val av kassa.
Den slutförs **först** när styrelsen lagt ett riktigt produktförslag och
ägaren godkänt det. **Inga platshållarprodukter i live.** Zeus kan för
övrigt inte skapa produkter alls: nyckel B (catalog-write) skapas inte
förrän mandatnivå 2 är nådd och ägaren godkänt den.

### Hur nyckeln verifieras

Vid första avstämningen kontrollerar Zeus två saker och rapporterar i
beslutskön: att **läsning fungerar** (`GET /v1/balance_transactions`
ska ge 200) och att nyckeln **inte kan skriva** (ett ofarligt
`POST /v1/products` ska nekas med behörighetsfel). Går skrivförsöket
igenom är nyckeln för bred — inläsningen pausas och ägaren får ett
ärende. **Skrivtestet körs bara i sandbox**: ett lyckat skrivförsök i
live skulle skapa en riktig produkt, och det är precis vad regeln om
inga platshållarprodukter förbjuder.

## Stale kod stoppar inte mitt i ett varv

Workern annonserar sina förmågor när den startar (`agent_workers.capabilities`).
Ett schema kan kräva en förmåga; saknas den skapas uppdraget helt enkelt
inte — och `last_run_on` stämplas INTE, så körningen startar av sig själv
vid nästa tick efter omstarten. Styrelsecykeln, veckomemot och
handkontrollen kräver `board`. Admin visar vad som väntar. Det är
skillnaden mellan att avbryta rent och att misslyckas halvvägs.

## Mätning

Huvudmåttet är **verifierad** nettointäkt. Intäkt räknas som verifierad
bara med en namngiven riktig källa (betalning, utbetalning, bankexport)
— ett databasvillkor, inte en vädjan. Antagen intäkt visas separat och
summeras aldrig in.

Varje fasbyte sparar styrelsens prognos (intäkt, kostnad, dagar till
mål). Dashboarden jämför prognos med utfall, visar hur många mål som
nåddes i tid och vilka platser som oftast hade rätt — heuristiskt, med
litet underlag, och rakt även när siffrorna är dåliga. Syftet är att
ägaren ska kunna avgöra om styrelsen förtjänar mer mandat.
