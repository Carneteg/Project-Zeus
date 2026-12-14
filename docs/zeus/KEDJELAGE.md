# Kedjeläget

Måttet på framsteg enligt regel R2 i [planen ända till ända](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/ANDA-TILL-ANDA-2026-11-17.md): hur långt varje projekt har kommit i kedjan, inte antal migrationer. Läget förs från och med 2026-11-17 här, inte i [LAGE.md](LAGE.md). Vem som skriver var står i [RESERVATIONER.json](RESERVATIONER.json), och Tobias beslut i [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md). Sidan hålls på en sida: gammalt läge skrivs över, inte loggas.

**Projektisolering (Tobias 2026-11-18):** varje projekt utvecklas separat. Ett projekts hinder eller kö stoppar inte ett annat, och Zeus äger framdriften per projekt. Se [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md) 2026-11-18.

**Aktiva leveransprojekt 2026-12-10:** Vatten (Dagens vattenstånd och badtemperatur), Elpriskollen och Pant (Lokal pantinsamling). Mingle och Polymorphic står som pausade i `zeus_projekt_status` och följs inte här förrän de återupptas.

## Läget, avläst i drift 2026-12-10 cirka 16.40 CET

Källa: SELECT mot drift (`zeus_projekt_status`, `zeus_byggplaner`, `zeus_byggorder`, `zeus_projektbyggen`, `zeus_projekt_besok`, `zeus_projekt_leveranskvitton`, `zeus_projekt_erbjudanden`, `board_revenue`, `zeus_produktforslag`, `zeus_beslutsko`) och `supabase/migrations/STATUS.json` på main `537d992e`. Inget skrivet.

| Steg i kedjan | Vatten | Elpriskollen | Pant | Var det bryts |
|---|---|---|---|---|
| 1 Idé godkänd | ja (2/12) | ja (23/11) | ja (26/11) | — |
| 2–3 Underlag och plan | plan v8 (1 del, 10 kr) klar 10/12 11.43 | plan v10 (2 delar, 22 kr) klar 9/12 10.02 | plan v3 (2 delar, 30 kr) klar 9/12 03.01 | Produktförslag: `produktforslag.aktiv` på, men 0 rader i `zeus_produktforslag` för alla projekt. Rättningen #1484 är mergad; första förslaget kontrolleras 10/12 kväll |
| 4 Bygge | 12 ordrar godkända, 1 stoppad | 13 godkända, 2 stoppade | 8 godkända, 2 stoppade | inget öppet bygge i något projekt |
| 5 Publicerad | ja, 4/12, zeus-dagens-vattenstand-och-bad.vercel.app; leveranskvitton 2 klara, 10 ofullständiga | ja, 28/11, zeus-elpriskollen.vercel.app; leveranskvitton 13 klara | nej (`zeus_projektbyggen.status` = vantar) | Pant: ingen adress än |
| 6 Besök | 23 registrerade, senast 10/12 | 16 registrerade, senast 9/12 | 0 | — |
| 7 Erbjudande och betalning | 0 | 0 | 0 | inga erbjudanden, ingen verifierad intäkt (`intakt_verifierad_sek` 0 i alla projekt) |
| 8 Support | — | — | — | finns ingen tabell ännu (K7) |

**Leveransprovet C8 (Vatten):** utfall 1, utfall 2 och återställningen är gjorda i produktion utan tekniska ingrepp och bokförda i #1482. `BYGGPLAN.json` har C8 som `redo` tills C7 är klar. Återställningens kvitto falsklarmar på ordet "kontaktformuläret"; Tobias valde "Ja, räkna den, rätta efter 11/12" (idékö 47).

**Migrationer:** 425–431, 433–437, 439 och 440 står i `i_drift` i STATUS.json. 441 (#1487) är mergad och driftsätts 12/12 före påslaget av `kravprov.aktiv`. Spärrarna `kravprov.aktiv`, `byggbarhet.aktiv` och `flodesprov.aktiv` är av till efter provet 11/12.

## Nästa steg och vem som äger det

| Projekt eller spår | Vad | Ägare | Väntar på | Klart när |
|---|---|---|---|---|
| Alla tre | Första produktförslaget efter rättningen #1484 | Zeus; Claude kontrollerar | nästa förslagsuppdrag; Codex tar molnadaptern om 409 kvarstår | en rad i `zeus_produktforslag` |
| Vatten | C8 färdigt; ordmatchningen i kvittot rättas | Claude | provet 11/12 (frysningen) | kvittot godkänner återställningen utan falsklarm |
| Elpriskollen | Elpriskollen Pro som testfall för komplexa produkter | Zeus (projekt-vd) | provet 11/12; kravprov 435 på | förslag godkänt och första order byggd |
| Pant | Publicering | Zeus | plan v3 är klar men ingen adress; orsaken inte avläst här | `zeus_projektbyggen.url` satt |
| Steg 7 | Första erbjudandet med betallänk (Stripe testläge) | Zeus; Tobias för skarpt läge och nycklar | Tobias svar om erbjudandet är ett krav i Elpriskollen Pro | en rad i `zeus_projekt_erbjudanden` |
| Zeus: 441 | Drift och sedan `kravprov.aktiv` på | Claude | 12/12 morgon, DRIFT_JA | 441 i `i_drift` och spärren på |
| Beslutskön | Kortet "Skyddad merge: #1487" ligger kvar fast #1487 är mergad | Claude | — | kortet borta ur `zeus_beslutsko` |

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
