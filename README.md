# Project Zeus

> **Överordnad styrregel: [AUTONOMI.md](docs/zeus/AUTONOMI.md), gäller från 2026-11-05.** Zeus beslutar själv om interna saker inom taken (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av projektens totaltak kräver alltid en människa (BK-C). Zeus egen cell ligger under totaltaket tills Tobias beslutar annat. Inga småtak för något projekt (Tobias 2026-11-06, migration 252, i drift sedan 2026-11-07): totaltaket, 5 000 kr i månaden (ägarbeslut 2026-11-08), är det enda penningtaket.
>
> **Styrande uppdrag: [Zeus v2.0](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md), gäller från 2026-10-16.** Vid motstridiga äldre beskrivningar gäller uppdragets senaste version, och AUTONOMI.md före båda.

Zeus tar en idé hela vägen till produkt, marknadsföring och försäljning. Systemet hittar och utreder idéer och startar interna projekt och byggen själv efter analysen. Tobias ja krävs första gången ett projekt involverar andra människor.

## Läget just nu

Projektens läge i kedjan står i [`docs/zeus/KEDJELAGE.md`](docs/zeus/KEDJELAGE.md), och vilka migrationer som körs i drift står i [`supabase/migrations/STATUS.json`](supabase/migrations/STATUS.json). En PR som ändrar vad som körs uppdaterar fortfarande det här avsnittet (Tobias 2026-10-30, docs/PLAN.md i Carneteg/Zeus-private). Äldre notiser ligger i [arkivet](docs/zeus/arkiv/README-NOTISER-2026-11.md).

Vem som gör vad står i [`docs/zeus/ROLLER.md`](docs/zeus/ROLLER.md), och arbetsreglerna i [`AGENTS.md`](AGENTS.md).

## Från idé till försäljning

1. **Idéer:** veckovis idébevakning, daglig GitHub-bevakning och Tobias egna förslag. Under Idéer → Ny idé frågar Zeus ut en egen idé, en fråga i taget och högst åtta, och sammanfattar den innan Tobias skickar den till analys. Underlaget ska beskriva problem, målgrupp, belagd efterfrågan, konkurrens, intäktsmodell, kostnad, risker och stoppvillkor.
2. **Analys:** alla aktiva rådsskills, sedan Domaren och sist The board. En rekommendation är aldrig ett godkännande.
3. **Beslut:** Zeus beslutar om interna starter, budget inom taken och mandat (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B).
4. **Genomförande:** inom godkänd budget och mandat bygger och publicerar Zeus produkten, marknadsför, säljer, tar betalt och svarar kunder. Kalla B2B-utskick kräver även granskning av första omgången enligt uppdraget.
5. **Uppföljning:** varje projekt rapporterar mot budget och stoppvillkor. Zeus stoppar ett internt projekt själv och loggar beslutet.

**Modellväxeln är en kärnfunktion:** modellval ska väga kvalitet, faktisk kostnad och tid per uppgift. Betalda modellsteg ska gå genom samma budgetkontroll och loggning.

**Budget:** totaltaket för all förbrukning är **5 000 kr i månaden** (`budget.manadstak_totalt_sek`; Tobias 2026-11-08: ”Ändra budget permanent till 5000”). Värdet är sparat i produktion 2026-11-08 05:11:38 UTC och återläst som 5000. Ändringslogg b81712af-0762-407b-b286-8a02f3dfb0c2 visar 10 000 → 5 000. Det ersätter både äldre chattinstruktioners 500 kr och 255:s tidigare 10 000 kr; inga övriga skyddsregler ändras. Sedan migration 252 kom i drift 2026-11-07 är totaltaket det enda penningtaket i databasen, även för molnkörningar och Zeus egen cell: taken per order, plan, cell och körning, uppdragets och arbetsytans budget i växeln, modellernas månadstak och budgetfrågorna stoppar inte längre, och `vaxel.manadstak_sek` och `moln.tak_sek_per_manad` är bara information. Kvar är skyddet mot loopar, takt-larmet 500 kr i timmen (`zeus.takt_larm_sek_per_timme`, bara ett meddelande) och nödstoppet. Tobias ramar 2026-11-07: Codex-ordrarna #603 och #610 har tillsammans en egen ram på högst **2 500 kr**, och den första piloten, i projektet Polymorphic, högst cirka **300 kr**; båda ryms under totaltaket. Zeus höjer en budget själv bara inom cellens och planens ram; totaltaket höjer bara Tobias (AUTONOMI.md).

**Mandat:** efter godkännandet arbetar Zeus utan upprepade frågor inom omfattning, budget och mandat. Nya konton och domäner skapar Tobias, och första avtalet per projekt kräver hans ja. Ändringar i Zeus egen kod mergas enligt BK-A i AUTONOMI.md; ändringar i Zeus regler kräver hans klick. Produktkod får publiceras inom projektets mandat; den första publiceringen följer AUTONOMI.md, ändringen 2026-11-25. Nödstopp, databasspärrar, projektisolering, Vault och SQL-villkoret i uppdraget gäller fortsatt. Mergade migrationer som inte tar bort eller skriver över data får installeras utan nytt ja efter torrkörning och kontroller (uppdraget, "Driftsättning av mergade migrationer").

**Repot är publikt sedan 2026-12-09 och förblir publikt (ägarbeslut 2026-12-10 i
[AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)).** Dela aldrig nycklar och skriv inga nya
affärsuppgifter här. Affärsdokumenten (ägarbeslut, uppdraget, idékön, planer och research)
ligger sedan 2026-12-12 i det privata repot `Carneteg/Zeus-private`. Proven läser dem via
`tests/privat/` (körs isolerat i workflowen zeus-privat-prov), och CI checkar ut repot med hemligheten `ZEUS_PRIVAT_TOKEN`. Inget innehåll härifrån
kopieras till ett annat projekts repo.

## De tre lagren

| Lager | Vad | Var |
|---|---|---|
| **Händerna** | Agenten: filer, terminal, webbläsare, webben — bakom en semantisk säkerhetsgrind. Ingen skärm, inget skrivbord | `desktop_agent_v1_2.py`, `safety_v2.py`, `browser_controller.py` |
| **Styrningen** | Idéanalys, ägarens budget och mandat, projekt- och leveransgrindar; spärrarna ligger i databasen | `supabase/migrations/`, `worker_v1_2.py`, [`docs/ZEUS-UPPDRAG.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md) (i Carneteg/Zeus-private) |
| **Mätningen** | Faktiska kostnader, verifierade intäkter, leveranser och veckorapporter mot budget och stoppvillkor | `supabase/migrations/`, `sites-admin/index.html` |

## Layout

| Path | Syfte |
|---|---|
| `desktop_agent_v1_2.py` | Agentloopen (OBSERVE→REASON→ACT→VERIFY), verktyg, verifiering och live-styrning |
| `safety_v2.py` | Semantisk säkerhetsgrind: GREEN / RED (kräver godkännande) / BLOCKED (aldrig, inte ens med godkännande) |
| `worker_v1_2.py` | Hämtar uppdrag ur Supabase, kör agenten, relayar godkännanden, rapporterar kostnad och förmågor |
| `browser_controller.py` | Persistent Chromium (Playwright), text-/etikettbaserad interaktion |
| `sites-admin/index.html` | Kommandobryggan, ägarens adminyta på Vercel från main (`https://project-zeus-sites-admin.vercel.app`): portfölj, beslutskö, cockpit, rapporter, scheman, godkännanden. Codex fördelar filägarskapet i reservationsfilen; äldre Claude-ägarskap är historik |
| `admin/index.html` | Den gamla Vercel-adminen, samma funktioner. Låses när Kommandobryggan klarar allt |
| `docs/SAMARBETE.md` | Hur parterna arbetar ihop: överlämning, samordning, modellval, drift och grindar |
| `ship/` | Tidigare publiceringsyta. Produktpublicering enligt v2.0 beskrivs i `docs/projekt/INSTALLATION.md`; Zeus-repot är publikt (ägarbeslut 2026-12-10) |
| `supabase/migrations/` | Hela kontrollplanet som SQL — taken och spärrarna bor här, inte i Python |
| `tests/` | `python -m unittest discover tests` |
| `archive/v1.0-v1.1/` | Frysta kontrollpunkter (v0.19, v1.0-agenten, `safety.py`, v1.1-workern, v1.1-handoffen). Historik — körs inte |

## Boka migrationsnummer från 533

1. Hämta aktuell main. Kör `python3 scripts/reservera_migration.py` för ett förslag som även ser andra grenars lås. Ett förslag är ingen bokning.
2. Lägg reservationsraden i `docs/zeus/reservationer/migrationer/NNN.json` med rätt nummer, ägare, gren, syfte, status `reserverad` och `pr: null`. Pusha den på den egna bygggrenen före SQL.
3. Kör `python3 scripts/reservera_migration.py NNN` vid just den committen (Git med skrivåtkomst över HTTPS till Project-Zeus). Fortsätt först efter bekräftelse. Två samtidiga anspråk kan inte båda skapa samma lås. Vid osäkert svar, kontrollera samma version igen. Om någon annan hann före: välj nytt förslag och rätta den egna, ej mergade raden innan SQL skrivs.
4. Låset är en beständig pekare `reservationer/migrationer/NNN` till reservationscommiten. Flytta, merga eller radera aldrig den grenen. Fortsätt arbetet på bygggrenen. PR-provet jämför nya nummer med låsens ägare och gren. Detta är samordning inom samma repo, inte ett behörighetsskydd. Äldre reservationer följer tidigare regler.

## Köra

Byggkvittot är avstängt som standard. Först efter installation av 535 kan projektbygget
aktivera det med `ZEUS_BYGGKVITTO_535=1` i körmiljön. Efter byggarens första svar
med innehåll kan kvittot visa vilka planeringsråd som nådde ordermålet
ordagrant. Ett uteblivet kvitto betyder att överföringen är okänd.

Zeus kör i molnet sedan 2026-10-28 (migration 172): svepet i databasen begär en
GitHub Actions-körning (`zeus-cloud-run.yml`) för nästa uppdrag, och körningen
använder alltid koden på `main`. Ingen dator behöver vara på. PC-workerns
startfiler (`start-worker.bat` och liknande) togs bort 2026-10-29.

Nödstopp: slå av `exekverare.molnet` eller använd nödstoppet i Kommandobryggan.

För utveckling kan workern köras lokalt med `python worker_v1_2.py` och en `.env`
bredvid filen (aldrig mot drift samtidigt som molnet är på: en exekverare åt gången).

Full genomgång: `OPERATIONS.md`.

Migrationer i drift: den utsedda operatören startar `zeus-drift-godkand.yml` med numret inom befintligt mandat; turordningen står på #1243. Det körs bara om numret står i
`supabase/migrations/DRIFT_JA.json` (Tobias ja per migration), från main, och ingen väntar på ett godkännande i
GitHub. Därefter torrkörning, apply, kontroller och kvitto-PR:
[`docs/zeus/DRIFT.md`](docs/zeus/DRIFT.md).

Teardown av en referenstjänst (från 2026-12-21, bara för hand): `scripts/teardown.py` läser en publik adress i en
webbläsare och sparar skärmbilder och nätverksanrop privat, aldrig i repot och inte i Actions. Regler och arbetsgång:
[`docs/zeus/TEARDOWN.md`](docs/zeus/TEARDOWN.md).

Provkörning av en byggplan (från 2026-12-22, bara för hand): `scripts/provkor_plan.py` prövar alla delar mot
spärrarna innan något byggs och ger en samlad lista. Den rapporterar bara och är ingen spärr:
[`docs/zeus/PROVKORNING.md`](docs/zeus/PROVKORNING.md).

**Provarloopen (514)** är på sedan 2026-12-29 (`provarloop.aktiv`, Tobias ja) och provar varje publicerad del innan den godkänns. `zeus-provarloop-prov.yml` startas för hand från main och provar den på rökprovets
sandlåda utan att ändra inställningen, se [KRAVPROV.md](docs/zeus/KRAVPROV.md).

**Bevis per orderrad (Z019):** granskaren pekar för varje rad i orderns Klart när ut provfilen som visar raden. Efter mergen kör
`cloud/kravbevis.py` filen i en engångskopia av den granskade versionen, om den mergade har samma innehåll. Grönt prov blir markören
`zeus-bevis-k<n>` i leveranskvittot, som QA-rollen (415) läser. Bevisen stoppar eller godkänner aldrig en del.
Migration 541 (ej i drift) förklarar markören i QA-rollens instruktion.

## Doktrin och dokument

- `docs/zeus/AUTONOMI.md` — överordnad styrregel: beslutsklasserna BK-A, BK-B och BK-C, vad som når beslutskön och vilka grindar som ändras i 229–233
- `docs/BESLUTSKO.md` — beslutskön; från migration 253 får den bara affärsbeslut och ägaråtgärder, och tekniska händelser blir ärenden (`zeus_arende`) med rutinmandatet (`zeus_mandat`) och leveranskvittot (`zeus_leveranskvitto`)
- [`docs/BOARD_OS.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/BOARD_OS.md) (i Carneteg/Zeus-private) — styrelsens stadga: mandat, grindar, tak, trappa, Stripe
- `docs/LESSONS.md` — bindande arbets- och säkerhetsregler, läses före varje uppdrag
- `docs/LESSONS-LOGG.md` — daterade lärdomar, söks vid behov
- `docs/ROADMAP.md` — vision och säkerhetscharter

## Status och nästa steg

Skilj alltid mellan kod på `main`, genomförda migrationer, aktiv worker och verifierad leverans. Den här README:n är inte en realtidskontroll av driften och garanterar inte intäkter.

- Överordnad styrregel för vem som beslutar: `docs/zeus/AUTONOMI.md`.
- Styrande mål och mandat: [`docs/ZEUS-UPPDRAG.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md) (i Carneteg/Zeus-private).
- Installation av projektbygge, publicering och försäljning: `docs/projekt/INSTALLATION.md`.
- **Polymorphic — Zeus äger bygget (pausat i `zeus_projekt_status` enligt KEDJELAGE.md, avläst 2026-12-10):** Zeus skall läsa och följa [`docs/projekt/polymorphic/`](docs/projekt/polymorphic/) varje gång (CLAUDE.md, `dna-schema.ts` v2.0.0, masterfiler). DNA-baslinje P1–P3 ligger där. MVP byggs inte i Hercules. Full produktstart väntar Tobias ja (IDEKO 25).
- Projektvyns kontrakt: `docs/specs/PROJEKTVY.md`.
- Modellroller, bygg-/granskningsloop och isolerade projektceller: [`docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md`](docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md).
- Vad Zeus kan, nivå för nivå (beskrivet, kodat, testat lokalt, i drift, verifierat i drift): [`docs/KAPACITETSREGISTER.md`](docs/KAPACITETSREGISTER.md).
- Förbättringsprogrammet och dess status: [`docs/build-orders/INDEX.md`](docs/build-orders/INDEX.md).
- Vilka migrationer som är körda i drift: [`supabase/migrations/STATUS.json`](supabase/migrations/STATUS.json).
- Samarbete och överlämningar: [`docs/SAMARBETE.md`](docs/SAMARBETE.md) och [`docs/zeus/overlamning/`](docs/zeus/overlamning/README.md). Kontrollera driften separat.
- GitHub-referenser ska bedömas efter bidrag till godkänd leverans och försäljning, kostnad, driftbörda, licens och överlapp med befintlig kod. Nedladdad kod är inte en verifierad integration.

## Kommandobryggans meny (v3)

Toppmenyn har tre val: Idag, Projekt och Zeus. Till höger ligger Under huven och Stoppa Zeus, som är
samma nödstopp som under Drift. Under huven samlar allt tekniskt i nio områden med ett sökfält. Mörkt är standard; ljust eller Följ systemet väljs under Inställningar. Fråga Zeus och
Logga ut ligger i sidfoten.

Idag visar besluten som kort. Ägarfrågor, produktförslag, agentens godkännanden och eskaleringar besvaras med
Ja eller Nej på kortet, med samma spärrar som tidigare i Beslutskön, och bygggodkännanden i ett formulär på kortet. Svaret skickas efter tio sekunder och kan ångras
till dess; lämnas sidan skickas det direkt. Inte nu fäller ihop kortet till nästa dag i den webbläsaren, och
beslutet räknas fortfarande. En ändring i databasen besvaras också med Ja eller Nej på kortet,
när den har en förklaring i `docs/zeus/driftfragor/` (se [DRIFT.md](docs/zeus/DRIFT.md#ja-och-nej-i-kommandobryggan)). Utan förklaring har kortet inga
svarsknappar och hänvisar till chatten med Claude. Numret står alltid i rubriken. Till höger står fel som
lagas, månadens AI-kostnad och projekten. Frågor som Zeus sköter själv, till exempel skyddade merger, ligger hopfällda
under besluten och går att besvara. Larm besvaras ett i taget; Ja till alla larm finns inte på Idag. Ägaren beslutade detta 2026-12-24 (Zeus-private #26).

Projekt visar varje aktivt projekt med steg, nästa steg och vem det väntar på, och pausade projekt med
Återuppta. Projektsidan visar besluten först, sedan vad som händer nu, vad som kommer, vad som är byggt och de
senaste händelserna. Bredvid står målet, vad Zeus aldrig får göra och månadens AI-kostnad. Där kan ägaren pausa
projektet, skicka en ändring och skriva om målet. Den tidigare projektsidan ligger under Projektets teknik som
Underlag. Projekt importeras under Projektens teknik.

Zeus (`#zeus-nu`) har ett cirkeldiagram med tre lägen: AI-modeller (när de senast användes, klara anrop och
kostnad de senaste sju dagarna), Projekt (vilket steg de är i) och Roller (de som varit aktiva de senaste sju
dagarna). Puls visas bara när något arbetar. Under diagrammet står det som kommer härnäst och ett fält för att
beställa eller fråga. Skicka sänder inget förrän ägaren har valt vilket det är. Den tidigare sidan (`#cockpit`)
heter Arbetsläget och ligger under Bygge och granskning.

Under Bygge och granskning ligger Bygguppdrag (`#bygguppdrag`): beställningarnas förlopp, funktionsbeställningar,
öppna ändringar, vem som gör vad, det som byggs i projekten och Säg till Codex. Hela planen (`#planer`) ligger under
Planer och Ärenden (`#arenden`), det Zeus och assistenterna hanterar utan ägaren, under Prov och vakter. Kostnader
visar också nettovinsten mot nästa mål och projektens budget. Notiserna slås på under Inställningar.

Gömda sidor: Hem, Zeus just nu, Agenter, Så funkar Zeus, Alla projekt, Portföljen, Byggkarta, Roadmap och byggare,
Beslutskön och Väntar på dig. De gamla adresserna öppnar den nya platsen (`GOMDA` i `10-rutter.js`). En gömd sida går
att öppna med `#gammal/` före adressen, till exempel `#gammal/hem`, tills koden raderas tidigast två veckor efter att
ändringen är publicerad. Projektets Agent-flik byggdes aldrig och är borttagen.

