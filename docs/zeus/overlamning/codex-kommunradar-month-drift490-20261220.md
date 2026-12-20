# codex-kommunradar-month-drift490-20261220

- Mål: binda befintligt ägar-ja till exakt migration 490 och läsa tillbaka verklig installation via ordinarie driftflöde (K6/K8).
- Ägare / reserv: Codex / Claude. Fristående granskare mergar teknisk PR.
- Gren: `codex/kommunradar-month-drift490-20261220`; aktuell bas `f81bce01c163c0b1b0652b06a3acc497af347c4d`.
- Föregående grindar: privat PR15 faktiskt mergad `4a3f1ef6bd1806458d71d3722c3903a726a1dc2b` och återläst; teknisk PR1692 reviewer-mergad på ovanstående bas efter full grön CI50652170933 på exakt a3b18-head och GODKÄNN7892223808.
- Gjort: eget skrivområde reserverades före ändring. Endast DRIFT_JA.migrationer.490 och 490 i testets explicita nummerlista tillagda; alla andra beslut, negativa prov och SQL-/rollbackbytes bevarade.
- Nästa steg: relevanta lokala prov, fristående exakt-head-granskning och obligatorisk grön CI; granskaren mergar. Därefter Codex driftar endast 490 enligt ägarens namngivna medgivande.
- Driftväg: enbart `zeus-drift-godkand`, migration `490`. Ingen ny migration, förhandsändring av STATUS eller tilldelning ingår i denna PR.
- Återställning: befintlig hashbunden rollback, som avvisar borttagning efter att månadshistorik skapats.
- Faktisk effekt: ännu inte installerad; ingen tilldelning utfärdad. Driftkvitto ska läsas tillbaka separat.
- Senast uppdaterad: 2026-12-20 av Codex.
- Andel byggorder godkända på första försöket: inte nyavläst i detta delsteg; inget uppskattat mått anges.
