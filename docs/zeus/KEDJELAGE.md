# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Den här sidan ersätter [LAGE.md](LAGE.md), som fryses som arkiv när styrdokument-PR:en (uppdraget k1b) är mergad. Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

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
| K0 | 330 i drift, sedan 333. #883 enligt alternativ A. Dygnets kvitto för 326–331 | Claude | Tobias: "ja 333" och merge av #883 | `schema_migrations` har 330 och 333 |
| K1 | Reservationsfil, test, planen i repot, den här sidan. ROLLER, PR-mall och C-listade styrdokument i k1b | Claude bygger, granskas på slutversion | Tobias: merge av k1b (styrdokumenten) | testet fäller en oreserverad migration i ett negativt prov |
| K2 | Startunderlaget: #884 (332) sparar fem korta svar och låter oberoende steg planeras | Codex bygger, Claude granskar | Tobias: svar på de fem frågorna | `zeus_projektanalys` har minst 1 rad för Mingle, och inga nya frågor "Baslinjerapport saknas" |
| K3 | Mandattillägg (334) | Claude bygger, Codex granskar | Tobias: ja till migrationen, sedan mandatet | `zeus_projekt_mandat_tillater(Mingle,'publicera')` ger true |

Därefter K4–K8 och spåret M1–M8 i planen. Ett steg är klart först när kriteriet går att läsa i databasen (R5).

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
