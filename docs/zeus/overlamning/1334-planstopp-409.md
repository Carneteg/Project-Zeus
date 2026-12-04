# 1334-planstopp-409

- Mål: #1334 punkt 1–2. Ett tekniskt planstopp (kvot, otillgänglighet, policy) stannar hos Zeus i samma projekt, ärende och orderkedja, och skiljs från ett nekat planförslag. Omtag sker med behörig reserv eller samma familj när ramen återställts; annars tekniskt vänteläge med nästa omprövningstid. Effekten läses i `zeus_plan_stopp_409`, `zeus_plan_vantelage_409` och ärendet `byggplan356:<projekt>` efter drift.
- Ägare / reserv: claude / codex (Codex verifierar enligt #1334)
- Gren och sha: claude/1334-planstopp-reserv @ se `git log -1 origin/claude/1334-planstopp-reserv`
- Gjort: migration 409 med återställning, självtest 4/4, `tests/db/planstopp_409.sh` (beteende 11/11 med negativprov, mutationsprov), `tests/test_migration_409.py`, reservation 409, STATUS och CI.md.
- Rättningsrunda efter fristående granskning (GODKÄNN EFTER RÄTTNING): H1 ett nekat svar på ett omtag ger ärendet tillbaka hos claude med 356:s texter; M1 två tekniska stopp i rad utan planförslag ger inget nytt omtag med samma familj och ärendet blir klass arbete hos zeus för 261; L1 ärenden i projekt som inte är aktiva rörs inte (driftens 9baae363, Mingle, pausat); underlaget hålls aktuellt utan händelse (Geminis fynd); nattprovet (legacy_pass_probe.py) hoppar över 409. L2/L3 noterade utan ändring.
- Nästa steg: fristående granskning på exakt head, Codex verifiering, grön CI; drift-ja från Tobias bundet till sha256 i STATUS.json; drift via zeus-drift-godkand; kontroll `zeus_selftest_planstopp_409()` 4/4.
- Hinder: ingen behörig reserv för klassen `skriva` (`zeus_modell_godkannande` saknar rader). Ett kontrollprov som skriver godkännande för `skriva` (som 373 för `granska`) är föreslaget, inte byggt; det kräver Tobias beslut.
- Uppföljning: L1 `zeus_nasta_plan_hinder` säger fortfarande "(356, ärende hos claude)" efter 409:s orsak (md5 vaktas av 343/356); L3 261/269:s ordinarie väg gäller vid policystopp.
- Senast uppdaterad: 2026-12-04 av claude
