# claude-c3-leveranskvitto-380-20261129

- Mål: uppföljning av C3 (376, #1167). Besöksfönstret för leveranskvittots besöksrad får en övre gräns från
  prov_start_at (aldrig senare än fem minuter efter Vercels klar). Ett nytt webbläsarprov flyttar inte fönstret. Ett
  självtest låter klar komma två gånger, och ett besök från det första provet räknas inte (W2-W4 fälls). Migration 380;
  376 ändras inte.
- Ägare / reserv: claude / codex
- Gren och sha: claude/leveranskvitto-380 (grenad från claude/leveranskvitto-376 @ a7cd6cdf, main 587a2dba inmergad), ingen PR
- Gjort: 380 (ersätter zeus_projekt_leveranskvitto_bedom, nytt zeus_selftest_leveranskvitto_380 4/4), återställning,
  tests/db/leveranskvitto_380.sh (slutprov 380:1, 380 hoppas över i nummerloopen), tests/test_migration_380.py,
  STATUS.json, CI.md, reservationsrader som egna filer (docs/zeus/reservationer/).
- Nästa steg: fristående granskning, PR och sedan drift efter 376 (DRIFT_JA #1173 pågår).
- Hinder: 376 ska vara i drift före 380.
- Senast uppdaterad: 2026-11-29 av claude
- Andel byggorder godkända på första försöket: 9 av 36 (2026-11-29, `zeus_byggorder` med `forsok` 0 och status `godkand`, mot alla order)
