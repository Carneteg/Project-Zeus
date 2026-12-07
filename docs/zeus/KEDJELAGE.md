# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Läget förs från och med 2026-11-17 här, inte i [LAGE.md](LAGE.md). Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json), och Tobias beslut i [AGARBESLUT.md](AGARBESLUT.md). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

**Projektisolering (Tobias 2026-11-18):** varje projekt utvecklas separat. Ett projekts hinder eller kö stoppar inte ett annat, och Zeus äger framdriften per projekt. Se [AGARBESLUT.md](AGARBESLUT.md) 2026-11-18.

**Aktiva leveransprojekt 2026-12-07:** Vatten (Dagens vattenstånd och badtemperatur), Elpriskollen och Pant (Lokal pantinsamling). Mingle och Polymorphic står som pausade i `zeus_projekt_status` och följs inte här förrän de återupptas.

## Läget, avläst i drift 2026-12-07 cirka 18.35 CET

Källa: SELECT mot drift (`zeus_projekt_status`, `zeus_projekt_drift`, `zeus_byggplaner`, `zeus_byggorder`, `zeus_projekt_besok`, `zeus_beslutsko`, `agent_tasks`, `zeus_vaxel_log`). Inget skrivet.

| Steg i kedjan | Vatten | Elpriskollen | Pant | Var det bryts |
|---|---|---|---|---|
| 1 Idé godkänd | ja (2/12) | ja (23/11) | ja (26/11) | — |
| 2–3 Underlag och plan | plan v4 godkänd; v5 (4 delar, 150 kr) föreslagen 7/12 18.09 efter byggstoppet | plan v8 godkänd 7/12 17.09 och klar 17.15 | plan v2 godkänd (4 delar, 210 kr) | Vatten: v5 väntar på ägarens ja (426 ej i drift). Pant: omplaneringen 7/12 18.00 föll i Växeln |
| 4 Bygge | 5 av 6 ordrar godkända, 1 stoppad (del 1, 424) | 9 av 11 godkända, 2 stoppade | 6 av 8 godkända, 2 stoppade (del 4, 424) | Pant: planering är kritisk och körs bara på toppmodellen; dagens kvot för kritiska anrop var förbrukad (`zeus_vaxel_log`: kvot, övriga policy) |
| 5 Publicerad | ja, 4/12, zeus-dagens-vattenstand-och-bad.vercel.app | ja, 28/11, zeus-elpriskollen.vercel.app | nej | Pant: ingen adress än |
| 6 Besök | 10 registrerade | 12 registrerade | 0 | — |
| 7 Erbjudande och betalning | 0 | 0 | 0 | inga erbjudanden; ingen verifierad intäkt |
| 8 Support | — | — | — | inte avläst |

## Nästa steg och vem som äger det

| Projekt eller spår | Vad | Ägare | Väntar på | Klart när |
|---|---|---|---|---|
| Vatten | Plan v5 efter byggstoppet | Tobias (kortet f5f8aa3a) | ägarens ja i Beslutskön; efter 426 godkänner Zeus sådana planer själv | v5 godkänd och första ordern byggs |
| Pant | Omplanering efter stoppad del 4 | Zeus | kvoten för kritiska anrop nollställs 00.00; Zeus utredning 09b97a01 | ny planversion finns |
| Elpriskollen | Nästa steg efter plan v8 | Zeus (projektledaren) | — | ny plan eller erbjudande |
| Zeus: 425, 426 | Projektledaren agerar på tekniska stopp; Zeus godkänner tekniska omplaneringar | Claude (PR #1404, #1406) | main in, CI, nya summor, ägarens drift-ja | båda i `i_drift` |
| Zeus: gamla kort | Fem tekniska utredningskort (Elpriskollen QA ×4, RÅD-BOARD) lämnas till projektledaren | Claude, efter 425/426 (Tobias ja 2026-12-07) | 425 och 426 i drift | korten står inte längre som väntande hos ägaren |

Ett steg är klart först när kriteriet går att läsa i databasen (R5).

## Så läses tabellen om

Bara SELECT, mot drift, en gång i veckan inför veckorapporten, där tabellen står först. Den som läser om skriver över tabellen ovan med datum och klockslag för avläsningen, och för varje aktivt leveransprojekt räknas rader per projekt (antal och senaste datum) i källorna nedan. Samma frågor varje gång. Projekten slås upp på namn i `board_projects`; vyn `zeus_projekt_status` ger en sammanställning per projekt.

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
