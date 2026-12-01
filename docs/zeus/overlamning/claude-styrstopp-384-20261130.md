# claude-styrstopp-384-20261130

- Mål: en order som stoppas med governance_escalation om sina egna krav får ett nytt bygge utan människa (läses i zeus_byggorder och agent_events: byggorder_omplanerad_384), och planverifieringen underkänner regel 7-krav i kod.
- Ägare / reserv: claude / codex
- Gren och sha: claude/styrstopp-omplanering-384 @ se PR:ens head, PR: se reservationsraden
- Gjort: planregler.py och kroken i desktop_agent_v1_2.py/worker_v1_2.py (del 1, engångsundantag i AGARBESLUT 30/11); migration 384 med rollback (del 2–3); tests/test_migration_384.py; tests/db/styrstopp_384.sh/.sql på driftlik bas (382 sist), grön lokalt: 29 delprov, 382 2/2, 367 8/8, 370 4/4, återställningen ger före-schemat. Rättat efter den fristående granskningen (GODKÄNN EFTER RÄTTNING, sex fynd): rättningen delar bara utanför parenteser och klamrar och ger ett ärende när den är osäker; uppdrag och ordrar från före installationen rörs inte (zeus_styrstopp_fran_384, också efter Kör igen); omplanering kräver att stoppet gällde regel 7; filnamn och paket (vercel.json, @vercel/analytics) träffar inte regel 7; svepet har felskydd per rad runt ärendet; nya prov för molnets roll, felgrenen och villkoret i run_task. Provet via molnets roll hittade att triggerns WHEN inte får anropa 384:s funktioner (service_role saknar rätt); tidpunkten prövas därför i hanteringen. Grön lokalt: 384 självtest 8/8, 51 delprov, 382 2/2, 367 8/8, 370 4/4, återställningen ger före-schemat.
- Summor: SQL sha256 `a3e617ccda46ca9ecd0d01af9d96cbfe262023054d7da1e18c3a5edb60044a68`, återställningen `2ccd8eb37ea48f306126ea0df0360c5ab0124e634b2b44b4950d62a4c6cbb24a`.
- Nästa steg: fristående granskning på exakt head, grön CI, Tobias merge (C-listan), Tobias drift-ja med sha256 i DRIFT_JA.json, drift via zeus-drift-godkand, sedan prov 1.6 från början.
- Hinder: Tobias merge och drift-ja.
- Senast uppdaterad: 2026-11-30 av claude (rättning efter granskningen)
- Andel byggorder godkända på första försöket: 10 av 26 avgjorda förstaförsök (forsok = 0 med status godkand, underkand eller stoppad) (2026-11-30 18:58 CET)
