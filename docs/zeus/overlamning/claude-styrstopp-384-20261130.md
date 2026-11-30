# claude-styrstopp-384-20261130

- Mål: en order som stoppas med governance_escalation om sina egna krav får ett nytt bygge utan människa (läses i zeus_byggorder och agent_events: byggorder_omplanerad_384), och planverifieringen underkänner regel 7-krav i kod.
- Ägare / reserv: claude / codex
- Gren och sha: claude/styrstopp-omplanering-384 @ se PR:ens head, PR: se reservationsraden
- Gjort: planregler.py och kroken i desktop_agent_v1_2.py/worker_v1_2.py (del 1, engångsundantag i AGARBESLUT 30/11); migration 384 med rollback (del 2–3); tests/test_migration_384.py; tests/db/styrstopp_384.sh/.sql på driftlik bas (382 sist), grön lokalt: 29 delprov, 382 2/2, 367 8/8, 370 4/4, återställningen ger före-schemat.
- Nästa steg: fristående granskning på exakt head, grön CI, Tobias merge (C-listan), Tobias drift-ja med sha256 i DRIFT_JA.json, drift via zeus-drift-godkand, sedan prov 1.6 från början.
- Hinder: Tobias merge och drift-ja.
- Senast uppdaterad: 2026-11-30 19:05 CET av claude
- Andel byggorder godkända på första försöket: 10 av 26 avgjorda förstaförsök (forsok = 0 med status godkand, underkand eller stoppad) (2026-11-30 18:58 CET)
