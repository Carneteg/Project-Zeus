# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Läget förs från och med 2026-11-17 här, inte i [LAGE.md](LAGE.md). Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json), och Tobias beslut i [AGARBESLUT.md](AGARBESLUT.md). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

**Projektisolering (Tobias 2026-11-18):** Mingle och Polymorphic (och senare projekt) utvecklas **separat**. Ett projekts hinder eller kö stoppar inte det andra. Zeus äger framdriften per projekt. Se [AGARBESLUT.md](AGARBESLUT.md) 2026-11-18.

## Läget, avläst i drift 2026-11-17

Källa: avläsningen som ligger till grund för planen, gjord med SELECT mot drift 2026-11-17 cirka 18:00 CET (tabellen i planens avsnitt Context). Rad 2 är uppdaterad efter driften av 330 och 333 den 18 november; övriga rader är inte lästa om. Inget projekt har kommit förbi steg 3.

| Steg i kedjan | Mingle | Polymorphic | Var det bryts |
|---|---|---|---|
| 1 Idé godkänd | ja | ja | mandatet är tomt och kan inte utökas |
| 2 Import och underlag | ja | ja | repoläsningen (330) är i drift sedan 2026-11-18, och 333 har samma dag rättat regeln som hindrade att Mingles repo sparades; att Mingles repo har lästs med den nya rätten är inte avläst än |
| 3 Startunderlag | 0 sparade, 325 försök | 0 sparade, 13 omgångar | grinden nekar hela rapporten vid första felet |
| 4 Plan och bygge | 0 | 17 ordrar, ingen efter 7/11 | **per projekt** spärrat tills *det* projektet har steg 3; Mingle spärrar inte Polymorphic |
| 5 Publicerad | nej | nej | kedjan har aldrig gett en adress; enda anroparen är en avstängd exekverare |
| 6 Besök | 0 | 0 | mandat saknas |
| 7 Erbjudande och betalning | 0 | 0 | Stripe i testläge, ingen vald intäktsmodell |
| 8 Support | finns inte | finns inte | ingen kod |

## Nästa steg och vem som äger det

Plattformssteg (K0–K3, M*) hjälper alla projekt. **Projektspåren** (Mingle / Polymorphic) går parallellt; Zeus får inte vänta in det ena för att driva det andra (Tobias 2026-11-18).

