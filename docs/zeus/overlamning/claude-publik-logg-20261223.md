# claude-publik-logg-20261223

- Mål: byggplaner, belopp och modelltext syns inte i de publika loggarna för zeus-cloud-run. Innehållet finns som förut i agent_tasks och agent_events.
- Ägare / reserv: claude / codex
- Gren och sha: claude/project-thread-e7d3w9, se PR:en
- Gjort: utskrifterna visar uppdragets styrtaggar, verktygets namn, utfall och textlängd. Fel visas med typ och kod. Prov i tests/test_publik_logg.py.
- Mergad: #1742 (5c1ad515) 2026-12-23.
- Nästa steg: samma sak för cloud/projektpr.py och cloud/sjalvbygge.py (reservation claude-publik-logg-bygget-20261223).
- Hinder: inga.
- Senast uppdaterad: 2026-12-23 10:50 CET av claude
