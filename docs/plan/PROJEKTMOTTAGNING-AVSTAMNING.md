# Projektmottagning: avstämning mot det som finns

**Datum:** 2026-11-02
**Underlag:** förslaget om projektmottagning (A GitHub-import, B filuppladdning, C kontextmall, D frågeregler, E synlighet).
**Källa för drift:** `supabase/migrations/STATUS.json`. Alla migrationer 033–205 utom 039, 126 och 128–132 står under `i_drift`. 206 (PR #431, gren `claude/projektpuls`) och 207 (PR #433, gren `claude/tidsestimat`) är inte mergade och inte i drift.
**Ingen kod eller migration ändras av det här dokumentet.**

**Rekommendation:** bygg inte en ny mottagning från grunden. Det mesta av C, D och E finns redan i drift. Det som saknas är A steg 1–4 (att ta emot ett befintligt repo) och B:s kunskapssortering. Börja med lucka 1–3 i listan sist.
**Varför:** 185–205 ger redan byggplan, eget repo, modellval, molnkö, beslutskö, stoppvakt och fasgrind. Ett nytt parallellt flöde skulle dubblera styrningen och skapa två sanningar.

Status: **Finns i drift** = migration i `i_drift` eller kod på main som körs. **Finns delvis** = en del finns, resten saknas. **Saknas** = inget i repo eller drift.
Storlek: S = en migration eller fil, M = migration + UI + test, L = flera PR:er.

## Motsägelser att lösa först

| Motsägelse | Belägg | Rekommendation |
|---|---|---|
| Förslaget räknar med 500 kr/mån i total modellbudget. Drift har 2 500 kr. | 177 `budget.manadstak_totalt_sek` 500 → 2 500 (zeus 1 500, projekt 1 000), Tobias beslut 2026-10-29; bekräftat i 192:s huvud (2026-11-01). Kommentaren på `zeus_projektmandat` (073) säger fortfarande "Taket på 500 kr". | Räkna med 2 500 kr (Tobias bekräftade 2026-11-02). Rätta förslagets siffra och 073:s tabellkommentar (S). |
| Fas och läge kan säga olika saker. | `board_projects.phase` (026: Idé…Skala, Pausat, Avvecklat) styr fasgrinden (195 `zeus_fas_steg`). `board_projects.status` (025: aktiv, pausad, dödad) styr pulsen (206 `zeus_puls_lage`) och pausen (081 `zeus_projekt_pausa`). Ett projekt kan ha fas Pausat men status aktiv och visas som "arbetar". | En sanning: låt status styra körning och fas styra steg, och lägg en kontroll (självtest eller trigger) som nekar Pausat/Avvecklat med status aktiv (S). |
| Förslaget vill koppla ett befintligt repo. Drift tillåter bara Zeus egna repon. | 186 `zeus_projekt_repo_giltigt` godtar bara `Carneteg/zeus-produkter` eller `<projekt.github_org>/<slug>`. `projekt.github_org` var tom vid driftsättningen (`docs/reviews/MIGRATION-186-DRIFT-20261031.md`). | Ta emot ett externt repo som läsbar källa och spegla det in i projektets egna repo. Ändra inte regeln (se lucka 1). |
| Förslaget säger "inget svar = fortsätt vänta"; 207 gör tiden till ett ägarbeslut per del. | 207 `zeus_tidsbeslut`: inget byggs förrän ägaren svarat. Det stämmer med D men ger fler frågor. | Behåll; bunta tidsbesluten per plan (S). |

## A. GitHub-import

| Steg | Status | Belägg | Lucka → rekommendation (storlek) |
|---|---|---|---|
| 1 Registrera kandidat, Zeus föreslår namn och saknade uppgifter | Finns delvis | 110/182 `zeus_ide_underlag_*` (fil → idékort, utkast för saknade fält); 075 GitHub-bevakning lägger repon som idéer med `kort.github` | Saknas: kandidat från repolänk eller befintlig sajt. Lägg `kalla = 'import'` på idén med repo-URL som fält (S). |
| 2 Koppla läsbart, spara repo/gren/exakt commit, ägarkontroll | Saknas | 186 och `cloud/provision.py` skapar bara nya repon; `cloud/github_app.py` ger token för egna appen | Ny tabell för importkälla (repo, gren, commit-SHA, ägarbevis), läsbar token (M). |
| 3 Karantän: inventering, licenser, hemligheter utan modellkontext, importerade instruktioner som data | Finns delvis | 203 skyddsregler (`zeus_skyddsregler`, "hemlighet i svar", träffen dold i `cloud/skydd.py`); 198: instruktioner är information, inte order | Saknas: inventering, licens- och beroendelista, hemlighetsskanning före modell. Kör skanning i sandlådan (`cloud/sandlada.py`) utan hemligheter och utan att köra repots skript (M). |
| 4 Baslinje: bygg/test i begränsad miljö, dokumentera fel, kostnad, återställning | Finns delvis | `cloud/sandlada.py`, `sandlada-visuell.Dockerfile`; 136 deploymentpin (`zeus_moln_deployment_mal`) | Saknas: baslinjerapport per import. Återanvänd sandlådan och spara resultatet som bevis (194 `zeus_audit`) (M). |
| 5 Återberätta projektet och vad ägaren måste besluta | Finns delvis | 203 BRIEF (`zeus_initiativ.brief_produkt/brief_teknik`); 183/203 beslutskön | Saknas: en sammanfattning ur importen. Låt planeringsuppdraget (189) fylla BRIEF ur inventeringen (S). |
| 6 Godkänn övertagande: omfång, första leverans, kriterier, budget, stoppvillkor, rättigheter → versionerat kontrakt | Finns delvis | 073 `zeus_projektmandat` (budget per post, mandat publicera/organiskt/annonser/salja, ändras aldrig); 185 `zeus_byggplan_godkann`; 195 milstolpar med kill-kriterier; 203 `zeus_kriterier`; 163 `zeus_styrkontrakt` (version + SHA) | Saknas: separata rättigheter för grenskrivning, förhandsvisning och produktion i mandatet, och ett projektkontrakt som binder ihop delarna med en version. Se lucka 2 (M). |
| 7 Aktivera begränsat: första lilla återställbara uppgift | Finns i drift | 185 byggorder en i taget; 188 `zeus_moln_nasta_bygge`; 203 autonominivå A/B/C (`zeus_autonomi`) | – |
| 8 Bevisa leverans: bygg, test, granska exakt version, driftsätt inom mandat, verifiera och återställ → kvitto | Finns delvis | 143 `zeus_projekt_kvitto`, `zeus_projekt_leverans_verifierad`, kravversionsbindning; 187/190 granskare från annan leverantör; 203 `zeus_bevis` (skärmdumpar) | Saknas: återställning som egen åtgärd med kvitto. Lägg en återställningsväg till senaste verifierade deployment (136) (M). |

## B. Filuppladdning

| Punkt | Status | Belägg | Lucka → rekommendation (storlek) |
|---|---|---|---|
| Välj mål: nytt utkast, befintligt projekt, obundet | Finns delvis | Nytt utkast: 110 `zeus_ide_underlag`. Befintligt projekt: 162 `zeus_projektfil_registrera` | Saknas: obunden fil. Behövs inte nu; vänta tills en import kräver det. |
| Original skilt från tolkning (fil, version, datum, ursprung) | Finns i drift | 162 `zeus_projektfiler` (sha256, skapad, privat bucket); 110 metadata skilt från innehåll | Ursprung (vem/varifrån) saknas som fält (S). |
| Läs och klassa (brief, research, krav, beslut, design, kod); rapportera olästa sidor | Finns delvis | 110: typ txt/md/pdf/docx; status `vantar`/`ide_skapad`/`ofullstandigt` | Saknas: klass och olästa sidor. Lägg `klass` och `olasta_sidor` på underlaget (S). |
| Sortera kunskap: ägarbeslut, verifierat, hypotes, förslag, okänt | Saknas | 182 säger bara att ett utkast "aldrig är belägg" | Lägg kunskapsstatus per påstående i BRIEF eller krav (M). Se lucka 4. |
| Visa tolkning, verkställ godkända ändringar, nya mål/krav kräver ägaren | Finns i drift | 143 `zeus_projekt_krav_forslag` → ny kravversion; 171 `zeus_projektmal_satt` bara ägaren; 182 Komplettera-rutan | – |
| Misslyckad läsning hanteras uttryckligen | Finns delvis | 110 `ofullstandigt`; 162 självtest | Läsfel som egen status saknas (S, ihop med klass ovan). |
| Befintlig sajt: källa, sparad version, databas, publiceringsmål | Saknas | 136 deploymentpin gäller Zeus egna byggen | Ingår i A steg 2 (lucka 1). |

## C. Projektkontext

| Fält eller regel | Status | Belägg |
|---|---|---|
| Identitet | Finns i drift | `board_projects` (025/026), 186 `zeus_projekt_infra.repo` |
| Bakgrund, varför | Finns delvis | 073 idékort och rådets bedömning; 203 BRIEF produkt |
| Mål | Finns i drift | 171 `zeus_projekt_mal` (mål, enhet, källa) |
| Definition av klart | Finns i drift | 185 byggplanens "vad som räknas som klart"; 203 `zeus_kriterier` |
| Avgränsning | Finns delvis | 185 tillåtna sökvägar per order (`zeus_byggorder_sokvag_ok`); omfång i text saknas |
| Nuläge och bevis | Finns i drift | 194 `zeus_audit`, `zeus_roadmap`; 203 `zeus_bevis` |
| Källor | Finns delvis | 162 projektfiler (högst 5 aktiva i AI); UPPDRAG.md bilaga 4 (GitHub först, Drive senare) – Drive saknas |
| Kunskapsstatus | Saknas | se B |
| Mandat och budget | Finns i drift | 073 `zeus_projektmandat`; 192 `zeus_cell_ekonomi`; 201 `zeus_modell_budget` |
| Plan och ansvar | Finns i drift | 185 `zeus_byggplaner`/`zeus_byggorder`; 187 byggare + granskare per order |
| Beslut och öppna frågor | Finns i drift | 183/192 `zeus_beslutsko` med `project_id` |
| Överlämning | Finns delvis | `docs/overlamningar/` (fil, inte data); 196 trådar per cell |
| Versionsidentitet | Finns delvis | 143 kravversion; 163 styrkontrakt version + SHA; 162 sha256 per fil. Ingen gemensam kontextversion. |
| Uppgifter binds serverside till projekt och kontextversion | Finns delvis | 143 `zeus_uppdrag_kravversion_guard`; 203 `zeus_byggorder_kontext` (bara cellens egna). Binder kravversion, inte hela kontexten. |
| Isolering: filsök, minnessök, verktyg, loggar | Finns delvis | 162/`cloud/project_context.py` per projekt; 186 eget repo; UPPDRAG.md §3. Minne och loggar är inte bevisat isolerade per projekt. |
| Ändrade krav ogiltigförklarar berörda planer och godkännanden | Finns delvis | 143: äldre körning kan inte slutkvittera nyare version; 206 avfärdar felköuppdrag från ersatt plan. Byggplanen ogiltigförklaras inte automatiskt av en ny kravversion. |

## D. Frågeregler

| Regel | Status | Belägg | Lucka |
|---|---|---|---|
| När Zeus måste fråga (målgrupp, motsägelse, omfång/pris/löfte, mer budget/rättighet/data, hypotes som sann, upprepade fel) | Finns delvis | UPPDRAG.md §5 (pengar, publicering, personuppgifter, riktningsändring); 203 eskaleringstrappa (samma felsignatur två gånger stoppar); 203 `zeus_byggorder_forbedomning_stopp` | Saknas: motsägande dokument, oklar ägare och "hypotes som sann" som utlösare. Skriv in dem i UPPDRAG.md §5 (S). |
| Varje fråga: beslutspunkt, 2–3 alternativ, rekommendation med skäl, konsekvens av att vänta | Finns i drift | 203 `zeus_agarbeslut_skapa_v2` kräver rekommendation, risk, alternativ (1–5), högst 5 rader, `vid_nej`, `forfaller_at`; 206 lägger "Rekommendation/Varför" i stoppvaktens fråga | "Konsekvens av att vänta" finns bara som `vid_nej`/deadline. Räcker. |
| Inget svar = vänta | Finns i drift | UPPDRAG.md §6 "Tystnad är aldrig ett ja"; 207 inget byggs före svar | – |
| Oberoende godkända uppgifter fortsätter | Finns i drift | 188 molnkön tar nästa order som uppfyller villkoren; stopp gäller ordern, inte kön | – |

## E. Synlighet per projekt

| Punkt | Status | Belägg | Lucka |
|---|---|---|---|
| Fas och läge | Finns delvis | 195 fasgrind (fas); 206 `zeus_projekt_puls` (läge) – ej i drift | Merga 206 och lös fas/status (lucka 3). |
| Pågående uppgift och vilket mål den tjänar | Finns delvis | 189 `zeus_byggorder_mal`; 206 rubrik per projekt | Koppling order → milstolpe finns (203 `zeus_milstolpe_bygg`); visas inte i pulsen. |
| Byggare och separat granskare | Finns i drift | 187/190 per order, annan leverantör | – |
| Senaste framsteg med bevislänk | Finns delvis | 206 tre senaste händelser; 203 `zeus_bevis`; 192 `zeus_handelselogg` | Bevislänk i pulsen saknas (S). |
| Driftpuls skild från framsteg | Finns delvis | 107 `zeus_driftstatus` (exekverarens körstatus); 206 framsteg | Visas på olika vyer; ok. |
| Nästa steg och körtid | Finns delvis | 207 `zeus_forsok_tid_prognos` – ej i drift | Merga 207. |
| Blockerare och beslut | Finns i drift | 197/202 `zeus_stoppvakt`; 206 `zeus_stopp_orsak`; 192 beslutskö | – |
| Budget: utfall, reserverat, uppskattat, okänt | Finns delvis | 192 `zeus_cell_ekonomi` (budget, förbrukat månad/totalt); 201 prognos per modell (`zeus_byggorder_prognos`) | Reserverat saknas som egen siffra (S). |
| Leveranser byggd / verifierad / driftsatt var för sig | Finns delvis | 143 `zeus_projekt_leverans_lage`, `zeus_projekt_leverans_verifierad`, `zeus_projekt_publicera_lage` | Inte samlat i pulsen (S). |
| Paus, återuppta, stopp per projekt | Finns i drift | 081 `zeus_projekt_pausa` (v3 Styrning `52c-styrning-skriv.js`); 203 `zeus_byggorder_paus`; global `nodstopp` | – |
| Regel: aktivt projekt har alltid körning, planerad nästa körning eller synlig blockerare | Finns delvis | 206 läge `star_still` med orsak; 189 `zeus_byggplan_planera` varje timme | Gör regeln till självtest som larmar när ett aktivt projekt saknar alla tre (S). |
| Beständig molnkö, checkpoints, begränsade omförsök, dubbelskydd, döda körningar, uteblivet framsteg, schemaläggarfel | Finns i drift | 172 `zeus_moln_korningar`, `zeus_moln_svep`, idempotent per run_id; 174 kör igen; 136 + `cloud/checkpoint_rpc.py`; 203 `zeus_forsok_tak`; 197 stoppvakt (2 h utan framsteg); 145 nattliga självtester; 194 audit | Schemaläggarfel (pg_cron står still) larmar bara via audit; ok tills vidare. |

## Prioriterad luckelista

| # | Lucka | Rekommendation | Varför | Storlek | Steg |
|---|---|---|---|---|---|
| 1 | Rätta motsägelser: 500 → 2 500 kr, fas mot status | Rätta förslaget och 073:s kommentar; lägg kontroll att Pausat/Avvecklat inte står med status aktiv | Annars visar pulsen "arbetar" på ett pausat projekt och budgeten planeras fel | S | 1 |
| 2 | Merga 206 och 207 | Granska och merga #431 och #433, kör i drift | Ger läge per projekt och tidsprognos; E vilar på dem | S | 1 |
| 3 | Projektkontrakt med version | En vy/tabell som binder mandat (073), byggplan (185), kriterier (203), mål (171) och kravversion (143) till en kontraktsversion; uppdrag binds till den | Ett godkännande måste gälla en exakt version, inte lösa delar | M | 2 |
| 4 | Rättigheter per nivå | Lägg grenskrivning, förhandsvisning och produktion som separata mandat | Förslaget kräver det och 073 har bara publicera/organiskt/annonser/salja | S | 2 |
| 5 | Importkälla i karantän | Tabell för extern repo + gren + commit-SHA + ägarbevis; läsbar kloning i sandlådan utan hemligheter och utan att köra repots skript; spegla in i projektets egna repo | 186 tillåter bara Zeus egna repon; utan karantän riskerar vi hemligheter och injicerade instruktioner | L | 2 |
| 6 | Kunskapsstatus och filklass | `klass`, `olasta_sidor`, läsfel på underlag; kunskapsstatus (beslut/verifierat/hypotes/förslag/okänt) i BRIEF | Hindrar att en hypotes byggs som sanning | M | 2 |
| 7 | Ny kravversion ogiltigförklarar berörd plan | Trigger: ny kravversion markerar byggplanen för omprövning i beslutskön | Annars byggs gamla delar mot nya krav | S | 2 |
| 8 | Pulsen visar mål, bevislänk, reserverat och leveransläge | Utöka `zeus_projekt_puls` med milstolpe, `zeus_bevis`-länk, reserverad budget och byggd/verifierad/driftsatt | Ägaren vill se om det går framåt, inte bara att något körs | M | 3 |
| 9 | Alltid-körning-regeln som självtest | Självtest + stoppvaktsfråga när ett aktivt projekt saknar körning, nästa körning och blockerare | Polymorphic stod still i 14 timmar (197) | S | 3 |
| 10 | Pilot: ett övertagande hela vägen | Polymorphic AI Engine (Tobias 2026-11-02) genom A 1–8 med kvitto och återställningsväg (136); utvärdera innan fler | Bevisar flödet innan det återanvänds (steg 5) | L | 4 |

Steg 5 (fler projekt) startar först när 1–10 är gröna i audit (194).

## Beslut 2026-11-02

- Budgettaket är 2 500 kr i månaden. Siffran 500 kr i förslaget gäller inte.
- Piloten görs på Polymorphic AI Engine. Projektet har redan ett eget repo, så piloten prövar kontraktet, synligheten och regeln att det alltid ska finnas ett körande uppdrag, en planerad körning eller en synlig blockerare. Importen med karantän (A 1–4) prövas på nästa projekt som tas över.
