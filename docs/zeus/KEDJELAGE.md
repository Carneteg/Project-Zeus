# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Läget förs från och med 2026-11-17 här, inte i [LAGE.md](LAGE.md). Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json), och Tobias beslut i [AGARBESLUT.md](AGARBESLUT.md). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

## Läget, avläst i drift 2026-11-17

Källa: avläsningen som ligger till grund för planen, gjord med SELECT mot drift 2026-11-17 cirka 18:00 CET (tabellen i planens avsnitt Context). Inget projekt har kommit förbi steg 3.

| Steg i kedjan | Mingle | Polymorphic | Var det bryts |
|---|---|---|---|
| 1 Idé godkänd | ja | ja | mandatet är tomt och kan inte utökas |
| 2 Import och underlag | ja | ja | repoläsningen (330) är inte i drift |
| 3 Startunderlag | 0 sparade, 325 försök | 0 sparade, 13 omgångar | grinden nekar hela rapporten vid första felet |
| 4 Plan och bygge | 0 | 17 ordrar, ingen efter 7/11 | spärrat tills steg 3 finns |
| 5 Publicerad | nej | nej | kedjan har aldrig gett en adress; enda anroparen är en avstängd exekverare |
| 6 Besök | 0 | 0 | mandat saknas |
| 7 Erbjudande och betalning | 0 | 0 | Stripe i testläge, ingen vald intäktsmodell |
| 8 Support | finns inte | finns inte | ingen kod |

## Nästa steg och vem som äger det

| Steg | Vad | Ägare | Väntar på | Klart när |
|---|---|---|---|---|
| K0 | Dygnets kvitto för 326–331 först (driftflödet kräver att 326 och 327 står som i drift). Sedan 330 i drift, därefter 333 (mergad i #886, inte i drift). #883 byggs om till "Bara natt och paus" | Claude | Tobias ja finns för 333 och för #883 ([AGARBESLUT.md](AGARBESLUT.md)); för #883 fristående granskning av slutversionen och grön CI | `schema_migrations` har 330 och 333 |
| K1 | Reservationsfil, test, planen i repot och den här sidan: mergade i #885. Styrdokumenten (`AGENTS.md`, `CLAUDE.md`, `docs/SAMARBETE.md`, ROLLER, PR-mall, ägarbesluten) i uppdraget k1b | Claude bygger, fristående granskare granskar slutversionen | k1b: fristående granskning och grön CI; Claude mergar enligt Tobias beslut | testet fäller en oreserverad migration i ett negativt prov |
| K2 | Startunderlaget: #884 (332) sparar fem korta svar och låter oberoende steg planeras | Codex bygger, Claude granskar | Codex: slutversionen av #884 | `zeus_projektanalys` har minst 1 rad för Mingle, och inga nya frågor "Baslinjerapport saknas" |
| K3 | Mandattillägg (334), sedan Mingles mandat genom den nya mekanismen | Claude bygger, Codex granskar | Bygget (Tobias ja till att bygga finns); sedan Tobias drift-ja, bundet till filens sha256 | `zeus_projekt_mandat_tillater(Mingle,'publicera')` ger true |
| M4/M6 | 335, ägarfrågor med felklassning: rättas efter granskning | Claude | Claude: rättningarna | se planen |

Därefter K4–K8 och spåret M1–M8 i planen. Ett steg är klart först när kriteriet går att läsa i databasen (R5).

## Mingle: Tobias svar 2026-11-17

Svaren på de fem frågorna i K2 ("Ja, rekommendationerna gäller", se [AGARBESLUT.md](AGARBESLUT.md)):

1. Intäktsväg: donation via "Stöd Mingle" nu, och licens för arrangörer som nästa prov.
2. Första leverans: "Stöd Mingle"-sidan.
3. Mandat: publicera, marknadsföra organiskt och sälja. Förs in först när 334 är i drift.
4. Väntelistan får samla e-postadresser.
5. Tidsbox: två veckor, sedan projekt 2.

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