| Steg | Vad | Ägare | Väntar på | Klart när |
|---|---|---|---|---|
| K0 | Klart 2026-11-18. Kvittot för 326, 327, 328, 329 och 331 är mergat (#890). 330 och 333 är i drift (zeus-drift-godkand körning 69, 07:01 och 07:02 svensk tid); kvittot för dem är #893. #883 ("Bara natt och paus") är mergad | Claude | Inget | Uppfyllt: `schema_migrations` har 330 och 333, avläst med SELECT 2026-11-18 07:04 svensk tid |
| K1 | Klart. Reservationsfil, test, planen i repot och den här sidan: mergade i #885. Styrdokumenten (`AGENTS.md`, `CLAUDE.md`, `docs/SAMARBETE.md`, ROLLER, PR-mall, ägarbesluten): mergade i #887 | Claude | Inget | testet fäller en oreserverad migration i ett negativt prov |
| K2 | Startunderlaget: #884 (332) sparar fem korta svar och låter oberoende steg planeras — gäller **per projekt** (Mingle och Polymorphic var för sig) | Codex bygger, Claude granskar | Claude har granskat #884 (godkänd efter rättning 2026-11-18): Codex rättar och anger ny version, och provar 332 i en Supabase-gren. Frågan "Baslinjerapport saknas: Mingle" har ställts sju gånger; rättningen att den inte ställs igen efter ett ja bygger Claude lokalt, och den får sitt migrationsnummer reserverat i sin egen PR | `zeus_projektanalys` har minst 1 rad **per aktivt projekt som körs**, och inga nya tomma "Baslinjerapport saknas"-frågor efter ja |
| K3 | Mandattillägg (334); sedan mandat **per projekt** genom mekanismen (Mingle enligt svaren 17/11; Polymorphic enligt sitt eget mandat när det finns) | Cursor bygger under Tobias ja (reservation `claude/mandat-tillagg-334`); verifiering+merge+drift enligt Tobias 2026-11-18 | [#894](https://github.com/Carneteg/Project-Zeus/pull/894): grön CI och Bugbot utan blockerare; merge och drift-ja (sha256 i DRIFT_JA); därefter Mingles mandat | `zeus_projekt_mandat_tillater` ger true för respektive projekts tillåtna handlingar efter drift och mandat-INSERT |
| Mingle K4–K8 | Publicering, "Stöd Mingle", erbjudande, support, tidsbox — **utan** att Polymorphic måste vänta | Zeus / Claude / Codex enligt planen | Egna grindar och Tobias ja där BK-B/C kräver | Kedjelägets Mingle-kolumn flyttar steg |
| Polymorphic K2–K8 | Fortsätt egen kedja: sparat startunderlag (samma K2-mekanism), lagning av rött test i projektrepot, nya byggorder när *Polymorphics* steg 3 finns — **utan** att Mingle måste ha levererat först | Cursor bygger (Tobias 2026-11-19); Zeus byggorder; Claude/Codex för plattformsstöd | Polymorphics egna hinder (rapport, test, exekverare), inte Mingles läge | `zeus_byggorder` får nya rader efter 7/11 när Polymorphics steg 3 är sparat; därefter publicering när mandat och exekverare tillåter |
| M3/M4 | 335 (#888): Zeus prövar själv skrivmodeller med fungerande nyckel och frågar om nyckel bara när en nyckel verkligen saknas | Claude bygger, Codex granskar | Codex granskning av exakt slutversion; sedan Tobias drift-ja, bundet till filens sha256 | inga nya ägarfrågor i kategorin nyckel när en aktiv nyckel fungerar |

Därefter K4–K8 för Mingle **och** Polymorphics egna steg parallellt, plus spåret M1–M8. Ett steg är klart först när kriteriet går att läsa i databasen (R5).

## Mingle: Tobias svar 2026-11-17

Svaren på de fem frågorna i K2 ("Ja, rekommendationerna gäller", se [AGARBESLUT.md](AGARBESLUT.md)):

1. Intäktsväg: donation via "Stöd Mingle" nu, och licens för arrangörer som nästa prov.
2. Första leverans: "Stöd Mingle"-sidan.
3. Mandat: publicera, marknadsföra organiskt och sälja. Förs in först när 334 är i drift.
4. Väntelistan får samla e-postadresser.
5. Tidsbox: två veckor, sedan beslut om Mingle. **Ersatt delvis 2026-11-18:** andra projekt (Polymorphic) väntar inte på den tidsboxen.

## Så läses tabellen om

Bara SELECT, mot drift, en gång i veckan inför veckorapporten, där tabellen står först. Den som läser om skriver över tabellen ovan med datum och klockslag för avläsningen, och för Mingle och Polymorphic räknas rader per projekt (antal och senaste datum) i källorna nedan. Samma frågor varje gång. Projekten slås upp på namn i `board_projects`; vyn `zeus_projekt_status` ger en sammanställning per projekt.

| Steg | Källa |
|---|---|
| 1 Idé godkänd | projektets rad och mandat: `zeus_projektmandat` (och `zeus_projektmandat_tillagg` efter K3) |
| 2 Import och underlag | `zeus_projekt_import` och `zeus_projekt_underlag_ko` per projekt (237-familjen) |
| 3 Startunderlag | `zeus_projektanalys`: sparade rader per projekt; antal försök och nekade omgångar |
| 4 Plan och bygge | `zeus_byggorder`: antal ordrar per projekt och senaste datum |
| 5 Publicerad | `zeus_projektbyggen.url`: satt eller inte |
| 6 Besök | `zeus_projekt_besok`, som `zeus_besok_registrera` skriver, per projekt |
| 7 Erbjudande och betalning | `zeus_projekt_erbjudanden` per projekt, och betalningar i `board_revenue` |
| 8 Support | finns ingen tabell ännu (K7) |

Kolumnnamnen kontrolleras mot schemat innan frågorna sparas i veckorapporten; sidan anger källorna, inte färdig SQL.
