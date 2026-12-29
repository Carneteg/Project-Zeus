# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json), och Tobias beslut i [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

**Projektisolering (Tobias 2026-11-18):** varje projekt utvecklas separat. Ett projekts hinder eller kö stoppar inte ett annat, och Zeus äger framdriften per projekt. Se [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md) 2026-11-18.

**Aktiva leveransprojekt 2026-12-29:** inget. Elpriskollen, Pant (Lokal pantinsamling), Kommunradar, Mingle och Polymorphic är pausade och Vatten är avvecklat i `zeus_projekt_status`. Bara Zeus och Rökprovets sandlåda är aktiva.

## Läget, avläst i drift 2026-12-29 kl. 07.59 CET

Källa: SELECT mot drift (`zeus_projekt_status`, `zeus_byggplaner`, `zeus_byggorder`, `zeus_projektbyggen`, `zeus_projekt_besok`, `zeus_projekt_leveranskvitton`, `zeus_projekt_erbjudanden`, `zeus_produktforslag`) och `supabase/migrations/STATUS.json` på main `cb536c14`. Inget skrivet.

| Steg i kedjan | Elpriskollen (pausad) | Pant (pausad) | Kommunradar (pausad) | Vatten (avvecklat) |
|---|---|---|---|---|
| 1 Produktförslag | v3 godkänt | v5 godkänt | inget godkänt | inget godkänt |
| 2–3 Plan | v24 godkänd | v14 avslagen | ingen | v8 klar 10/12 |
| 4 Byggordrar | 23 godkända, 6 underkända, 9 stoppade | 23 godkända, 22 underkända, 5 stoppade | inga | 12 godkända, 1 stoppad |
| 5 Publicerad | ja, zeus-elpriskollen.vercel.app | ja, zeus-lokal-pantinsamling.vercel.app | adress registrerad, `status` = vantar | ja, zeus-dagens-vattenstand-och-bad.vercel.app |
| 5 Leveranskvitton | 16 klara, 7 ofullständiga | 1 klart, 11 ofullständiga | inga | 2 klara, 10 ofullständiga |
| 6 Besök | 79, senast 25/12 | 32, senast 27/12 | 0 | 28, senast 10/12 |
| 7 Erbjudande och betalning | 1 erbjudande, i Stripes testläge | 0 | 0 | 0 |
| 8 Support | finns ingen tabell ännu (K7) | – | – | – |

Ingen verifierad intäkt finns i något projekt (`intakt_verifierad_sek` är 0).

**Migrationer:** 482, 486, 504, 516, 523, 524 och 525 ligger på main men står inte i `i_drift` i STATUS.json. De kräver drift-ja innan de installeras. 504 och 516 väntar enligt Tobias beslut 2026-12-29.

## Nästa steg och vem som äger det

| Spår | Vad | Ägare | Väntar på | Klart när |
|---|---|---|---|---|
| Zeus: 523 | Drift av "Zeus känner igen provarens stopp" (#1855) | Claude | PR:en mergad med Tobias ja | 523 i `i_drift` |
| Zeus: 519 | Nio röda delprov (#1829), företräde i provkön | Codex | krockfri gren och GODKÄNN på exakt head | mergad och grön natt |
| Zeus: idékön | 52, 57, 45, 48, 56 enligt `IDEKO.md` i Zeus-private | Codex och Claude | turordningen i #1243 | varje punkt kvitterad i drift |
| Zeus: mallar och provrättning | Planeraren väljer rätt mall; fel prov skrivs om utan att delen stannar | Claude | bygge och drift-ja | en del rättas utan stopp i drift |
| Projekten | Återuppta ett pausat projekt | Tobias | hans beslut | projektet aktivt i `zeus_projekt_status` |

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
