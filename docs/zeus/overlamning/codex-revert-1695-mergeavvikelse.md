# codex-revert-1695-mergeavvikelse

- Mål: rätta avvikelsen från mergekravet i AGENTS.md 2026-12-16 punkt 5 för #1695.
- Ägare / reserv: Codex / Claude.
- Gren och bas: codex/revert-1695-mergeavvikelse, 7c0b32d1d6f706d16b2414aa01a3a06043aed2e3.
- Gjort: fristående förhandskontroll av möjliga återställningen; #1695 mergad som 4a3866f2 mot annat träd än granskad CI. 491 är inte installerad.
- Nästa steg: backa enbart 491:s tekniska ändringar, bevara reservationshistorik och bevara #1700:s 493-hunkar; fristående granskning av slut-head och full CI.
- Hinder: 491 måste stå som struken enligt scripts/reservationer.py. Nytt nummer för återinförande samt separat driftprövning.
- Senast uppdaterad: 2026-12-21 av Codex.

- Gjort i rättningsgrenen: endast 491:s tekniska filer tas bort och relevanta testhunkar backas. Reservationshistoriken bevaras med status struken. 493:s senare hunkar bevarade. Ingen produktionsändring.
- Miniprov: med verklig PostgreSQL-regex 24/24 för föreslagen regel, 12/24 för aktiv äldre regel. Skrivskyddad projektion av Pant godkänner webbläsarprov med sida/priser, men både byggd och publik publiceringsgrind underkända.
